#!/usr/bin/env python3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import io
import wave
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
from spectrum_webapps import Store


audio_buffer = io.BytesIO()
with wave.open(audio_buffer, 'wb') as audio:
    audio.setnchannels(1)
    audio.setsampwidth(2)
    audio.setframerate(8000)
    audio.writeframes(b'\0\0' * 16000)


class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/media.wav'):
            self.send_response(200)
            self.send_header('Content-Type', 'audio/wav')
            self.end_headers()
            self.wfile.write(audio_buffer.getvalue())
            return
        title = 'First page' if self.path == '/' else 'Second page'
        body = ('<title>' + title + '</title><a id="next" href="/next" '
                'style="display:block;width:200px;height:80px">Open next page</a>'
                '<input id="entry" placeholder="Keyboard test">' +
                ('<audio id="media" src="/media.wav" autoplay loop muted></audio>' if self.path.startswith('/next') else '')).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


PROBE = r'''
import ctypes as C, ctypes.util, json, os, subprocess, sys, time
from pathlib import Path
from unittest.mock import patch
from PyQt6.QtCore import QEvent, QTimer, Qt
from PyQt6.QtGui import QHelpEvent
from PyQt6.QtWidgets import QApplication, QMainWindow, QTabWidget, QTabBar, QToolTip
from PyQt6.QtTest import QTest
import spectrum_webapp_tabs as host
from spectrum_webapp_runtime import BrowserTabs

captured = []
def capture(*args, **kwargs):
    browser = BrowserTabs([*args[0], '--autoplay-policy=no-user-gesture-required'], *args[1:], **kwargs)
    captured.append(browser)
    return browser

original = QApplication.exec
result = {}
failure = []
def execute(app):
    browser = captured[0]
    controller = browser.on_event.__self__
    window = next(w for w in app.topLevelWidgets() if isinstance(w, QMainWindow))
    tabs = window.findChild(QTabWidget)
    started = time.monotonic()
    phase = [0]
    first = [None]
    first_origin = [None]
    def evaluate(target, expression):
        reply = browser.call('Runtime.evaluate', {'expression': expression, 'returnByValue': True}, session=controller.sessions[target])
        assert 'exceptionDetails' not in reply, reply
        return reply['result'].get('value')
    def key(name, shift=False, control=True):
        active = json.loads(subprocess.check_output(['hyprctl','-j','activewindow']))
        assert active['class'] == app.applicationName(), 'Test window lost focus; refusing to send keys.'
        x = C.CDLL(ctypes.util.find_library('X11'))
        x.XOpenDisplay.argtypes=[C.c_char_p];x.XOpenDisplay.restype=C.c_void_p
        x.XStringToKeysym.argtypes=[C.c_char_p];x.XStringToKeysym.restype=C.c_ulong
        x.XKeysymToKeycode.argtypes=[C.c_void_p,C.c_ulong];x.XKeysymToKeycode.restype=C.c_uint
        x.XFlush.argtypes=[C.c_void_p];x.XCloseDisplay.argtypes=[C.c_void_p]
        display=x.XOpenDisplay(None)
        xtest=C.CDLL(ctypes.util.find_library('Xtst'))
        xtest.XTestFakeKeyEvent.argtypes=[C.c_void_p,C.c_uint,C.c_int,C.c_ulong]
        held=(['Control_L'] if control else [])+(['Shift_L'] if shift else [])
        codes=[x.XKeysymToKeycode(display,x.XStringToKeysym(value.encode())) for value in held+[name]]
        assert all(codes), codes
        for code in codes:xtest.XTestFakeKeyEvent(display,code,1,0)
        for code in reversed(codes):xtest.XTestFakeKeyEvent(display,code,0,0)
        x.XFlush(display)
        x.XCloseDisplay(display)
    def step():
        try:
            assert time.monotonic()-started < 20, ('Timed out', controller.native.errors, controller.native.keys,phase[0], tabs.count(), len(controller.pending), browser.errors,
                                                  browser.call('Target.getTargets'))
            if phase[0] == 0:
                if tabs.count()!=1 or controller.pending: return
                target = controller.current_target()
                if evaluate(target, 'document.title') != 'First page': return
                if evaluate(target,'document.readyState') != 'complete':return
                first[0] = target
                if not evaluate(target,'document.hasFocus()'):
                    controller.focus_current()
                    return
                assert tabs.tabBar().height() == 24, tabs.tabBar().height()
                assert tabs.currentWidget().geometry().y() <= 26, tabs.currentWidget().geometry().y()
                if time.monotonic()-started < 1:return
                first[0] = target
                first_origin[0] = evaluate(target, 'performance.timeOrigin')
                evaluate(target, 'window.qaDraft="unfinished";window.qaResizes=[];addEventListener("resize",()=>qaResizes.push([innerWidth,innerHeight]));document.getElementById("entry").value="draft"')
                browser.call('Input.dispatchMouseEvent', {'type':'mouseMoved','x':30,'y':30}, session=controller.sessions[target])
                browser.call('Input.dispatchMouseEvent', {'type':'mousePressed','button':'middle','buttons':4,'clickCount':1,'x':30,'y':30}, session=controller.sessions[target])
                browser.call('Input.dispatchMouseEvent', {'type':'mouseReleased','button':'middle','buttons':0,'clickCount':1,'x':30,'y':30}, session=controller.sessions[target])
                phase[0] = 1
            elif phase[0] == 1:
                if tabs.count()!=2 or controller.pending: return
                assert tabs.currentIndex()==0, 'Middle click must open a background tab.'
                assert evaluate(first[0], 'performance.timeOrigin') == first_origin[0], 'Opening a tab reloaded the original page.'
                assert evaluate(first[0], 'window.qaDraft') == 'unfinished', 'Opening a tab discarded page state.'
                assert evaluate(first[0], 'document.getElementById("entry").value') == 'draft', 'Opening a tab discarded the draft.'
                assert evaluate(first[0], 'window.qaResizes') == [], ('Opening a tab resized the original viewport', evaluate(first[0], 'window.qaResizes'))
                background=next(target for target in controller.records if target!=first[0])
                assert evaluate(background, 'location.protocol') == 'file:', 'Background tabs must wait for selection before loading or playing media.'
                result['no_existing_page_reload_or_resize']=True
                result['background_load_deferred']=True
                evaluate(first[0], 'document.getElementById("entry").value=""')
                evaluate(first[0], 'document.getElementById("entry").focus()')
                key('a', control=False)
                phase[0] = 13
            elif phase[0] == 13:
                if evaluate(first[0], 'document.getElementById("entry").value') != 'a':return
                result['regular_typing']=True
                key('Tab')
                phase[0] = 2
            elif phase[0] == 2:
                if tabs.currentIndex()!=1:return
                target = controller.current_target()
                if evaluate(target, 'document.title') != 'Second page': return
                if tabs.tabText(1)!='Second page':return
                if not evaluate(target,'!!document.getElementById("media") && !document.getElementById("media").paused'):return
                result['media_starts_only_after_selection']=True
                evaluate(target, 'document.title="Updated page title"')
                key('Tab',True)
                phase[0] = 3
            elif phase[0] == 3:
                if tabs.currentIndex()!=0:return
                if tabs.tabText(1)!='Updated page title':return
                bar = tabs.tabBar()
                for index in range(tabs.count()):
                    assert not tabs.tabToolTip(index), 'Tab titles must not create hover popups.'
                    point = bar.tabRect(index).center()
                    app.sendEvent(bar, QHelpEvent(QEvent.Type.ToolTip, point, bar.mapToGlobal(point)))
                    assert not QToolTip.isVisible(), 'Hovering a tab opened a tooltip window.'
                result['tab_hover_has_no_popup']=True
                key('w')
                phase[0] = 4
            elif phase[0] == 4:
                if tabs.count()!=1:return
                assert first[0] not in controller.records, 'Ctrl+W must close the selected tab.'
                key('t')
                phase[0] = 5
            elif phase[0] == 5:
                if tabs.count()!=2 or controller.pending:return
                key('t')
                phase[0] = 6
            elif phase[0] == 6:
                if tabs.count()!=3 or controller.pending:return
                key('t')
                phase[0] = 7
            elif phase[0] == 7:
                if tabs.count()!=4 or controller.pending:return
                key('t')
                phase[0] = 8
            elif phase[0] == 8:
                if tabs.count()!=5 or controller.pending:return
                key('t')
                phase[0] = 9
            elif phase[0] == 9:
                assert tabs.count()==5 and not controller.pending, 'A sixth tab must be refused.'
                assert window.statusBar().currentMessage(), 'The limit must show feedback.'
                bar = tabs.tabBar()
                close = bar.tabButton(tabs.currentIndex(), QTabBar.ButtonPosition.RightSide)
                if close is None: close=bar.tabButton(tabs.currentIndex(), QTabBar.ButtonPosition.LeftSide)
                assert close is not None, 'Each tab must have a close button.'
                QTest.mouseClick(close,Qt.MouseButton.LeftButton)
                phase[0] = 10
            elif phase[0] == 10:
                if tabs.count()!=4:return
                key('t')
                phase[0] = 11
            elif phase[0] == 11:
                if tabs.count()!=5 or controller.pending:return
                target=controller.current_target()
                if evaluate(target,'document.title')!='First page':return
                screenshot=os.environ.get('SPECTRUM_TABS_SCREENSHOT_DIR')
                if screenshot:
                    client=next(row for row in json.loads(subprocess.check_output(['hyprctl','-j','clients'])) if row['class']==app.applicationName())
                    x,y=client['at'];width,height=client['size']
                    name='brave' if any('/brave' in arg for arg in browser.process.args) else 'chrome'
                    subprocess.run(['grim','-g',f'{x},{y} {width}x{height}',str(Path(screenshot)/(name+'.png'))],check=True)
                result.update(slim_tab_bar=True, middle_click_background=True, ctrl_tab=True,
                              ctrl_shift_tab=True, ctrl_w=True, close_button=True,
                              five_tab_limit=True, freed_slot_reused=True)
                phase[0] = 12
                key('w')
            elif phase[0] == 12:
                if controller.pending:return
                if tabs.count():key('w')
                else:result['last_tab_exits']=True
        except BaseException as error:
            failure.append(repr(error))
            if first[0] in controller.sessions:
                try:
                    session=controller.sessions[first[0]]
                    frame=browser.call('Page.getFrameTree',session=session)['frameTree']['frame']['id']
                    world=browser.call('Page.createIsolatedWorld',{'frameId':frame,'worldName':'spectrum-webapp-tabs'},session=session)['executionContextId']
                    diagnostic=browser.call('Runtime.evaluate',{'expression':'({installed:globalThis.spectrumTabsInstalled,media:document.getElementById("media")?{paused:document.getElementById("media").paused,ready:document.getElementById("media").readyState,error:document.getElementById("media").error?.message}:null,binding:typeof spectrumOpenTab,focused:document.hasFocus(),visibility:document.visibilityState,element:document.elementFromPoint(30,30).outerHTML})','contextId':world,'returnByValue':True},session=session)
                    failure.append(repr(diagnostic))
                except Exception as diagnostic_error: failure.append(repr(diagnostic_error))
            timer.stop()
            app.quit()
    timer = QTimer()
    timer.timeout.connect(step)
    timer.start(150)
    code=original()
    timer.stop()
    if phase[0]==12 and not controller.records: result['last_tab_exits']=True
    print('SLIM_TABS_PROBE '+json.dumps({'results':result,'failures':failure,'phase':phase[0]}),flush=True)
    return 1 if failure else code
with patch.object(host,'BrowserTabs',capture),patch.object(QApplication,'exec',execute):
    raise SystemExit(host.run(sys.argv[1]))
'''


