import importlib.machinery
import importlib.util
import json
import os
from pathlib import Path
import pwd
import stat
import struct
import time
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader('sddm_lockout_status', str(ROOT / 'scripts/sddm-lockout-status'))
spec = importlib.util.spec_from_loader(loader.name, loader)
STATUS = importlib.util.module_from_spec(spec)
loader.exec_module(STATUS)


class SddmLockoutTests(unittest.TestCase):
    def policy(self, **overrides):
        return {**STATUS.DEFAULTS, 'root_unlock_time': 600, **overrides}

    def test_threshold_window_and_exact_unlock_boundary(self):
        policy = self.policy()
        self.assertIsNone(STATUS.lockout([1000, 1010], policy))
        self.assertIsNone(STATUS.lockout([100, 1000, 1010], policy))
        locked = STATUS.lockout([1000, 1010, 1020], policy)
        self.assertEqual(locked['unlock_at_ms'], 1621000)
        self.assertEqual(locked['failures'], 3)
        self.assertIsNone(STATUS.lockout([1000, 1010, 1020], self.policy(deny=0)))

    def test_permanent_and_root_account_policies(self):
        records = [1000, 1010, 1020]
        self.assertEqual(STATUS.lockout(records, self.policy(unlock_time=0))['unlock_at_ms'], 0)
        self.assertIsNone(STATUS.lockout(records, self.policy(), admin=True))
        locked = STATUS.lockout(records, self.policy(even_deny_root=True, root_unlock_time=90), admin=True)
        self.assertEqual(locked['unlock_at_ms'], 1111000)

    def test_only_valid_records_count_with_utc_timestamps(self):
        text = ('fixture:\nWhen Type Source Valid\n'
                '2026-11-17 12:00:00 TTY source V\n'
                '2026-11-17 12:00:01 TTY source I\n'
                '2026-11-17 12:00:02 TTY source V\n')
        times = STATUS.valid_failure_times(text)
        self.assertEqual(len(times), 2)
        self.assertEqual(times[1] - times[0], 2)

    def test_pam_includes_configuration_and_module_overrides(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            config = directory / 'faillock.conf'
            config.write_text('deny = 4\nunlock_time = 120\n')
            (directory / 'sddm').write_text('auth include system-login\n')
            (directory / 'system-login').write_text('auth substack system-auth\n')
            (directory / 'system-auth').write_text('auth required pam_faillock.so preauth deny=5\nauth [default=die] pam_faillock.so authfail deny=5\n')
            policy, paths = STATUS.effective_policy(directory, config)
            self.assertEqual(policy['deny'], 5)
            self.assertEqual(policy['unlock_time'], 120)
            self.assertIn(directory / 'system-auth', paths)
            self.assertIn(config, paths)
            (directory / 'system-auth').write_text('auth required pam_faillock.so preauth deny=3\nauth required pam_faillock.so authfail deny=4\n')
            with self.assertRaises(ValueError):
                STATUS.effective_policy(directory, config)

    def test_custom_config_and_root_unlock_enable_root_protection(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            config = directory / 'custom.conf'
            config.write_text('unlock_time = 0\nroot_unlock_time = 90\n')
            (directory / 'sddm').write_text(f'auth required pam_faillock.so preauth conf={config}\n')
            policy, _ = STATUS.effective_policy(directory, directory / 'unused.conf')
            self.assertTrue(policy['even_deny_root'])
            self.assertEqual(policy['unlock_time'], 0)
            self.assertEqual(policy['root_unlock_time'], 90)

    def test_snapshot_reads_only_and_does_not_publish_failure_sources(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            record = directory / 'fixture'
            record.write_bytes(b'fixture-record')
            user = pwd.struct_passwd(('fixture', 'x', 1000, 1000, '', '', '/bin/sh'))
            text = 'fixture:\n' + ''.join(f'2026-11-17 12:00:0{i} RHOST private-source V\n' for i in range(3))
            result = subprocess.CompletedProcess([], 0, text, '')
            times = STATUS.valid_failure_times(text)
            with patch.object(STATUS.subprocess, 'run', return_value=result) as run, patch.object(STATUS, 'volatile_directory', return_value=True):
                before = STATUS.snapshot(self.policy(dir=str(directory)), [user], now=times[-1] + 599)
                after = STATUS.snapshot(self.policy(dir=str(directory)), [user], now=times[-1] + 601)
            self.assertIn('fixture', before['users'])
            self.assertEqual(after['users'], {})
            self.assertEqual(record.read_bytes(), b'fixture-record')
            self.assertNotIn('private-source', json.dumps(before))
            argv = run.call_args.args[0]
            self.assertEqual(argv, ['/usr/bin/faillock', '--dir', str(directory), '--user', 'fixture'])
            self.assertNotIn('--reset', argv)
            self.assertEqual(run.call_args.kwargs['env']['TZ'], 'UTC')

    def test_reboot_guidance_requires_a_volatile_mount(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'mountinfo'
            path.write_text('1 0 1:1 / / rw - ext4 disk rw\n2 1 0:1 / /run rw - tmpfs tmpfs rw\n3 2 1:2 / /run/persistent rw - ext4 disk rw\n')
            self.assertTrue(STATUS.volatile_directory(Path('/run/faillock'), path))
            self.assertFalse(STATUS.volatile_directory(Path('/run/persistent/faillock'), path))
            self.assertFalse(STATUS.volatile_directory(Path('/var/lib/faillock'), path))

    def test_installed_faillock_reads_isolated_binary_records(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            user = pwd.getpwuid(os.getuid())
            record = directory / user.pw_name
            now = int(time.time())
            data = b''.join(struct.pack('=52sHHQ', b'test-only', 0, 5, now - offset) for offset in (2, 1, 0))
            record.write_bytes(data)
            result = STATUS.snapshot(self.policy(dir=str(directory), even_deny_root=True), [user], now=now)
            self.assertEqual(result['users'][user.pw_name]['failures'], 3)
            self.assertEqual(result['users'][user.pw_name]['unlock_at_ms'], (now + 601) * 1000)
            self.assertEqual(record.read_bytes(), data)

    def test_atomic_snapshot_is_readable_by_the_greeter(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'status.json'
            STATUS.write_snapshot(path, {'schema': 1, 'users': {}})
            self.assertEqual(json.loads(path.read_text())['users'], {})
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o644)

    def test_local_account_filter_and_read_only_service(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'passwd'
            path.write_text('root:x:0:0::/root:/bin/sh\nfixture:x:1000:1000::/home/fixture:/bin/sh\nsystem:x:999:999::/:/bin/sh\nservice:x:1001:1001::/:/usr/bin/nologin\n')
            self.assertEqual([user.pw_name for user in STATUS.local_users(path)], ['root', 'fixture'])
        unit = (ROOT / 'system/systemd/system/spectrumos-login-lockout.service').read_text()
        self.assertIn('ProtectSystem=strict', unit)
        self.assertIn('NoNewPrivileges=true', unit)
        self.assertNotIn('--reset', unit)

    def test_unchanged_watch_reuses_policy_and_user_catalog(self):
        with tempfile.TemporaryDirectory() as directory, \
             patch('sys.argv', ['sddm-lockout-status', '--watch', '--output', str(Path(directory) / 'status.json')]), \
             patch.object(STATUS, 'effective_policy', return_value=(self.policy(dir=directory), set())) as policy, \
             patch.object(STATUS, 'local_users', return_value=[]) as users, \
             patch.object(STATUS.time, 'sleep', side_effect=[None, KeyboardInterrupt]):
            with self.assertRaises(KeyboardInterrupt):
                STATUS.main()
            self.assertEqual(policy.call_count, 1)
            self.assertEqual(users.call_count, 1)
