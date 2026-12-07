import ctypes as C
import ctypes.util
import fcntl
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
from urllib.parse import urlsplit
import uuid

from spectrum_webapps import Store
from spectrum_webapp_runtime import BrowserTabs, MAX_TABS, browser_command


TAB_BAR_HEIGHT = 24


LINK_SCRIPT = r'''
(() => {
    if (globalThis.spectrumTabsInstalled) return;
    globalThis.spectrumTabsInstalled = true;
    const open = event => {
        if (!event.isTrusted) return;
        const middle = event.type === 'auxclick' && event.button === 1;
        if (!middle && !(event.type === 'click' && event.button === 0)) return;
        const link = event.composedPath().find(node => node instanceof HTMLAnchorElement);
        if (!link || link.hasAttribute('download')) return;
        if (!middle && !event.ctrlKey && link.target.toLowerCase() !== '_blank') return;
        if (!['http:', 'https:', 'blob:'].includes(link.protocol)) return;
        event.preventDefault();
        event.stopImmediatePropagation();
        spectrumOpenTab(JSON.stringify({url: link.href, background: (middle || event.ctrlKey) && !event.shiftKey,
                                       title: (link.title || link.getAttribute('aria-label') || link.textContent || '').trim().slice(0, 1024)}));
    };
    addEventListener('click', open, true);
    addEventListener('auxclick', open, true);
    if (window === top) {
        let previous = null;
        const report = () => {
            const title = document.title || location.hostname;
            if (title !== previous) {
                previous = title;
                spectrumTabTitle(title.slice(0, 1024));
            }
        };
        const observe = () => {
            if (!document.head) return false;
            new MutationObserver(report).observe(document.head, {subtree: true, childList: true, characterData: true});
            report();
            return true;
        };
        if (!observe()) {
            const waiting = new MutationObserver(() => {if (observe()) waiting.disconnect();});
            waiting.observe(document, {childList: true, subtree: true});
        }
    }
})();
'''


class ClassHint(C.Structure):
    _fields_ = [('name', C.c_void_p), ('class_name', C.c_void_p)]


class KeyEvent(C.Structure):
    _fields_ = [('type', C.c_int), ('serial', C.c_ulong), ('send_event', C.c_int),
                ('display', C.c_void_p), ('window', C.c_ulong), ('root', C.c_ulong),
                ('subwindow', C.c_ulong), ('time', C.c_ulong), ('x', C.c_int), ('y', C.c_int),
                ('x_root', C.c_int), ('y_root', C.c_int), ('state', C.c_uint),
                ('keycode', C.c_uint), ('same_screen', C.c_int)]


class XEvent(C.Union):
    _fields_ = [('type', C.c_int), ('key', KeyEvent), ('pad', C.c_long * 24)]


class XError(C.Structure):
    _fields_ = [('type', C.c_int), ('display', C.c_void_p), ('resource', C.c_ulong),
                ('serial', C.c_ulong), ('code', C.c_ubyte), ('request', C.c_ubyte), ('minor', C.c_ubyte)]


