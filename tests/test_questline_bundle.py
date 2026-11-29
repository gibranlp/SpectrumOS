import hashlib
import json
from pathlib import Path
import re
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class QuestlineBundleTests(unittest.TestCase):
    def test_package_pins_the_audited_native_bundle(self):
        manifest = json.loads((ROOT / 'integrations/questline/bundle.json').read_text())
        recipe = (ROOT / 'packages/spectrum-desktop/PKGBUILD').read_text()
        metadata = (ROOT / 'packages/spectrum-desktop/.SRCINFO').read_text()
        self.assertIn(manifest['sha256'][:16], manifest['archive'])
        self.assertIn('deleted_ritual_history_quarantine', manifest['additional_fixes'])
        for text in (recipe, metadata):
            self.assertIn(manifest['archive'], text)
            self.assertIn(manifest['sha256'], text)
            self.assertNotIn(manifest['base_archive'], text)
        version = re.search(r'^_questline_version=(.+)$', recipe, re.MULTILINE).group(1)
        self.assertEqual(version, manifest['version'])
        self.assertIn('usr/share/doc/spectrum-desktop/questline-bundle.json', recipe)

    def test_cached_bundle_contains_the_audited_binary_and_native_sources(self):
        manifest = json.loads((ROOT / 'integrations/questline/bundle.json').read_text())
        archive = ROOT / 'packages/spectrum-desktop' / manifest['archive']
        if not archive.is_file():
            self.skipTest('The release bundle is not cached in this checkout')
        self.assertEqual(hashlib.sha256(archive.read_bytes()).hexdigest(), manifest['sha256'])
        files = {'questline-' + manifest['version'] + '-linux-x86_64': manifest['binary_sha256']}
        files.update({'questline-spectrum-source/' + name: sha for name, sha in manifest['source_modules'].items()})
        for name, expected in files.items():
            data = subprocess.check_output(['tar', '-xOf', str(archive), name])
            self.assertEqual(hashlib.sha256(data).hexdigest(), expected, name)
