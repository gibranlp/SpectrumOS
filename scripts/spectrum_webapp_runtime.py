#!/usr/bin/env python3
import fcntl
import json
import os
from pathlib import Path
import select
import signal
import shutil
import subprocess
import sys
import time

from spectrum_webapps import Store, domain_allowed


MAX_TABS = 5


class BrowserTabs:
    def __init__(self, command, environment, on_limit=None, on_event=None):
        self.targets = set()
        self.rejected = set()
        self.close_after = {}
        self.on_limit = on_limit or (lambda: None)
        self.on_event = on_event or (lambda message: None)
        self.last_notice = -float('inf')
        self.sequence = 0
        self.pending = set()
        self.replies = {}
        self.errors = []
        self.buffer = bytearray()
        self.closed = False
        read_browser, self.write_browser = os.pipe()
        self.read_browser, write_browser = os.pipe()
        # Chromium exige los descriptores 3 y 4; el proceso auxiliar evita alterar los del lanzador.
        bridge = ('import os,sys,fcntl; '
                  'r=fcntl.fcntl(int(sys.argv[1]),fcntl.F_DUPFD,10); '
                  'w=fcntl.fcntl(int(sys.argv[2]),fcntl.F_DUPFD,10); '
                  'os.dup2(r,3); os.dup2(w,4); '
                  'os.closerange(5,max(r,w,int(sys.argv[1]),int(sys.argv[2]))+1); '
                  'os.execvpe(sys.argv[3],sys.argv[3:],os.environ)')
        try:
            self.process = subprocess.Popen(
                [sys.executable, '-c', bridge, str(read_browser), str(write_browser), *command],
                pass_fds=(read_browser, write_browser), env=environment)
        except BaseException:
            os.close(self.read_browser)
            os.close(self.write_browser)
            raise
        finally:
            os.close(read_browser)
            os.close(write_browser)

    def send(self, method, params=None, session=None, wait=False):
        self.sequence += 1
        identifier = self.sequence
        message = {'id': identifier, 'method': method, 'params': params or {}}
        if session:
            message['sessionId'] = session
        if wait:
            self.pending.add(identifier)
        payload = memoryview(json.dumps(message).encode() + b'\0')
        while payload:
            payload = payload[os.write(self.write_browser, payload):]
        return identifier

    def call(self, method, params=None, timeout=20, session=None):
        identifier = self.send(method, params, session, wait=True)
        deadline = time.monotonic() + timeout
        try:
            while identifier not in self.replies:
                remaining = deadline - time.monotonic()
                if remaining <= 0 or self.closed:
                    raise RuntimeError('The web app browser did not respond to ' + method + '.')
                self.poll(min(remaining, .25))
            reply = self.replies.pop(identifier)
            if 'error' in reply:
                raise RuntimeError(reply['error'].get('message', 'Browser command failed.'))
            return reply.get('result', {})
        finally:
            self.pending.discard(identifier)

    def event(self, message):
        if 'id' in message:
            if message['id'] in self.pending:
                self.replies[message['id']] = message
            elif 'error' in message:
                self.errors.append(message['error'])
                self.errors = self.errors[-20:]
            return
        method = message.get('method')
        params = message.get('params', {})
        if method in ('Target.targetCreated', 'Target.attachedToTarget'):
            info = params['targetInfo']
            if info['type'] != 'page':
                return
            target = info['targetId']
            if target not in self.targets and target not in self.rejected:
                if len(self.targets) < MAX_TABS:
                    self.targets.add(target)
                else:
                    self.rejected.add(target)
                    # El cierre inmediato durante window.open puede detener al proceso que abrió el popup.
                    self.close_after[target] = time.monotonic() + .15
                    now = time.monotonic()
                    if now - self.last_notice >= 2:
                        self.last_notice = now
                        self.on_limit()
            if method == 'Target.attachedToTarget':
                self.send('Runtime.runIfWaitingForDebugger', session=params['sessionId'])
        elif method == 'Target.targetDestroyed':
            self.targets.discard(params['targetId'])
            self.rejected.discard(params['targetId'])
            self.close_after.pop(params['targetId'], None)
        self.on_event(message)

    def poll(self, timeout=0):
        for target, deadline in list(self.close_after.items()):
            if time.monotonic() >= deadline:
                self.close_after.pop(target)
                self.send('Target.closeTarget', {'targetId': target})
        if self.closed or not select.select([self.read_browser], [], [], timeout)[0]:
            return
        chunk = os.read(self.read_browser, 65536)
        if not chunk:
            self.closed = True
            return
        self.buffer.extend(chunk)
        while b'\0' in self.buffer:
            message, _, remainder = self.buffer.partition(b'\0')
            self.buffer = bytearray(remainder)
            if message:
                self.event(json.loads(message))
        if len(self.buffer) > 16 * 1024 * 1024:
            raise RuntimeError('The web app browser sent an oversized control message.')

    def start(self, url):
        self.call('Target.setDiscoverTargets', {'discover': True})
        self.call('Target.setAutoAttach', {
            'autoAttach': True, 'waitForDebuggerOnStart': False, 'flatten': True,
            'filter': [{'type': 'page'}, {'exclude': True}],
        })
        return self.call('Target.createTarget', {'url': url, 'newWindow': True})['targetId']

    def close(self):
        try:
            if self.process.poll() is None:
                try:
                    self.send('Browser.close')
                    self.process.wait(timeout=10)
                except (BrokenPipeError, OSError, subprocess.TimeoutExpired):
                    self.process.terminate()
                    try:
                        self.process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        self.process.kill()
                        self.process.wait()
        finally:
            os.close(self.read_browser)
            os.close(self.write_browser)