class NativeWindows:
    def __init__(self):
        self.x = C.CDLL(ctypes.util.find_library('X11'))
        definitions = {
            'XOpenDisplay': ([C.c_char_p], C.c_void_p),
            'XDefaultRootWindow': ([C.c_void_p], C.c_ulong),
            'XInternAtom': ([C.c_void_p, C.c_char_p, C.c_int], C.c_ulong),
            'XQueryTree': ([C.c_void_p, C.c_ulong, C.POINTER(C.c_ulong), C.POINTER(C.c_ulong),
                            C.POINTER(C.POINTER(C.c_ulong)), C.POINTER(C.c_uint)], C.c_int),
            'XGetClassHint': ([C.c_void_p, C.c_ulong, C.POINTER(ClassHint)], C.c_int),
            'XGetWindowProperty': ([C.c_void_p, C.c_ulong, C.c_ulong, C.c_long, C.c_long,
                                    C.c_int, C.c_ulong, C.POINTER(C.c_ulong), C.POINTER(C.c_int),
                                    C.POINTER(C.c_ulong), C.POINTER(C.c_ulong), C.POINTER(C.c_void_p)], C.c_int),
            'XFree': ([C.c_void_p], C.c_int),
            'XCloseDisplay': ([C.c_void_p], C.c_int),
            'XConnectionNumber': ([C.c_void_p], C.c_int),
            'XStringToKeysym': ([C.c_char_p], C.c_ulong),
            'XKeysymToKeycode': ([C.c_void_p, C.c_ulong], C.c_uint),
            'XGrabKey': ([C.c_void_p, C.c_int, C.c_uint, C.c_ulong, C.c_int, C.c_int, C.c_int], C.c_int),
            'XPending': ([C.c_void_p], C.c_int),
            'XNextEvent': ([C.c_void_p, C.POINTER(XEvent)], C.c_int),
            'XFlush': ([C.c_void_p], C.c_int),
            'XSetInputFocus': ([C.c_void_p, C.c_ulong, C.c_int, C.c_ulong], C.c_int),
        }
        for name, (arguments, result) in definitions.items():
            function = getattr(self.x, name)
            function.argtypes, function.restype = arguments, result
        self.display = self.x.XOpenDisplay(None)
        if not self.display:
            raise RuntimeError('Web app tabs require the SpectrumOS XWayland session.')
        self.title_atom = self.x.XInternAtom(self.display, b'_NET_WM_NAME', 0)
        self.errors = []
        # Una ventana puede desaparecer entre la consulta del árbol y la lectura de sus propiedades.
        def error_handler(display, error):
            value = C.cast(error, C.POINTER(XError)).contents
            self.errors.append((value.code, value.request))
            self.errors = self.errors[-20:]
            return 0
        self.error_handler = C.CFUNCTYPE(C.c_int, C.c_void_p, C.c_void_p)(error_handler)
        self.x.XSetErrorHandler.argtypes = [C.c_void_p]
        self.x.XSetErrorHandler.restype = C.c_void_p
        self.previous_handler = self.x.XSetErrorHandler(C.cast(self.error_handler, C.c_void_p))

    def windows(self, identity):
        root, parent, count = C.c_ulong(), C.c_ulong(), C.c_uint()
        children = C.POINTER(C.c_ulong)()
        result = {}
        if not self.x.XQueryTree(self.display, self.x.XDefaultRootWindow(self.display),
                                C.byref(root), C.byref(parent), C.byref(children), C.byref(count)):
            return result
        try:
            for index in range(count.value):
                window = children[index]
                hint = ClassHint()
                self.x.XGetClassHint(self.display, window, C.byref(hint))
                name = C.string_at(hint.class_name).decode(errors='replace') if hint.class_name else ''
                if hint.name:
                    self.x.XFree(hint.name)
                if hint.class_name:
                    self.x.XFree(hint.class_name)
                if name != identity:
                    continue
                actual, count_bytes, after = C.c_ulong(), C.c_ulong(), C.c_ulong()
                format_bits, data = C.c_int(), C.c_void_p()
                self.x.XGetWindowProperty(self.display, window, self.title_atom, 0, 1024, 0, 0,
                                         C.byref(actual), C.byref(format_bits), C.byref(count_bytes),
                                         C.byref(after), C.byref(data))
                if data:
                    title = C.string_at(data, count_bytes.value).decode(errors='replace')
                    self.x.XFree(data)
                    result[title] = window
        finally:
            if children:
                self.x.XFree(children)
        return result

    def grab_shortcuts(self, window):
        self.keys = {}
        for key in ('Tab', 'w', 't'):
            code = self.x.XKeysymToKeycode(self.display, self.x.XStringToKeysym(key.encode()))
            self.keys[code] = key
            for shift in ((0, 1) if key == 'Tab' else (0,)):
                for locks in (0, 2, 16, 18):
                    self.x.XGrabKey(self.display, code, 4 | shift | locks, window, 0, 1, 1)
        self.x.XFlush(self.display)

    def shortcuts(self):
        result = []
        while self.x.XPending(self.display):
            event = XEvent()
            self.x.XNextEvent(self.display, C.byref(event))
            if event.type == 2 and event.key.keycode in self.keys:
                result.append((self.keys[event.key.keycode], bool(event.key.state & 1)))
        return result

    def focus(self, window):
        self.x.XSetInputFocus(self.display, window, 2, 0)
        self.x.XFlush(self.display)

    def close(self):
        self.x.XCloseDisplay(self.display)
        self.x.XSetErrorHandler(self.previous_handler)


