import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('spectrum_session', ROOT / 'scripts/spectrum_session.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class SessionMonitorTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.root = Path(self.folder.name)
        self.env = patch.dict(os.environ, {'XDG_RUNTIME_DIR': str(self.root / 'runtime'), 'XDG_STATE_HOME': str(self.root / 'state')})
        self.env.start()
        self.addCleanup(self.env.stop)
        (self.root / 'runtime').mkdir()
        (self.root / 'state').mkdir()
        self.monitor = module.SessionMonitor()
        self.addCleanup(self.monitor.close)

    def value(self):
        return json.loads(self.monitor.destination.read_text())

    def write_status(self, focus='Local', updated=100):
        directory = self.root / 'runtime/ukvm'
        directory.mkdir(exist_ok=True)
        temporary = directory / 'next.toml'
        temporary.write_text(f'state = "running"\nfocus = "{focus}"\nupdated = {updated}\nactive_peer = "peer-a"\n')
        temporary.replace(directory / 'status.toml')

    def test_unchanged_local_status_does_not_rewrite_shared_file(self):
        self.write_status()
        self.monitor.refresh()
        before = self.monitor.destination.stat().st_mtime_ns
        self.write_status(updated=101)
        self.monitor.refresh()
        self.assertEqual(before, self.monitor.destination.stat().st_mtime_ns)
        self.assertEqual(self.value()['ukvm']['data']['runtime']['snapshot']['updated'], 0)

    def test_controlled_updates_keep_expiry_and_peer_label(self):
        peers = self.root / 'state/ukvm'
        peers.mkdir()
        (peers / 'peers.toml').write_text('[[peers]]\nid = "peer-a"\nalias = "Other desktop"\naddress = "private-address"\n')
        self.write_status('Controlled', 100)
        self.monitor.refresh()
        value = self.value()['ukvm']['data']
        self.assertEqual(value['runtime']['snapshot']['updated'], 100)
        self.assertEqual(value['peers'], [{'node_id':'peer-a', 'name':'Other desktop'}])
        self.assertNotIn('private-address', json.dumps(value))
        self.write_status('Controlled', 101)
        self.monitor.refresh()
        self.assertEqual(self.value()['ukvm']['data']['runtime']['snapshot']['updated'], 101)

    def test_watch_recovers_directory_creation_and_atomic_replacement(self):
        self.write_status('Controlled', 200)
        with patch.object(module.shutil, 'which', return_value=None):
            self.monitor.wait(0.02)
            self.write_status('Controlled', 201)
            self.monitor.wait(0.02)
        self.assertEqual(self.value()['ukvm']['data']['runtime']['snapshot']['updated'], 201)
        (self.root / 'runtime/ukvm/status.toml').unlink()
        self.monitor.refresh()
        self.assertEqual(self.value()['ukvm']['data']['runtime']['state'], 'stopped')

    def test_network_subscription_is_single_and_is_reaped_on_close(self):
        helper = self.root / 'nmcli'
        helper.write_text('#!/bin/sh\nexec sleep 30\n')
        helper.chmod(0o755)
        with patch.dict(os.environ, {'PATH': str(self.root) + os.pathsep + os.environ['PATH']}):
            self.monitor.start_network()
            first = self.monitor.network
            self.monitor.start_network()
            self.assertIs(first, self.monitor.network)
            self.monitor.stop_network()
            self.assertIsNotNone(first.poll())
            self.assertIsNone(self.monitor.network)

    def test_focus_creation_and_atomic_replacement_are_observed(self):
        directory = self.root / 'state/spectrumos/focus'
        directory.mkdir(parents=True)
        (directory / 'state.json').write_text('{"phase":"work"}')
        with patch.object(module.shutil, 'which', return_value=None):
            self.monitor.wait(0.02)
            before = self.value()['focus_revision']
            temporary = directory / 'new.json'
            temporary.write_text('{"phase":"paused"}')
            temporary.replace(directory / 'state.json')
            self.monitor.wait(0.02)
        self.assertTrue(before)
        self.assertNotEqual(before, self.value()['focus_revision'])

    def test_invalid_status_and_precise_revision(self):
        self.assertLess(self.monitor.network_revision, 2**53)
        directory = self.root / 'runtime/ukvm'
        directory.mkdir()
        (directory / 'status.toml').write_text('broken = [')
        self.monitor.refresh()
        self.assertEqual(self.value()['ukvm']['data']['runtime']['state'], 'stopped')


if __name__ == '__main__':
    unittest.main()
