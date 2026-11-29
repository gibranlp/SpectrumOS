from __future__ import annotations

import ctypes
import json
import os
from pathlib import Path
import selectors
import shutil
import subprocess
import time
import tomllib


class SessionMonitor:
    def __init__(self):
        self.runtime = Path(os.environ.get('XDG_RUNTIME_DIR') or f'/run/user/{os.getuid()}')
        self.state = Path(os.environ.get('XDG_STATE_HOME') or Path.home() / '.local/state')
        self.destination = self.runtime / 'spectrumos/session-status.json'
        self.selector = selectors.DefaultSelector()
        self.libc = ctypes.CDLL(None, use_errno=True)
        self.libc.inotify_init1.argtypes = [ctypes.c_int]
        self.libc.inotify_init1.restype = ctypes.c_int
        self.libc.inotify_add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
        self.libc.inotify_add_watch.restype = ctypes.c_int
        self.fd = self.libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
        self.watched = {}
        if self.fd >= 0:
            self.selector.register(self.fd, selectors.EVENT_READ, 'files')
        self.network = None
        self.network_revision = time.time_ns() // 1_000_000
        self.last = None
        self.telemetry = {}
        self.retry_at = 0
        self.refresh_watches()
        self.refresh()

    def refresh_watches(self):
        paths = [self.runtime, self.runtime / 'ukvm', self.state, self.state / 'ukvm', self.state / 'spectrumos', self.state / 'spectrumos/focus']
        if self.fd < 0:
            return
        for path in paths:
            try:
                identity = (path.stat().st_dev, path.stat().st_ino)
                if self.watched.get(path) == identity:
                    continue
                # Se vigila el directorio para conservar los cambios hechos por reemplazo atómico.
                mask = 0x00000008 | 0x00000080 | 0x00000100 | 0x00000200 | 0x00000400 | 0x00000800
                if self.libc.inotify_add_watch(self.fd, os.fsencode(path), mask) >= 0:
                    self.watched[path] = identity
            except OSError:
                self.watched.pop(path, None)

    @staticmethod
    def read_toml(path):
        try:
            return tomllib.loads(path.read_text())
        except (OSError, ValueError):
            return {}

    def ukvm_record(self):
        status = self.read_toml(self.runtime / 'ukvm/status.toml')
        peers = self.read_toml(self.state / 'ukvm/peers.toml').get('peers', [])
        if not isinstance(peers, list):
            peers = []
        snapshot = {key: status.get(key) for key in ('state', 'focus', 'updated', 'active_peer', 'pid')}
        if snapshot['focus'] != 'Controlled':
            snapshot['updated'] = 0
        return {'schema_version': 1, 'ok': True, 'data': {
            'runtime': {'state': 'running' if status.get('state') == 'running' else 'stopped', 'snapshot': snapshot},
            'peers': [{'node_id': row.get('id'), 'name': row.get('alias', '')} for row in peers if isinstance(row, dict)]}}

    def focus_revision(self):
        try:
            value = (self.state / 'spectrumos/focus/state.json').stat()
            return f'{value.st_ino}:{value.st_mtime_ns}:{value.st_size}'
        except OSError:
            return ''

    def refresh(self):
        self.refresh_watches()
        value = {'schema': 1, 'network_revision': self.network_revision, 'ukvm': self.ukvm_record(), 'telemetry': self.telemetry, 'focus_revision': self.focus_revision()}
        if value == self.last:
            return
        self.destination.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        temporary = self.destination.with_suffix('.tmp')
        temporary.write_text(json.dumps(value) + '\n')
        temporary.chmod(0o600)
        temporary.replace(self.destination)
        self.last = value

    def start_network(self):
        if self.network is not None or time.monotonic() < self.retry_at or not shutil.which('nmcli'):
            return
        try:
            self.network = subprocess.Popen(['nmcli', 'monitor'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        except OSError:
            self.retry_at = time.monotonic() + 5
            return
        os.set_blocking(self.network.stdout.fileno(), False)
        self.selector.register(self.network.stdout, selectors.EVENT_READ, 'network')
        self.network_revision += 1

    def stop_network(self):
        if self.network is None:
            return
        self.selector.unregister(self.network.stdout)
        if self.network.poll() is None:
            self.network.terminate()
            try:
                self.network.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.network.kill()
                self.network.wait()
        self.network.stdout.close()
        self.network = None
        self.retry_at = time.monotonic() + 5

    def wait(self, timeout):
        self.start_network()
        for key, _ in self.selector.select(min(timeout, 1) if self.fd < 0 else timeout):
            if key.data == 'files':
                try:
                    os.read(self.fd, 65536)
                except BlockingIOError:
                    pass
            else:
                data = os.read(self.network.stdout.fileno(), 65536)
                if data:
                    self.network_revision += 1
                else:
                    self.stop_network()
        self.refresh()

    def close(self):
        self.stop_network()
        self.selector.close()
        if self.fd >= 0:
            os.close(self.fd)