def run(identifier):
    from PyQt6.QtCore import QSocketNotifier, QTimer, Qt
    from PyQt6.QtGui import QIcon, QWindow
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtWidgets import QApplication, QMainWindow, QPushButton, QTabWidget, QWidget

    store = Store()
    with store.locked():
        config = store.read(identifier)
        folder = store.folder(identifier)
        command = browser_command(config, folder, store.cache/identifier, tabs=True)
        lock = (folder/'running.lock').open('a')
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            owner = True
        except BlockingIOError:
            owner = False
    identity = 'spectrum-webapp-' + identifier
    content_identity = 'spectrum-webapp-content-' + identifier
    app = QApplication([identity, '-name', identity, '-platform', 'xcb'])
    app.setApplicationName(identity)
    app.setApplicationDisplayName(config['name'])
    app.setDesktopFileName(identity)
    app.setWindowIcon(QIcon(str(folder/config.get('icon_file', 'icon.png'))))
    path = Path(os.environ.get('XDG_RUNTIME_DIR', '/tmp'))/('spectrum-webapp-' + str(os.getuid()) + '-' + identifier + '.sock')
    if not owner:
        client = QLocalSocket()
        client.connectToServer(str(path))
        if not client.waitForConnected(2000):
            raise ValueError('This web app is starting. Try opening it again in a moment.')
        client.write(b'activate')
        client.waitForBytesWritten(1000)
        client.disconnectFromServer()
        lock.close()
        return 0

    class Window(QMainWindow):
        def closeEvent(self, event):
            if controller.records:
                event.ignore()
                for target in list(controller.records):
                    controller.close_tab(target)
            else:
                event.accept()

    class Controller:
        def __init__(self):
            self.records = {}
            self.native = native
            self.pending = {}
            self.sessions = {}
            self.launchers = []
            self.started = False
            self.failure = None
            self.environment = {**os.environ, 'CHROME_DESKTOP': identity + '.desktop'}
            self.browser = BrowserTabs(command, self.environment, self.limit, self.event)

        def limit(self):
            window.statusBar().showMessage('Five-tab limit. Close a tab before opening another.', 3500)
            window.statusBar().show()
            QTimer.singleShot(3500, window.statusBar().hide)

        def open_tab(self, url, background=False, title=None):
            reservations = sum(row.get('target') is None for row in self.pending.values())
            if len(self.browser.targets) + reservations >= MAX_TABS:
                self.limit()
                return
            token = uuid.uuid4().hex
            self.pending[token] = {'url': url, 'background': background, 'title': title or config['name'],
                                   'deadline': time.monotonic() + 20, 'target': None}
            launch = [arg for arg in command if arg not in ('--no-startup-window', '--remote-debugging-pipe')]
            launch.append('--app=' + bootstrap.as_uri() + '#' + token)
            launch.append('--window-size=120,80')
            process = subprocess.Popen(launch, env=self.environment, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.launchers.append(process)

        def close_tab(self, target):
            session = self.sessions.get(target)
            if session:
                self.browser.send('Page.close', session=session)

        def current_target(self):
            current = tabs.currentWidget()
            return next((target for target, row in self.records.items() if row['widget'] == current), None)

        def select(self, index):
            if index >= 0:
                tabs.currentWidget().setFocus()
                QTimer.singleShot(0, self.focus_current)

        def focus_current(self):
            target = self.current_target()
            if target in self.records:
                row = self.records[target]
                deferred = row.pop('deferred_url', None)
                if deferred:
                    row['title'] = None
                    self.browser.send('Page.navigate', {'url': deferred}, session=self.sessions[target])
                native.focus(self.records[target]['xid'])
                self.browser.send('Page.bringToFront', session=self.sessions[target])

        def keys(self):
            for key, backwards in native.shortcuts():
                if key == 'Tab' and tabs.count():
                    tabs.setCurrentIndex((tabs.currentIndex() + (-1 if backwards else 1)) % tabs.count())
                elif key == 'w':
                    self.close_tab(self.current_target())
                elif key == 't':
                    self.open_tab(config['url'])

        def event(self, message):
            method, params = message.get('method'), message.get('params', {})
            if method == 'Target.attachedToTarget':
                info, session = params['targetInfo'], params['sessionId']
                if info['type'] == 'page' and info['targetId'] in self.browser.targets:
                    self.sessions[info['targetId']] = session
                    self.browser.send('Page.enable', session=session)
                    self.browser.send('Runtime.enable', session=session)
                    self.browser.send('Runtime.addBinding', {'name': 'spectrumOpenTab', 'executionContextName': 'spectrum-webapp-tabs'}, session=session)
                    self.browser.send('Runtime.addBinding', {'name': 'spectrumTabTitle', 'executionContextName': 'spectrum-webapp-tabs'}, session=session)
                    self.browser.send('Page.addScriptToEvaluateOnNewDocument', {
                        'source': LINK_SCRIPT, 'worldName': 'spectrum-webapp-tabs', 'runImmediately': True,
                    }, session=session)
            if method in ('Target.targetInfoChanged', 'Target.attachedToTarget', 'Target.targetCreated'):
                info = params['targetInfo']
                target, url = info['targetId'], info.get('url', '')
                if url.startswith(bootstrap.as_uri() + '#'):
                    token = urlsplit(url).fragment
                    if token in self.pending:
                        self.pending[token]['target'] = target
                if target in self.records:
                    title = self.records[target].get('title') or info.get('title') or config['name']
                    index = tabs.indexOf(self.records[target]['widget'])
                    if index >= 0:
                        tabs.setTabText(index, title.replace('&', '&&'))
            elif method == 'Page.frameNavigated' and not params.get('frame', {}).get('parentId'):
                for target, row in self.records.items():
                    if self.sessions.get(target) == message.get('sessionId'):
                        if not row.get('deferred_url'):
                            row['title'] = None
            elif method == 'Runtime.bindingCalled' and params.get('name') == 'spectrumTabTitle':
                title = params.get('payload', '')
                if not isinstance(title, str):
                    return
                for target, row in self.records.items():
                    if self.sessions.get(target) == message.get('sessionId'):
                        if row.get('deferred_url'):
                            continue
                        row['title'] = title[:1024] or config['name']
                        index = tabs.indexOf(row['widget'])
                        if index >= 0:
                            tabs.setTabText(index, row['title'].replace('&', '&&'))
            elif method == 'Target.targetDestroyed':
                target = params['targetId']
                self.sessions.pop(target, None)
                row = self.records.pop(target, None)
                if row:
                    index = tabs.indexOf(row['widget'])
                    tabs.removeTab(index)
                    row['widget'].deleteLater()
                for token, pending in list(self.pending.items()):
                    if pending['target'] == target:
                        self.pending.pop(token)
            elif method == 'Runtime.bindingCalled' and params.get('name') == 'spectrumOpenTab':
                if message.get('sessionId') not in self.sessions.values():
                    return
                try:
                    value = json.loads(params['payload'])
                    url = value['url']
                    if isinstance(url, str) and len(url) < 65536 and urlsplit(url).scheme in ('http', 'https', 'blob'):
                        title = value.get('title')
                        self.open_tab(url, bool(value.get('background')), title[:1024] if isinstance(title, str) else None)
                except (ValueError, KeyError, TypeError):
                    pass

        def tick(self):
            try:
                self.keys()
                self.browser.poll()
                self.launchers = [process for process in self.launchers if process.poll() is None]
                if self.pending:
                    windows = native.windows(content_identity)
                    for token, row in list(self.pending.items()):
                        if time.monotonic() > row['deadline']:
                            raise RuntimeError('Could not attach the web app tab to its window.')
                        target = row['target']
                        xid = windows.get('SpectrumWebApp:' + token)
                        if not xid or target not in self.sessions:
                            continue
                        foreign = QWindow.fromWinId(xid)
                        widget = QWidget.createWindowContainer(foreign)
                        native.grab_shortcuts(xid)
                        self.records[target] = {'widget': widget, 'foreign': foreign, 'xid': xid,
                                                'title': row['title'], 'deferred_url': row['url']}
                        index = tabs.addTab(widget, row['title'].replace('&', '&&'))
                        if not row['background'] or tabs.count() == 1:
                            tabs.setCurrentIndex(index)
                        self.pending.pop(token)
                        self.started = True
                        window.raise_()
                        window.activateWindow()
                        self.select(tabs.currentIndex())
                add.setEnabled(len(self.browser.targets) + len(self.pending) < MAX_TABS)
                timer.setInterval(30 if self.pending else 250)
                if self.browser.closed or self.browser.process.poll() is not None or (self.started and not self.records and not self.pending):
                    app.quit()
            except Exception as error:
                self.failure = error
                app.quit()

    server = QLocalServer()
    server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
    QLocalServer.removeServer(str(path))
    if not server.listen(str(path)):
        lock.close()
        raise ValueError('Could not start the web app activation service.')
    native = NativeWindows()
    window = Window()
    window.setWindowTitle(config['name'])
    window.resize(1100, 760)
    tabs = QTabWidget(window)
    tabs.setDocumentMode(True)
    tabs.setTabsClosable(True)
    tabs.setMovable(False)
    tabs.tabBar().setExpanding(False)
    tabs.tabBar().setFixedHeight(TAB_BAR_HEIGHT)
    tabs.tabBar().setElideMode(Qt.TextElideMode.ElideRight)
    tabs.setContentsMargins(0, 0, 0, 0)
    window.setCentralWidget(tabs)
    add = QPushButton('+', tabs)
    add.setToolTip('New tab · Ctrl+T · Five tabs maximum')
    add.setAccessibleName('New tab')
    add.setFixedSize(TAB_BAR_HEIGHT, TAB_BAR_HEIGHT)
    tabs.setCornerWidget(add, Qt.Corner.TopRightCorner)
    window.statusBar().hide()
    roles = {'background': '#111722', 'surface': '#1d222b', 'foreground': '#dcdbc2', 'accent': '#de7270'}
    try:
        palette = Path(os.environ.get('XDG_CACHE_HOME', str(Path.home()/'.cache')))/'spectrumos/theme/current/palette.json'
        values = json.loads(palette.read_text())['roles']
        from PyQt6.QtGui import QColor
        roles.update({key: value for key, value in values.items() if key in roles and QColor(value).isValid()})
    except (OSError, ValueError, KeyError, TypeError):
        pass
    tabs.setStyleSheet('QTabWidget::pane {border:0;} QTabWidget::tab-bar {alignment:left;}'
                       'QTabBar {background:%(background)s;color:%(foreground)s;font-size:12px;}'
                       'QTabBar::tab {background:%(background)s;color:%(foreground)s;min-width:100px;max-width:220px;'
                       'height:18px;padding:1px 6px;border:0;border-bottom:2px solid transparent;}'
                       'QTabBar::tab:selected {background:%(surface)s;border-bottom-color:%(accent)s;}' % roles)
    previous = {}
    controller = None
    with tempfile.TemporaryDirectory(prefix='tabs-', dir=folder) as temporary:
        bootstrap = Path(temporary)/'tab.html'
        bootstrap.write_text('<!doctype html><meta charset="utf-8"><title>Loading</title>'
                             '<script>document.title="SpectrumWebApp:"+location.hash.slice(1)</script>')
        try:
            controller = Controller()
            controller.browser.call('Target.setDiscoverTargets', {'discover': True})
            controller.browser.call('Target.setAutoAttach', {
                'autoAttach': True, 'waitForDebuggerOnStart': False, 'flatten': True,
                'filter': [{'type': 'page'}, {'exclude': True}],
            })
            tabs.currentChanged.connect(controller.select)
            tabs.tabCloseRequested.connect(lambda index: controller.close_tab(next(target for target, row in controller.records.items() if row['widget'] == tabs.widget(index))))
            add.clicked.connect(lambda: controller.open_tab(config['url']))

            def activate():
                while server.hasPendingConnections():
                    client = server.nextPendingConnection()
                    client.close()
                    client.deleteLater()
                window.showNormal()
                window.raise_()
                window.activateWindow()
                controller.select(tabs.currentIndex())
            server.newConnection.connect(activate)
            window.show()
            native.grab_shortcuts(int(window.winId()))
            keys = QSocketNotifier(native.x.XConnectionNumber(native.display), QSocketNotifier.Type.Read)
            keys.activated.connect(controller.keys)
            timer = QTimer()
            timer.timeout.connect(controller.tick)
            timer.start(30)
            reader = QSocketNotifier(controller.browser.read_browser, QSocketNotifier.Type.Read)
            reader.activated.connect(controller.tick)
            for signum in (signal.SIGTERM, signal.SIGINT):
                previous[signum] = signal.signal(signum, lambda *_: app.quit())
            controller.open_tab(config['url'])
            result = app.exec()
            if controller.failure:
                raise controller.failure
            return result
        finally:
            if controller:
                controller.browser.close()
                for process in controller.launchers:
                    try:
                        process.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        process.terminate()
                        process.wait(timeout=3)
            for signum, handler in previous.items():
                signal.signal(signum, handler)
            native.close()
            server.close()
            QLocalServer.removeServer(str(path))
            lock.close()
