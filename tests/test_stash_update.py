import hashlib
import importlib.machinery
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader('stash_update_test', str(ROOT / 'scripts/stash-update'))
spec = importlib.util.spec_from_loader(loader.name, loader)
updater = importlib.util.module_from_spec(spec)
loader.exec_module(updater)


def executable(suffix=b''):
    header = bytearray(64)
    header[:6] = b'\x7fELF\x02\x01'
    header[18:20] = b'\x3e\x00'
    return bytes(header) + suffix


class StashUpdateTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        self.target = self.root / 'bin/stash'
        self.target.parent.mkdir()
        self.target.write_bytes(b'original executable')
        self.state = self.root / 'state/release.json'
        self.bundle = self.root / 'bundle.json'
        self.body = executable(b'release 1.0.0')
        self.setup_release()
        self.downloads = 0

    def tearDown(self):
        self.temporary.cleanup()

    def setup_release(self):
        self.digest = hashlib.sha256(self.body).hexdigest()
        self.manifest = f'{self.digest}  {updater.ASSET}\n'.encode()
        base = updater.BASE + '/v1.0.0'
        self.release = {'tag_name': 'v1.0.0', 'draft': False, 'prerelease': False,
                        'published_at': '2026-11-18T20:35:06Z', 'assets': []}
        for name, body in [(updater.ASSET, self.body), ('SHA256SUMS', self.manifest)]:
            self.release['assets'].append({'name': name, 'state': 'uploaded', 'size': len(body),
                'digest': 'sha256:' + hashlib.sha256(body).hexdigest(), 'browser_download_url': f'{base}/{name}'})

    def fetch(self, url, limit):
        if url == updater.API:
            return json.dumps(self.release).encode()
        self.assertTrue(url.endswith('/SHA256SUMS'))
        return self.manifest

    def download(self, url):
        self.downloads += 1
        self.assertTrue(url.endswith('/stash-linux-x86_64'))
        return io.BytesIO(self.body)

    def update(self, apply=True, download=None):
        return updater.update(self.target, self.state, self.bundle, apply=apply,
                              fetch=self.fetch, download=download or self.download)

    def test_check_does_not_download_or_write(self):
        self.assertEqual(self.update(apply=False), {'status': 'available', 'version': '1.0.0'})
        self.assertEqual(self.downloads, 0)
        self.assertFalse(self.state.parent.exists())
        self.assertEqual(self.target.read_bytes(), b'original executable')

    def test_missing_binary_is_installed_even_if_old_state_is_incomplete(self):
        self.target.unlink()
        self.bundle.write_text(json.dumps({'version': '2.0.0'}))
        self.assertEqual(self.update()['status'], 'updated')
        self.assertEqual(self.target.read_bytes(), self.body)

    def test_verified_release_is_installed_atomically_and_recorded(self):
        self.assertEqual(self.update()['status'], 'updated')
        self.assertEqual(self.target.read_bytes(), self.body)
        self.assertEqual(self.target.stat().st_mode & 0o777, 0o755)
        self.assertEqual(json.loads(self.state.read_text())['sha256'], self.digest)
        self.assertFalse(list(self.target.parent.glob('.stash-update-*')))

    def test_current_binary_is_not_downloaded_again(self):
        self.target.write_bytes(self.body)
        self.assertEqual(self.update()['status'], 'current')
        self.assertEqual(self.downloads, 0)
        self.assertEqual(json.loads(self.state.read_text())['version'], '1.0.0')

    def test_a_verified_newer_local_version_is_kept(self):
        self.bundle.write_text(json.dumps({'version': '2.0.0', 'sha256': updater.file_hash(self.target)}))
        self.assertEqual(self.update()['status'], 'newer-local')
        self.assertEqual(self.downloads, 0)
        self.assertEqual(self.target.read_bytes(), b'original executable')

    def test_failed_or_truncated_download_keeps_original_and_removes_temporary_file(self):
        for body in [b'bad', self.body[:-1], self.body + b'extra']:
            with self.subTest(body=body):
                with self.assertRaises(ValueError):
                    self.update(download=lambda _url: io.BytesIO(body))
                self.assertEqual(self.target.read_bytes(), b'original executable')
                self.assertFalse(list(self.target.parent.glob('.stash-update-*')))
                self.assertFalse(self.state.exists())

    def test_transport_error_preserves_the_binary(self):
        def broken(_url):
            raise OSError('connection failed')
        with self.assertRaises(OSError):
            self.update(download=broken)
        self.assertEqual(self.target.read_bytes(), b'original executable')
        self.assertFalse(list(self.target.parent.glob('.stash-update-*')))

    def test_another_updater_changing_the_file_wins(self):
        def changed(_url):
            self.target.write_bytes(b'another update')
            return io.BytesIO(self.body)
        with self.assertRaisesRegex(RuntimeError, 'changed during'):
            self.update(download=changed)
        self.assertEqual(self.target.read_bytes(), b'another update')
        self.assertFalse(self.state.exists())

    def test_a_non_executable_payload_is_rejected_even_with_matching_checksums(self):
        self.body = b'not an executable' * 10
        self.setup_release()
        with self.assertRaisesRegex(ValueError, 'executable'):
            self.update()
        self.assertEqual(self.target.read_bytes(), b'original executable')

    def test_incomplete_prerelease_and_unexpected_asset_urls_are_rejected(self):
        for key, value in [('draft', True), ('prerelease', True), ('tag_name', 'v1.0.1-rc1'), ('published_at', None)]:
            with self.subTest(key=key):
                self.setup_release(); self.release[key] = value
                with self.assertRaises(ValueError):
                    self.update()
        self.setup_release(); self.release['assets'][0]['browser_download_url'] = 'https://example.com/stash'
        with self.assertRaises(ValueError):
            self.update()
        self.setup_release(); self.release['assets'][0]['state'] = 'new'
        with self.assertRaises(ValueError):
            self.update()

    def test_disagreeing_metadata_or_manifest_digests_are_rejected(self):
        self.release['assets'][0]['digest'] = 'sha256:' + '0' * 64
        with self.assertRaisesRegex(ValueError, 'disagree'):
            self.update()
        self.setup_release(); self.manifest = self.manifest.replace(self.digest.encode(), b'0' * 64)
        with self.assertRaisesRegex(ValueError, 'GitHub digest'):
            self.update()
        self.assertEqual(self.target.read_bytes(), b'original executable')

    def test_symbolic_links_are_not_replaced(self):
        self.target.unlink()
        original = self.root / 'custom-stash'
        original.write_bytes(b'custom executable')
        self.target.symlink_to(original)
        with self.assertRaisesRegex(ValueError, 'symbolic link'):
            self.update()
        self.assertTrue(self.target.is_symlink())
        self.assertEqual(original.read_bytes(), b'custom executable')

    def test_packaging_and_installer_include_the_helper_and_bundle_identity(self):
        identity = json.loads((ROOT / 'integrations/stash/release.json').read_text())
        recipe = (ROOT / 'packages/spectrum-desktop/PKGBUILD').read_text()
        metadata = (ROOT / 'packages/spectrum-desktop/.SRCINFO').read_text()
        installer = (ROOT / 'install.sh').read_text()
        self.assertEqual(identity['source'], 'https://github.com/gibranlp/stash/releases/tag/v' + identity['version'])
        for content in (recipe, metadata):
            self.assertIn(identity['sha256'], content)
            self.assertIn('stash-' + identity['version'] + '-linux-x86_64' if content == metadata else '_stash_version=' + identity['version'], content)
        for content in (recipe, installer):
            self.assertIn('stash-update', content)
            self.assertIn('integrations/stash/release.json', content)
            self.assertIn('docs/stash-updates.md', content)


if __name__ == '__main__':
    unittest.main()
