import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class BreakBackendTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        mock = self.directory / 'notify-send'
        mock.write_text('#!/usr/bin/env python3\nimport json, os, pathlib, sys\n'
                        'pathlib.Path(os.environ["NOTIFY_ARGS"]).write_text(json.dumps(sys.argv[1:]))\n'
                        'print(os.environ.get("NOTIFY_CHOICE", ""))\n')
        mock.chmod(0o755)
        self.environment = {**os.environ, 'XDG_CONFIG_HOME': str(self.directory),
                            'PATH': str(self.directory) + os.pathsep + os.environ['PATH'],
                            'NOTIFY_ARGS': str(self.directory / 'args.json')}

    def run_backend(self, *args, success=True):
        result = subprocess.run([str(ROOT / 'scripts/spectrum-breaks'), *args], env=self.environment,
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 0 if success else 1, result.stdout + result.stderr)
        return json.loads(result.stdout)

    def test_opt_in_persists_and_rejects_invalid_type(self):
        self.assertFalse(self.run_backend('status')['settings']['enforce_breaks'])
        self.run_backend('configure', '{"enforce_breaks":true}')
        self.assertTrue(self.run_backend('status')['settings']['enforce_breaks'])
        self.assertFalse(self.run_backend('configure', '{"enforce_breaks":1}', success=False)['ok'])
        self.assertTrue(self.run_backend('status')['settings']['enforce_breaks'])

    def test_notification_actions_and_exhausted_snoozes(self):
        self.environment['NOTIFY_CHOICE'] = '30'
        self.assertEqual(self.run_backend('warning', '0')['snooze'], 30)
        args = json.loads((self.directory / 'args.json').read_text())
        self.assertEqual([arg.split('=')[1] for arg in args if arg.startswith('--action=')], ['5', '10', '30'])
        self.assertIn('--expire-time=10000', args)
        self.assertIn('--hint=string:x-spectrum-break:warning', args)
        self.environment['NOTIFY_CHOICE'] = ''
        self.assertEqual(self.run_backend('warning', '2')['snooze'], 0)
        args = json.loads((self.directory / 'args.json').read_text())
        self.assertFalse(any(arg.startswith('--action=') for arg in args))


if __name__ == '__main__':
    unittest.main()