def main():
    os.umask(0o077)
    try:
        return run(sys.argv[1] if len(sys.argv) == 2 else '')
    except Exception as error:
        print('Spectrum Web App: ' + str(error), file=sys.stderr)
        try:
            import subprocess
            subprocess.run(['notify-send', '--app-name=SpectrumOS', 'Could not open web app', str(error)], check=False, timeout=3)
        except Exception:
            pass
        return 1


def browser_command(config, folder, cache, *, tabs=False):
    choice = config.get('browser', 'auto')
    candidates = {
        'auto': ('brave', 'brave-browser', 'google-chrome-stable', 'google-chrome', 'chromium'),
        'brave': ('brave', 'brave-browser'),
        'chrome': ('google-chrome-stable', 'google-chrome'),
    }
    if choice not in candidates:
        raise ValueError('Choose Automatic, Brave or Google Chrome.')
    for name in candidates[choice]:
        browser = shutil.which(name)
        if browser:
            identity = ('spectrum-webapp-content-' if tabs else 'spectrum-webapp-') + config['id']
            profile_name = 'browser-profile-brave' if name.startswith('brave') else 'browser-profile'
            cache_name = 'browser-brave' if name.startswith('brave') else 'browser'
            launch = ['--no-startup-window', '--remote-debugging-pipe'] if tabs else ['--app=' + config['url']]
            return [browser, *launch,
                    '--user-data-dir=' + str(folder/profile_name),
                    '--disk-cache-dir=' + str(cache/cache_name), '--class=' + identity,
                    '--no-first-run', '--no-default-browser-check', '--disable-background-mode',
                    '--ozone-platform=x11']
    if choice != 'auto':
        label = 'Brave' if choice == 'brave' else 'Google Chrome'
        raise ValueError('Install ' + label + ' or choose another browser in Web Apps.')
    raise ValueError('Install Chromium, Google Chrome, or Brave to open web apps.')


def run_browser(identifier):
    store = Store()
    with store.locked():
        config = store.read(identifier)
        folder = store.folder(identifier)
        lock = (folder/'running.lock').open('a')
    identity = 'spectrum-webapp-' + config['id']
    with lock:
        deadline = time.monotonic() + 5
        while True:
            try:
                with store.locked():
                    config = store.read(identifier)
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if focus_browser(identity):
                    return 0
                if time.monotonic() >= deadline:
                    raise ValueError('This web app is already running. Try opening it again in a moment.')
                time.sleep(.1)

        command = browser_command(config, folder, store.cache/identifier)
        environment = {**os.environ, 'CHROME_DESKTOP': identity + '.desktop'}
        process = subprocess.Popen(command, env=environment)
        previous = {}
        try:
            for signum in (signal.SIGTERM, signal.SIGINT):
                previous[signum] = signal.signal(signum, lambda number, _: process.send_signal(number))
            return process.wait()
        finally:
            for signum, handler in previous.items():
                signal.signal(signum, handler)


