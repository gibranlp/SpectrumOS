import fcntl
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from PIL import Image

spec = importlib.util.spec_from_file_location('webapps',Path(__file__).resolve().parents[1]/'scripts/spectrum_webapps.py')
web=importlib.util.module_from_spec(spec)
spec.loader.exec_module(web)


def png(color='red'):
    out=io.BytesIO()
    Image.new('RGB',(32,32),color).save(out,format='PNG')
    return out.getvalue()


class WebAppTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.env=patch.dict(os.environ,{'XDG_DATA_HOME':self.temp.name+'/data','XDG_CACHE_HOME':self.temp.name+'/cache'})
        self.env.start()
        self.store=web.Store()

    def tearDown(self):
        self.env.stop()
        self.temp.cleanup()

    def preview(self,html=b'<title>Example App</title>',responses=None):
        def fetch(url,limit,deadline):
            if url=='https://example.com/':return html,url
            if responses and url in responses:return responses[url],url
            raise ValueError('offline')
        with patch.object(web,'fetch',side_effect=fetch):return self.store.preview('example.com')

    def create(self,name='Example'):
        p=self.preview()
        with self.store.locked():return self.store.save({'name':name,'url':p['url'],'preview_token':p['token']})

    def test_browser_selection_is_saved_preserved_and_validated(self):
        app = self.create()
        self.assertEqual(app['browser'], 'auto')
        for browser in ('brave', 'chrome'):
            saved = self.store.save({**app, 'browser': browser})
            self.assertEqual(self.store.read(app['id'])['browser'], browser)
            request = dict(saved)
            request.pop('browser')
            self.assertEqual(self.store.save(request)['browser'], browser)
        with self.assertRaises(ValueError):
            self.store.save({**app, 'browser': 'sh -c arbitrary'})
        self.assertEqual(self.store.read(app['id'])['browser'], 'chrome')

    def test_url_normalization(self):
        self.assertEqual(web.normalize_url('youtube.com'),'https://youtube.com/')
        self.assertEqual(web.normalize_url('https://münich.example/x'),'https://xn--mnich-kva.example/x')

    def test_invalid_urls(self):
        for url in ['https://user:pass@example.com','file:///etc/passwd','https://example.com:bad','https://example.com/\nBad','https://example.com\\evil','']:
            with self.subTest(url=url),self.assertRaises(ValueError):web.normalize_url(url)

    def test_domain_boundaries(self):
        self.assertTrue(web.domain_allowed('https://video.example.com/x',['example.com']))
        for url in ['https://example.com.evil.com','https://notexample.com','file:///example.com','https://user@example.com']:
            self.assertFalse(web.domain_allowed(url,['example.com']))

    def test_manifest_priority(self):
        p=self.preview(b'<title>Fallback</title><link rel="manifest" href="/app.json"><link rel="icon" href="/icon.png">',{
            'https://example.com/app.json':json.dumps({'name':'Manifest App','icons':[{'src':'/manifest.png'}]}).encode(),
            'https://example.com/manifest.png':png('blue'),'https://example.com/icon.png':png()})
        self.assertEqual(p['name'],'Manifest App')
        self.assertEqual(p['icon_source'],'manifest')
        self.assertEqual(Image.open(p['icon']).getpixel((128,128))[:3],(0,0,255))

    def test_broken_manifest_fallback(self):
        p=self.preview(b'<link rel="manifest" href="/app.json"><link rel="icon" href="/icon.png">',{
            'https://example.com/app.json':b'not json','https://example.com/icon.png':png()})
        self.assertEqual(p['icon_source'],'favicon')

    def test_apple_touch_fallback(self):
        p=self.preview(b'<link rel="apple-touch-icon" href="/apple.png">',{'https://example.com/apple.png':png()})
        self.assertEqual(p['icon_source'],'apple-touch-icon')

    def test_offline_generated_preview(self):
        with patch.object(web,'fetch',side_effect=OSError('offline')):p=self.store.preview('example.com')
        self.assertTrue(p['warning'])
        self.assertEqual(p['icon_source'],'generated')
        self.assertEqual(Image.open(io.BytesIO(Path(p['icon']).read_bytes())).size,(256,256))
        self.assertEqual(self.store.listing()['apps'],[])
        self.assertFalse(self.store.desktops.exists())

    def test_duplicate_services_isolated(self):
        a,b=self.create('Personal'),self.create('Work')
        self.assertNotEqual(a['id'],b['id'])
        self.assertEqual(len(self.store.listing()['apps']),2)
        for app in [a,b]:
            text=self.store.desktop_path(app['id']).read_text()
            self.assertIn('StartupWMClass=spectrum-webapp-'+app['id'],text)
            self.assertIn('Exec=/usr/lib/spectrumos/spectrum-webapp '+app['id'],text)

    def test_edit_preserves_profile(self):
        app=self.create()
        profile=self.store.folder(app['id'])/'profile/Cookies'
        web.atomic(profile,b'private')
        result=self.store.save(dict(app,name='Work',url='https://work.example.org',allowed_domains=['accounts.example.org']))
        self.assertEqual(result['id'],app['id'])
        self.assertEqual(profile.read_bytes(),b'private')
        self.assertEqual(result['allowed_domains'],['accounts.example.org','work.example.org'])

    def test_custom_icon_copied(self):
        app=self.create()
        source=Path(self.temp.name)/'custom icon.png'
        source.write_bytes(png('blue'))
        result=self.store.save(dict(app,icon_path=source.as_uri()))
        source.unlink()
        self.assertEqual(Image.open(result['icon']).getpixel((128,128))[:3],(0,0,255))
        self.assertEqual(self.store.listing()['apps'][0]['icon_bounds'], [112, 112, 32, 32])

    def test_edited_icon_changes_launcher_path_and_cleans_previous_icon(self):
        app=self.create()
        source=Path(self.temp.name)/'new.png'
        source.write_bytes(png('blue'))
        result=self.store.save(dict(app,icon_path=str(source)))
        self.assertNotEqual(result['icon'],app['icon'])
        self.assertFalse(Path(app['icon']).exists())
        self.assertIn(result['icon'],self.store.desktop_path(app['id']).read_text())

    def test_url_change_invalidates_preview(self):
        p=self.preview()
        with self.assertRaisesRegex(ValueError,'URL changed'):self.store.save({'name':'App','url':'other.example','preview_token':p['token']})

    def test_create_requires_preview(self):
        with self.assertRaisesRegex(ValueError,'Preview'):self.store.save({'name':'App','url':'example.com'})
        self.assertEqual(self.store.listing()['apps'],[])

    def test_name_does_not_inject_desktop_command(self):
        app=self.create('Example\nExec=touch /tmp/pwned')
        self.assertEqual(self.store.desktop_path(app['id']).read_text().count('\nExec='),1)

    def test_identifier_traversal_rejected(self):
        for identifier in ['../escape','/tmp/example','bad',None]:
            with self.assertRaises(ValueError):self.store.folder(identifier)

    def test_remove_complete_and_other_app_preserved(self):
        app,other=self.create(),self.create('Other')
        web.atomic(self.store.folder(app['id'])/'profile/Cookies',b'private')
        web.atomic(self.store.cache/app['id']/'Cache',b'cache')
        self.store.remove(app['id'])
        self.assertFalse(self.store.folder(app['id']).exists())
        self.assertFalse((self.store.cache/app['id']).exists())
        self.assertFalse(self.store.desktop_path(app['id']).exists())
        self.assertTrue(self.store.folder(other['id']).exists())

    def test_running_app_remove_protected(self):
        app=self.create()
        with (self.store.folder(app['id'])/'running.lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            with self.assertRaisesRegex(ValueError,'Close this web app'):self.store.remove(app['id'])
        self.assertTrue(self.store.desktop_path(app['id']).exists())

    def test_running_app_cannot_keep_stale_domains_after_edit(self):
        app=self.create()
        with (self.store.folder(app['id'])/'running.lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            with self.assertRaisesRegex(ValueError,'Close this web app'):
                self.store.save(dict(app,allowed_domains=['changed.example']))
        self.assertEqual(self.store.read(app['id'])['allowed_domains'],['example.com'])

    def test_failed_desktop_write_rollback(self):
        app=self.create()
        before=self.store.read(app['id'])
        original=web.atomic
        def fail(path,data,mode=0o600):
            if path.suffix=='.desktop' and b'Changed' in data:raise OSError('disk full')
            original(path,data,mode)
        with patch.object(web,'atomic',side_effect=fail),self.assertRaises(OSError):self.store.save(dict(app,name='Changed'))
        self.assertEqual(self.store.read(app['id']),before)

    def test_corrupt_record_keeps_other_apps(self):
        app=self.create()
        web.atomic(self.store.folder('a'*32)/'app.json',b'bad')
        result=self.store.listing()
        self.assertEqual(len(result['apps']),1)
        self.assertEqual(result['apps'][0]['id'],app['id'])
        self.assertEqual(len(result['warnings']),1)

    def test_launcher_ownership_checked(self):
        app=self.create()
        web.atomic(self.store.desktop_path(app['id']),b'[Desktop Entry]\nName=Other\n')
        with self.assertRaisesRegex(ValueError,'different application'):self.store.remove(app['id'])


    def test_svg_icon_is_rasterized(self):
        data=web.image_png(b'<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="blue"/></svg>')
        with Image.open(io.BytesIO(data)) as image:
            self.assertEqual(image.size,(256,256))
            self.assertEqual(image.getpixel((128,128))[:3],(0,0,255))

    def test_www_main_domain_allows_bare_domain_and_subdomains(self):
        app=self.create()
        edited=self.store.save(dict(app,url='https://www.example.com/'))
        self.assertEqual(edited['domain'],'example.com')
        self.assertTrue(web.domain_allowed('https://example.com/',edited['allowed_domains']))
        self.assertTrue(web.domain_allowed('https://m.example.com/',edited['allowed_domains']))

    def test_svg_text_has_offscreen_font_support(self):
        data=web.image_png(b'<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><text x="0" y="20">App</text></svg>')
        with Image.open(io.BytesIO(data)) as image:
            self.assertEqual(image.size,(256,256))

    def test_svg_external_file_references_rejected(self):
        with self.assertRaisesRegex(ValueError,'external files'):
            web.image_png(b'<svg xmlns="http://www.w3.org/2000/svg"><image href="file:///tmp/private.png"/></svg>')

    def test_ipv6_urls_and_exact_domain(self):
        self.assertEqual(web.normalize_url('http://[::1]:8080'),'http://[::1]:8080/')
        self.assertTrue(web.domain_allowed('http://[::1]:8080/',['::1']))
        self.assertFalse(web.domain_allowed('http://[::2]/',['::1']))

    def test_used_preview_is_cleaned_after_save(self):
        preview=self.preview()
        self.store.save({'name':'App','url':preview['url'],'preview_token':preview['token']})
        self.assertFalse((self.store.previews/preview['token']).exists())

    def test_non_object_record_does_not_break_list(self):
        self.create()
        web.atomic(self.store.folder('b'*32)/'app.json',b'[]')
        self.assertEqual(len(self.store.listing()['apps']),1)
        self.assertEqual(len(self.store.listing()['warnings']),1)

    def test_private_storage_permissions(self):
        app=self.create()
        self.assertEqual(self.store.folder(app['id']).stat().st_mode&0o777,0o700)
        self.assertEqual((self.store.folder(app['id'])/'app.json').stat().st_mode&0o777,0o600)
        self.assertEqual(self.store.desktop_path(app['id']).stat().st_mode&0o777,0o644)


if __name__=='__main__':unittest.main()


class BrowserRuntimeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import sys
        sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'scripts'))

    def test_explicit_browser_does_not_fall_back(self):
        import sys
        sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'scripts'))
        import spectrum_webapp_runtime as runtime
        config = {'id':'a'*32, 'url':'https://example.com/'}
        for browser, executable in [('brave', 'brave'), ('chrome', 'google-chrome-stable')]:
            with patch.object(runtime.shutil, 'which', side_effect=lambda name: '/usr/bin/' + name):
                command = runtime.browser_command({**config, 'browser':browser}, Path('/tmp/app'), Path('/tmp/cache'))
            self.assertEqual(command[0], '/usr/bin/' + executable)
            with patch.object(runtime.shutil, 'which', return_value=None):
                with self.assertRaisesRegex(ValueError, 'Install'):
                    runtime.browser_command({**config, 'browser':browser}, Path('/tmp/app'), Path('/tmp/cache'))
        with self.assertRaises(ValueError):
            runtime.browser_command({**config, 'browser':'invalid'}, Path('/tmp/app'), Path('/tmp/cache'))

    def test_native_browser_profile_is_private_and_app_specific(self):
        import sys
        sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'scripts'))
        import spectrum_webapp_runtime as runtime
        with patch.object(runtime.shutil, 'which', side_effect=lambda name: '/usr/bin/chromium' if name == 'chromium' else None):
            first = runtime.browser_command({'id':'a'*32,'url':'https://youtube.com/'}, Path('/tmp/apps/a'), Path('/tmp/cache/a'))
            second = runtime.browser_command({'id':'b'*32,'url':'https://youtube.com/'}, Path('/tmp/apps/b'), Path('/tmp/cache/b'))
        self.assertNotIn('--no-startup-window', first)
        self.assertNotIn('--remote-debugging-pipe', first)
        self.assertFalse(any(option.startswith('--remote-debugging-port') for option in first))
        self.assertIn('--app=https://youtube.com/', first)
        self.assertIn('--user-data-dir=/tmp/apps/a/browser-profile', first)
        self.assertIn('--disk-cache-dir=/tmp/cache/a/browser', first)
        self.assertIn('--class=spectrum-webapp-'+'a'*32, first)
        self.assertNotEqual(first, second)
        self.assertNotIn('--no-sandbox', first)
        self.assertFalse(any('user-agent' in option for option in first))

    def test_brave_is_preferred_and_has_its_own_profile(self):
        import spectrum_webapp_runtime as runtime
        with patch.object(runtime.shutil, 'which', side_effect=lambda name: '/usr/bin/' + name):
            command = runtime.browser_command({'id':'a'*32,'url':'https://youtube.com/'}, Path('/tmp/apps/a'), Path('/tmp/cache/a'))
        self.assertEqual(command[0], '/usr/bin/brave')
        self.assertIn('--user-data-dir=/tmp/apps/a/browser-profile-brave', command)
        self.assertIn('--disk-cache-dir=/tmp/cache/a/browser-brave', command)
        self.assertFalse(any('disable-brave' in option for option in command))

    def test_missing_native_browser_has_actionable_error(self):
        import spectrum_webapp_runtime as runtime
        with patch.object(runtime.shutil, 'which', return_value=None):
            with self.assertRaisesRegex(ValueError, 'Install Chromium'):
                runtime.browser_command({}, Path('/tmp/a'), Path('/tmp/cache'))