def main():
    server = ThreadingHTTPServer(('127.0.0.1', 0), Site)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    with tempfile.TemporaryDirectory(prefix='spectrum-slim-tabs-live-') as directory:
        folder = Path(directory)
        library = Path('/usr/lib/spectrumos') if '--installed' in sys.argv[1:] else ROOT/'scripts'
        environment = {**os.environ, 'PYTHONPATH': str(library),
                       'XDG_DATA_HOME': str(folder/'data'), 'XDG_CACHE_HOME': str(folder/'cache')}
        old = {key: os.environ.get(key) for key in ('XDG_DATA_HOME', 'XDG_CACHE_HOME')}
        try:
            for key in old:
                os.environ[key] = environment[key]
            from PIL import Image
            icon = folder/'icon.png'
            Image.new('RGB', (32, 32), 'blue').save(icon)
            store = Store()
            for choice in ('brave', 'chrome'):
                with store.locked():
                    config = store.save({'name': 'Spectrum slim tabs QA', 'url': 'http://127.0.0.1:' + str(server.server_port),
                                         'icon_path': str(icon), 'browser': choice})
                result = subprocess.run([sys.executable, '-c', PROBE, config['id']], env=environment,
                                        capture_output=True, text=True, timeout=65)
                assert result.returncode == 0, result.stdout + result.stderr
                line = next(line for line in result.stdout.splitlines() if line.startswith('SLIM_TABS_PROBE '))
                report = json.loads(line.removeprefix('SLIM_TABS_PROBE '))
                assert len(report['results']) == 14 and all(report['results'].values()), report
                with store.locked():
                    store.remove(config['id'])
                print(json.dumps({'browser': choice, **report}), flush=True)
        finally:
            for key, value in old.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value
            server.shutdown()
            server.server_close()


if __name__ == '__main__':
    main()
