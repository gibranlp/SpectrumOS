import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
import datetime
import runpy
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "configs/fastfetch/config.jsonc"


class InstallationAgeTests(unittest.TestCase):
    def setUp(self):
        self.api = runpy.run_path(str(ROOT / "scripts/fastfetch-install-age"))

    def test_first_base_install_is_used_instead_of_later_updates(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "var/log").mkdir(parents=True)
            (root / "var/log/pacman.log").write_text(
                '[2026-08-30T15:48:14+0000] [ALPM] installed filesystem (1-1)\n'
                '[2026-12-01T10:00:00+0000] [ALPM] upgraded filesystem (1-1 -> 2-1)\n')
            installed, estimated = self.api['installation_date'](root)
            self.assertFalse(estimated)
            now = datetime.datetime(2026, 12, 2, 15, 48, 14, tzinfo=datetime.timezone.utc)
            self.assertEqual(self.api['format_age'](installed, estimated, now), '94 days · since 2026-08-30')

    def test_filesystem_birth_fallback_is_marked_as_estimated_and_unknown_is_safe(self):
        with tempfile.TemporaryDirectory() as directory, patch('subprocess.run') as run:
            run.return_value.stdout = '1788104894'
            installed, estimated = self.api['installation_date'](Path(directory))
            self.assertTrue(estimated)
            self.assertTrue(self.api['format_age'](installed, estimated).startswith('~'))
            run.return_value.stdout = '0'
            self.assertEqual(self.api['format_age'](*self.api['installation_date'](Path(directory))), 'Unavailable')
        tomorrow = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=1)
        self.assertEqual(self.api['format_age'](tomorrow), 'Unavailable')


@unittest.skipUnless(shutil.which("fastfetch"), "Fastfetch is not installed")
class FastfetchTests(unittest.TestCase):
    def test_system_information_and_safe_piped_output(self):
        result = subprocess.run(
            ["fastfetch", "--config", str(CONFIG), "--format", "json"],
            capture_output=True, text=True, check=True,
        )
        modules = json.loads(result.stdout)
        self.assertTrue(any(item["type"] == "CPU" and "result" in item for item in modules))
        output = subprocess.check_output(["fastfetch", "--config", str(CONFIG), "--pipe", "true"])
        self.assertNotIn(b"\x89PNG", output)
        self.assertRegex(output.decode(), r'CPU\s+:')
        for category in ('SYSTEM', 'DESKTOP', 'HARDWARE', 'RESOURCES'):
            self.assertIn(category.encode(), output)

    def test_installation_age_command_is_shown(self):
        config = json.loads(CONFIG.read_text())
        command = next(module for module in config['modules'] if isinstance(module, dict) and module['type'] == 'command')
        command['text'] = str(ROOT / 'scripts/fastfetch-install-age')
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'config.jsonc'
            path.write_text(json.dumps(config))
            result = subprocess.run(['fastfetch', '--config', str(path), '--format', 'json'], capture_output=True, text=True, check=True)
        age = next(module for module in json.loads(result.stdout) if module['type'] == 'Command')
        self.assertIn('result', age)

    def test_live_configuration_staging_uses_the_shared_branding(self):
        builder = (ROOT / "scripts/build-iso").read_text()
        match = re.search(
            r'python - "\$project_root/configs/fastfetch/config.jsonc".*?<<\x27PY\x27\n(.*?)\nPY',
            builder, re.DOTALL,
        )
        self.assertIsNotNone(match)
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "config.jsonc"
            subprocess.run(["python3", "-c", match[1], str(CONFIG), str(output)], check=True)
            live = json.loads(output.read_text())
            self.assertEqual(live["logo"]["type"], "sixel")
            self.assertEqual(live["logo"]["source"], "/var/lib/spectrumos/appearance/lock-branding.png")
            subprocess.run(["fastfetch", "--config", str(output), "--format", "json"],
                           stdout=subprocess.DEVNULL, check=True)