def focus_browser(identity):
    if not os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'):
        return False
    try:
        clients = subprocess.run(['hyprctl', '-j', 'clients'], capture_output=True, text=True, check=True, timeout=1)
        for window in json.loads(clients.stdout):
            if window['class'] == identity and window['mapped'] and not window['hidden']:
                selector = json.dumps('address:' + window['address'])
                result = subprocess.run(
                    ['hyprctl', 'eval', 'hl.dispatch(hl.dsp.focus({ window = ' + selector + ' }))'],
                    capture_output=True, text=True, check=True, timeout=1)
                return result.stdout.strip() == 'ok'
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return False


def run(identifier):
    engine = os.environ.get('SPECTRUM_WEBAPP_ENGINE')
    if engine == 'qt':
        return run_embedded(identifier)
    if engine == 'tabs':
        from spectrum_webapp_tabs import run as run_tabs
        return run_tabs(identifier)
    return run_browser(identifier)


def run_embedded(identifier):
    from PyQt6 import sip
    from PyQt6.QtCore import QCoreApplication, QEvent, QSocketNotifier, QUrl, Qt
    from PyQt6.QtGui import QAction, QDesktopServices, QIcon, QKeySequence
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtWidgets import QApplication, QFileDialog, QMainWindow, QMessageBox, QPushButton, QVBoxLayout, QWidget, QLabel
    from PyQt6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineSettings
    from PyQt6.QtWebEngineWidgets import QWebEngineView

    store = Store()
    with store.locked():
        config = store.read(identifier)
        folder = store.folder(identifier)
        lock = (folder/'running.lock').open('a')
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            owner = True
        except BlockingIOError:
            owner = False
    app_id = 'spectrum-webapp-' + identifier
    app = QApplication([app_id, '-name', app_id])
    app.setApplicationName(app_id)
    app.setApplicationDisplayName(config['name'])
    app.setDesktopFileName(app_id)
    app.setWindowIcon(QIcon(str(folder/config.get('icon_file', 'icon.png'))))
    socket_path = Path(os.environ.get('XDG_RUNTIME_DIR', '/tmp'))/('spectrum-webapp-' + str(os.getuid()) + '-' + identifier + '.sock')
    if not owner:
        client = QLocalSocket()
        client.connectToServer(str(socket_path))
        if not client.waitForConnected(2000):
            raise ValueError('This web app is starting. Try opening it again in a moment.')
        client.write(b'activate')
        client.waitForBytesWritten(1000)
        client.disconnectFromServer()
        return 0
    server = QLocalServer()
    server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
    QLocalServer.removeServer(str(socket_path))
    if not server.listen(str(socket_path)):
        raise ValueError('Could not start the web app activation service.')
    window = QMainWindow()
    window.setWindowTitle(config['name'])
    window.resize(1100, 760)
    profile = QWebEngineProfile(app_id, app)
    profile.setPersistentStoragePath(str(folder/'profile'))
    profile.setCachePath(str(store.cache/identifier))
    profile.setHttpCacheMaximumSize(128*1024*1024)
    profile.setPersistentCookiesPolicy(QWebEngineProfile.PersistentCookiesPolicy.ForcePersistentCookies)
    profile.setPersistentPermissionsPolicy(QWebEngineProfile.PersistentPermissionsPolicy.AskEveryTime)
    container = QWidget(window)
    layout = QVBoxLayout(container)
    layout.setContentsMargins(0, 0, 0, 0)
    layout.setSpacing(0)
    notice = QWidget(container)
    notice_layout = QVBoxLayout(notice)
    label = QLabel('Could not load this website. Check your connection and try again.', notice)
    label.setWordWrap(True)
    retry = QPushButton('Try again', notice)
    notice_layout.addWidget(label)
    notice_layout.addWidget(retry)
    notice.hide()
    layout.addWidget(notice)
    view = QWebEngineView(container)
    layout.addWidget(view)
    window.setCentralWidget(container)

    def external(url):
        if url.scheme() in ('http', 'https', 'mailto', 'tel'):
            QDesktopServices.openUrl(url)

    class Page(QWebEnginePage):
        blocked_navigation = False

        def acceptNavigationRequest(self, url, navigation_type, main_frame):
            if not main_frame:
                return url.scheme() in ('https', 'http', 'about', 'blob', 'data')
            if domain_allowed(url.toString(), config['allowed_domains']):
                self.blocked_navigation = False
                return True
            self.blocked_navigation = True
            if navigation_type != QWebEnginePage.NavigationType.NavigationTypeOther or url.scheme() in ('http', 'https'):
                external(url)
            return False

    page = Page(profile, view)
    view.setPage(page)
    settings = page.settings()
    settings.setAttribute(QWebEngineSettings.WebAttribute.JavascriptCanOpenWindows, True)
    settings.setAttribute(QWebEngineSettings.WebAttribute.LocalContentCanAccessFileUrls, False)
    settings.setAttribute(QWebEngineSettings.WebAttribute.LocalContentCanAccessRemoteUrls, False)
    settings.setAttribute(QWebEngineSettings.WebAttribute.FullScreenSupportEnabled, True)
    view.setContextMenuPolicy(Qt.ContextMenuPolicy.NoContextMenu)

    def new_window(request):
        url = request.requestedUrl()
        if domain_allowed(url.toString(), config['allowed_domains']):
            page.setUrl(url)
        else:
            external(url)
    page.newWindowRequested.connect(new_window)

    def permission(request):
        origin = request.origin().toString()
        if not domain_allowed(origin, config['allowed_domains']):
            request.deny()
            return
        result = QMessageBox.question(window, 'Website permission', origin + '\n\nAllow ' + request.permissionType().name + '?',
                                      QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.No, QMessageBox.StandardButton.No)
        request.grant() if result == QMessageBox.StandardButton.Yes else request.deny()
    page.permissionRequested.connect(permission)
    page.certificateError.connect(lambda error: error.rejectCertificate())
    page.fullScreenRequested.connect(lambda request: (request.accept(), window.showFullScreen() if request.toggleOn() else window.showNormal()))

    def download(request):
        destination, _ = QFileDialog.getSaveFileName(window, 'Save download', str(Path.home()/'Downloads'/Path(request.suggestedFileName()).name))
        if destination:
            request.setDownloadDirectory(str(Path(destination).parent))
            request.setDownloadFileName(Path(destination).name)
            request.accept()
        else:
            request.cancel()
    profile.downloadRequested.connect(download)

    def finished(ok):
        if page.blocked_navigation:
            page.blocked_navigation = False
            return
        if ok:
            notice.hide()
        elif not page.isLoading():
            # El bloqueo de enlaces externos también emite loadFinished(false).
            current = page.url().toString()
            if not current or domain_allowed(current, config['allowed_domains']):
                notice.show()
    page.loadStarted.connect(notice.hide)
    page.loadFinished.connect(finished)
    page.renderProcessTerminated.connect(lambda status, code: notice.show())
    retry.clicked.connect(lambda: page.setUrl(QUrl(config['url'])))
    for key, action in [('Ctrl+R', QWebEnginePage.WebAction.Reload), ('F5', QWebEnginePage.WebAction.Reload),
                        ('Alt+Left', QWebEnginePage.WebAction.Back), ('Alt+Right', QWebEnginePage.WebAction.Forward)]:
        shortcut = QAction(window)
        shortcut.setShortcut(QKeySequence(key))
        shortcut.triggered.connect(lambda checked=False, action=action: page.triggerAction(action))
        window.addAction(shortcut)
    escape = QAction(window)
    escape.setShortcut(QKeySequence('Escape'))
    escape.triggered.connect(lambda: window.showNormal() if window.isFullScreen() else None)
    window.addAction(escape)

    def activate():
        while server.hasPendingConnections():
            client = server.nextPendingConnection()
            client.close()
            client.deleteLater()
        window.showNormal()
        window.raise_()
        window.activateWindow()
    server.newConnection.connect(activate)
    signal_read, signal_write = os.pipe2(os.O_NONBLOCK | os.O_CLOEXEC)
    previous_wakeup = signal.set_wakeup_fd(signal_write)
    notifier = QSocketNotifier(signal_read, QSocketNotifier.Type.Read)
    def interrupted(*_):
        os.read(signal_read, 4096)
        app.quit()
    notifier.activated.connect(interrupted)
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, lambda *_: None)
    page.setUrl(QUrl(config['url']))
    window.show()
    try:
        return app.exec()
    finally:
        server.close()
        QLocalServer.removeServer(str(socket_path))
        window.hide()
        sip.delete(page)
        sip.delete(window)
        sip.delete(profile)
        QCoreApplication.sendPostedEvents(None, QEvent.Type.DeferredDelete)
        notifier.setEnabled(False)
        signal.set_wakeup_fd(previous_wakeup)
        os.close(signal_read)
        os.close(signal_write)
        lock.close()
