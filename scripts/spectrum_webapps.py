#!/usr/bin/env python3
import contextlib
import fcntl
import hashlib
from html.parser import HTMLParser
import io
import ipaddress
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from urllib.parse import urljoin, urlsplit, urlunsplit, unquote
from urllib.request import Request, build_opener, HTTPRedirectHandler
import uuid

ID = re.compile(r'[a-f0-9]{32}')
MAX_IMAGE = 4 * 1024 * 1024
_icon_application = None


def atomic(path, data, mode=0o600):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    fd, name = tempfile.mkstemp(prefix='.' + path.name, dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as stream:
            os.fchmod(stream.fileno(), mode)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)


def encoded(data):
    return (json.dumps(data, ensure_ascii=False, indent=2) + '\n').encode()


def host_name(value):
    value = value.strip().rstrip('.').lower()
    try:
        return str(ipaddress.ip_address(value))
    except ValueError:
        pass
    if not value or any(c in value for c in '/\\@:*?\x00\r\n'):
        raise ValueError('Enter allowed domains as host names, without paths or wildcards.')
    try:
        return str(ipaddress.ip_address(value))
    except ValueError:
        value = value.encode('idna').decode('ascii')
        if len(value) > 253 or any(not re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?', p) for p in value.split('.')):
            raise ValueError('Enter a valid domain name.')
        return value


def normalize_url(value):
    if not isinstance(value, str) or not value.strip() or len(value) > 8192:
        raise ValueError('Enter a valid website URL.')
    value = value.strip()
    if any(ord(c) < 32 for c in value) or '\\' in value:
        raise ValueError('Enter a valid website URL.')
    if '://' not in value:
        value = 'https://' + value
    parts = urlsplit(value)
    if parts.scheme not in ('http', 'https') or not parts.hostname or parts.username is not None or parts.password is not None:
        raise ValueError('Use an HTTP or HTTPS URL without embedded credentials.')
    host = host_name(parts.hostname)
    port = parts.port
    return urlunsplit((parts.scheme, ('[' + host + ']' if ':' in host else host) + (':' + str(port) if port else ''), parts.path or '/', parts.query, parts.fragment))


def main_domain(url):
    return urlsplit(url).hostname.removeprefix('www.')


def domain_allowed(url, domains):
    try:
        parts = urlsplit(url)
        host = host_name(parts.hostname or '')
        return parts.scheme in ('http', 'https') and parts.username is None and any(host == d or (':' not in d and host.endswith('.' + d)) for d in domains)
    except (ValueError, UnicodeError):
        return False


class Document(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.title = ''
        self.in_title = False
        self.name = ''
        self.manifests = []
        self.icons = []
        self.apple = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == 'title':
            self.in_title = True
        if tag == 'meta' and (attrs.get('name', '').lower() == 'application-name' or attrs.get('property', '').lower() == 'og:site_name'):
            self.name = attrs.get('content', '')[:120]
        if tag == 'link':
            rel = attrs.get('rel', '').lower().split()
            href = attrs.get('href', '')
            if 'manifest' in rel:
                self.manifests.append(href)
            elif 'icon' in rel:
                self.icons.append(href)
            elif 'apple-touch-icon' in rel or 'apple-touch-icon-precomposed' in rel:
                self.apple.append(href)

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False

    def handle_data(self, data):
        if self.in_title:
            self.title = (self.title + data)[:120]


class Redirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return super().redirect_request(req, fp, code, msg, headers, normalize_url(newurl))


def fetch(url, limit, deadline):
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise ValueError('Website inspection timed out.')
    request = Request(normalize_url(url), headers={'User-Agent': 'SpectrumOS-WebApps/2.0', 'Accept': '*/*'})
    with build_opener(Redirects()).open(request, timeout=min(4, remaining)) as response:
        if int(response.headers.get('Content-Length', '0')) > limit:
            raise ValueError('Website resource is too large.')
        chunks, size = [], 0
        while True:
            if time.monotonic() > deadline:
                raise ValueError('Website inspection timed out.')
            chunk = response.read(min(65536, limit + 1 - size))
            if not chunk:
                break
            chunks.append(chunk)
            size += len(chunk)
            if size > limit:
                raise ValueError('Website resource is too large.')
        return b''.join(chunks), normalize_url(response.geturl())


def image_png(data):
    from PIL import Image
    if len(data) > MAX_IMAGE:
        raise ValueError('Choose an icon smaller than 4 MiB.')
    if b'<svg' in data[:4096].lower():
        import xml.etree.ElementTree as ET
        if len(data) > 512*1024 or b'<!doctype' in data.lower():
            raise ValueError('SVG icon is too complex.')
        tree = ET.fromstring(data)
        for element in tree.iter():
            for key, value in element.attrib.items():
                if key.split('}')[-1] == 'href' and not value.startswith(('#', 'data:image/')):
                    raise ValueError('SVG icons must not reference external files.')
        from PyQt6.QtCore import QByteArray, QBuffer, QIODevice, Qt
        from PyQt6.QtGui import QGuiApplication, QImage, QPainter
        global _icon_application
        if QGuiApplication.instance() is None:
            _icon_application = QGuiApplication(['spectrum-webapp-icon', '-platform', 'offscreen'])
        from PyQt6.QtSvg import QSvgRenderer
        renderer = QSvgRenderer(QByteArray(data))
        if not renderer.isValid():
            raise ValueError('Invalid SVG icon.')
        renderer.setAnimationEnabled(False)
        image = QImage(256, 256, QImage.Format.Format_ARGB32)
        image.fill(Qt.GlobalColor.transparent)
        painter = QPainter(image)
        renderer.render(painter)
        painter.end()
        output = QByteArray()
        buffer = QBuffer(output)
        buffer.open(QIODevice.OpenModeFlag.WriteOnly)
        image.save(buffer, 'PNG')
        return bytes(output)
    with Image.open(io.BytesIO(data)) as image:
        if image.width * image.height > 16_000_000:
            raise ValueError('The icon dimensions are too large.')
        image = image.convert('RGBA')
        image.thumbnail((256, 256))
        canvas = Image.new('RGBA', (256, 256))
        canvas.alpha_composite(image, ((256-image.width)//2, (256-image.height)//2))
        output = io.BytesIO()
        canvas.save(output, format='PNG')
        return output.getvalue()


def generated_icon(domain):
    from PIL import Image, ImageDraw, ImageFont
    color = tuple(55 + v % 125 for v in hashlib.sha256(domain.encode()).digest()[:3])
    image = Image.new('RGB', (256, 256), color)
    draw = ImageDraw.Draw(image)
    try:
        font = ImageFont.truetype('/usr/share/fonts/TTF/DejaVuSans-Bold.ttf', 120)
    except OSError:
        font = ImageFont.load_default(size=120)
    draw.text((128, 128), domain.removeprefix('www.')[0].upper(), font=font, fill='white', anchor='mm')
    out = io.BytesIO()
    image.save(out, format='PNG')
    return out.getvalue()


def icon_bounds(path):
    from PIL import Image
    try:
        with Image.open(path, formats=["PNG"]) as image:
            if image.width > 256 or image.height > 256 or "A" not in image.getbands():
                return None
            bounds = image.getchannel("A").getbbox()
            if bounds and bounds != (0, 0, image.width, image.height):
                left, top, right, bottom = bounds
                return [left, top, right - left, bottom - top]
    except (OSError, ValueError, Image.DecompressionBombError):
        pass
    return None


class Store:
    def __init__(self):
        home = Path.home()
        self.data = Path(os.environ.get('XDG_DATA_HOME', home/'.local/share'))
        self.root = self.data/'spectrumos/webapps'
        self.apps = self.root/'apps'
        self.cache = Path(os.environ.get('XDG_CACHE_HOME', home/'.cache'))/'spectrumos/webapps'
        self.previews = self.cache/'previews'
        self.desktops = self.data/'applications'

    @contextlib.contextmanager
    def locked(self):
        self.root.mkdir(parents=True, exist_ok=True, mode=0o700)
        with (self.root/'.lock').open('a') as stream:
            os.chmod(stream.name, 0o600)
            fcntl.flock(stream, fcntl.LOCK_EX)
            yield

    def folder(self, identifier):
        if not isinstance(identifier, str) or not ID.fullmatch(identifier):
            raise ValueError('Invalid web app identifier.')
        folder = self.apps/identifier
        if folder.is_symlink():
            raise ValueError('The web app directory is invalid.')
        return folder

    def read(self, identifier):
        path = self.folder(identifier)/'app.json'
        try:
            data = json.loads(path.read_text())
        except (OSError, ValueError) as error:
            raise ValueError('Could not read this web app. Refresh the list and try again.') from error
        if not isinstance(data, dict) or data.get('id') != identifier or data.get('schema') != 2:
            raise ValueError('Unsupported web app configuration.')
        try:
            data['url'] = normalize_url(data['url'])
            data['name'] = clean_name(data['name'])
            data['icon_file'] = data.get('icon_file', 'icon.png')
            if not re.fullmatch(r'icon(?:-[a-f0-9]{16})?\.png', data['icon_file']):
                raise ValueError('Invalid web app icon path.')
            if not isinstance(data['allowed_domains'], list) or len(data['allowed_domains']) > 51:
                raise ValueError('Invalid domain list.')
            data['domain'] = main_domain(data['url'])
            data['allowed_domains'] = sorted(set([data['domain']] + [host_name(d) for d in data['allowed_domains']]))
        except (KeyError, TypeError, AttributeError, UnicodeError) as error:
            raise ValueError('Invalid web app configuration.') from error
        data['browser'] = data.get('browser', 'auto')
        if data['browser'] not in ('auto', 'brave', 'chrome'):
            raise ValueError('Choose Automatic, Brave or Google Chrome.')
        return data

    def listing(self):
        apps, errors = [], []
        if self.apps.exists():
            for path in self.apps.iterdir():
                if not ID.fullmatch(path.name):
                    continue
                try:
                    data = self.read(path.name)
                    icon = path/data['icon_file']
                    apps.append(dict(data, icon=str(icon), icon_bounds=icon_bounds(icon)))
                except (ValueError, KeyError, TypeError):
                    errors.append('Could not read web app ' + path.name + '.')
        return {'apps': sorted(apps, key=lambda a: a['name'].casefold()), 'warnings': errors}

    def preview(self, value):
        url = normalize_url(value)
        domain = main_domain(url)
        name = domain.removeprefix('www.').split('.')[0].capitalize()
        icon, source, warning = None, 'generated', ''
        deadline = time.monotonic() + 22
        document = Document()
        base = url
        try:
            html, base = fetch(url, 2*1024*1024, deadline)
            document.feed(html.decode('utf-8', errors='replace'))
            name = document.name or document.title.strip() or name
        except Exception:
            warning = 'Could not inspect the website. You can still create the app with a generated icon.'
        candidates = []
        for manifest in document.manifests[:1]:
            try:
                raw, manifest_url = fetch(urljoin(base, manifest), 512*1024, deadline)
                data = json.loads(raw)
                name = next((v for v in [data.get('name'), data.get('short_name'), name] if isinstance(v, str) and v.strip()), name)
                icons = [i for i in data.get('icons', []) if isinstance(i, dict) and isinstance(i.get('src'), str)]
                candidates.extend((urljoin(manifest_url, i['src']), 'manifest') for i in reversed(icons[-4:]))
            except Exception:
                pass
        candidates.extend((urljoin(base, i), 'favicon') for i in document.icons[:3])
        candidates.extend((urljoin(base, i), 'apple-touch-icon') for i in document.apple[:2])
        candidates.append((urljoin(base, '/favicon.ico'), 'favicon'))
        for candidate, kind in candidates[:10]:
            try:
                raw, _ = fetch(candidate, MAX_IMAGE, deadline)
                icon, source = image_png(raw), kind
                break
            except Exception:
                continue
        if icon is None:
            icon = generated_icon(domain)
        token = uuid.uuid4().hex
        self.previews.mkdir(parents=True, exist_ok=True, mode=0o700)
        for path in self.previews.iterdir():
            if ID.fullmatch(path.name) and path.is_dir() and not path.is_symlink() and time.time()-path.stat().st_mtime > 3600:
                shutil.rmtree(path)
        folder = self.previews/token
        data = {'token': token, 'url': url, 'domain': domain, 'name': clean_name(name), 'icon_source': source,
                'icon': str(folder/'icon.png'), 'warning': warning}
        atomic(folder/'icon.png', icon)
        data['icon_bounds'] = icon_bounds(folder/'icon.png')
        atomic(folder/'preview.json', encoded(data))
        return data

    def desktop_path(self, identifier):
        self.folder(identifier)
        return self.desktops/('spectrum-webapp-' + identifier + '.desktop')

    def desktop(self, data):
        identifier = data['id']
        icon = self.folder(identifier)/data.get('icon_file', 'icon.png')
        escape = lambda s: str(s).replace('\\', '\\\\').replace('\n', '\\n').replace('\r', '\\r')
        return ('[Desktop Entry]\nType=Application\nVersion=1.0\nName=' + escape(data['name']) +
                '\nComment=' + escape(data['domain']) + '\nExec=/usr/lib/spectrumos/spectrum-webapp ' + identifier +
                '\nIcon=' + escape(icon) + '\nTerminal=false\nCategories=Network;\nStartupNotify=true\nStartupWMClass=spectrum-webapp-' +
                identifier + '\nX-SpectrumWebApp=' + identifier + '\n').encode()

    @contextlib.contextmanager
    def stopped(self, identifier):
        self.read(identifier)
        with (self.folder(identifier)/'running.lock').open('a') as stream:
            try:
                fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as error:
                raise ValueError('Close this web app before editing or removing it.') from error
            yield

    def save(self, request):
        if request.get('id'):
            with self.stopped(request['id']):
                return self._save(request)
        return self._save(request)

    def _save(self, request):
        identifier = request.get('id') or uuid.uuid4().hex
        folder = self.folder(identifier)
        old = self.read(identifier) if request.get('id') else None
        url = normalize_url(request.get('url', ''))
        domain = main_domain(url)
        domains = request.get('allowed_domains', [])
        if not isinstance(domains, list) or len(domains) > 50 or not all(isinstance(d, str) for d in domains):
            raise ValueError('Enter at most 50 allowed domains.')
        domains = sorted(set([domain] + [host_name(d) for d in domains if d.strip()]))
        data = {'schema': 2, 'id': identifier, 'name': clean_name(request.get('name', '')), 'url': url,
                'domain': domain, 'allowed_domains': domains}
        data['browser'] = request.get('browser', (old or {}).get('browser', 'auto'))
        if data['browser'] not in ('auto', 'brave', 'chrome'):
            raise ValueError('Choose Automatic, Brave or Google Chrome.')
        custom = request.get('icon_path', '')
        token = request.get('preview_token', '')
        if custom:
            path = Path(unquote(urlsplit(custom).path)) if custom.startswith('file://') else Path(custom).expanduser()
            if not path.is_file() or path.stat().st_size > MAX_IMAGE:
                raise ValueError('Choose a readable image smaller than 4 MiB.')
            try:
                icon = image_png(path.read_bytes())
            except Exception as error:
                raise ValueError('Could not read the icon. Choose a PNG, JPEG, WebP, ICO or SVG image.') from error
        elif token:
            if not ID.fullmatch(token):
                raise ValueError('Refresh the website preview before saving.')
            preview = self.previews/token
            info = json.loads((preview/'preview.json').read_text())
            if info['url'] != url:
                raise ValueError('The URL changed. Refresh the website preview before saving.')
            icon = (preview/'icon.png').read_bytes()
        elif old:
            icon = (folder/old.get('icon_file', 'icon.png')).read_bytes()
        else:
            raise ValueError('Preview the website before creating the app.')
        desktop = self.desktop_path(identifier)
        if desktop.exists() and ('X-SpectrumWebApp=' + identifier) not in desktop.read_text():
            raise ValueError('A different application owns this launcher entry.')
        data['icon_file'] = 'icon-' + hashlib.sha256(icon).hexdigest()[:16] + '.png'
        paths = [folder/data['icon_file'], folder/'app.json', desktop]
        previous = {p: p.read_bytes() if p.exists() else None for p in paths}
        try:
            atomic(paths[0], icon)
            atomic(paths[1], encoded(data))
            atomic(desktop, self.desktop(data), 0o644)
        except OSError:
            for path, content in previous.items():
                if content is None:
                    path.unlink(missing_ok=True)
                else:
                    atomic(path, content, 0o644 if path == desktop else 0o600)
            if not old and folder.exists():
                shutil.rmtree(folder)
            raise
        if token and ID.fullmatch(token):
            shutil.rmtree(self.previews/token, ignore_errors=True)
        for previous_icon in folder.glob('icon*.png'):
            if previous_icon.name != data['icon_file']:
                previous_icon.unlink(missing_ok=True)
        return dict(data, icon=str(folder/data['icon_file']))

    def remove(self, identifier):
        with self.stopped(identifier):
            folder = self.folder(identifier)
            desktop = self.desktop_path(identifier)
            if desktop.exists() and ('X-SpectrumWebApp=' + identifier) not in desktop.read_text():
                raise ValueError('A different application owns this launcher entry.')
            cache = self.cache/identifier
            if cache.is_symlink():
                cache.unlink()
            elif cache.exists():
                shutil.rmtree(cache)
            desktop.unlink(missing_ok=True)
            shutil.rmtree(folder)


def clean_name(value):
    if not isinstance(value, str):
        raise ValueError('Enter an app name.')
    value = ' '.join(value.split())[:120]
    if not value or any(ord(c) < 32 for c in value):
        raise ValueError('Enter an app name.')
    return value


def main():
    os.umask(0o077)
    try:
        action = sys.argv[1] if len(sys.argv) > 1 else 'list'
        request = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
        if not isinstance(request, dict):
            raise ValueError('Invalid web app request.')
        store = Store()
        if action == 'preview':
            signal.signal(signal.SIGALRM, lambda *_: (_ for _ in ()).throw(TimeoutError('Website inspection timed out.')))
            signal.alarm(30)
            try:
                result = {'preview': store.preview(request.get('url', ''))}
            finally:
                signal.alarm(0)
        else:
            with store.locked():
                if action == 'save':
                    store.save(request)
                elif action == 'remove':
                    store.remove(request.get('id'))
                elif action != 'list':
                    raise ValueError('Unknown web app action.')
                result = store.listing()
        print(json.dumps({'ok': True, **result}, ensure_ascii=False))
        return 0
    except Exception as error:
        print(json.dumps({'ok': False, 'error': str(error) if isinstance(error, ValueError) else 'Could not complete the web app operation. Check connectivity and storage permissions.'}))
        return 1
