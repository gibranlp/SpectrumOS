#!/usr/bin/env python3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
from spectrum_webapp_runtime import BrowserTabs, MAX_TABS, browser_command


class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        body = ('<title>Tabs fixture</title><a id="next" href="/next" '
                'style="display:block;width:200px;height:80px">Next page</a>').encode()
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def until(browser, predicate, timeout=10):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        browser.poll(.05)
        if predicate():
            return
    raise AssertionError('Timed out waiting for browser state.')


def attach(browser, target):
    return browser.call('Target.attachToTarget', {'targetId': target, 'flatten': True})['sessionId']


def evaluate(browser, session, expression):
    reply = browser.call('Runtime.evaluate', {
        'expression': expression, 'returnByValue': True, 'userGesture': True,
    }, session=session)
    assert 'exceptionDetails' not in reply, reply
    return reply['result'].get('value')


def main():
    server = ThreadingHTTPServer(('127.0.0.1', 0), Site)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = 'http://127.0.0.1:' + str(server.server_port) + '/'
    results = []
    try:
        for choice, executable in [('brave', 'brave'), ('chrome', 'google-chrome-stable')]:
            if not shutil.which(executable):
                continue
            with tempfile.TemporaryDirectory(prefix='spectrum-webapp-tabs-') as directory:
                folder = Path(directory)
                environment = {**os.environ, 'XDG_DATA_HOME': str(folder/'data'),
                               'XDG_CONFIG_HOME': str(folder/'config'), 'XDG_CACHE_HOME': str(folder/'cache')}
                config = {'id': 'a'*32, 'url': url, 'browser': choice}
                notices = []
                command = browser_command(config, folder, folder/'cache', tabs=True) + ['--headless=new']
                browser = BrowserTabs(command, environment, lambda: notices.append(True))
                try:
                    first = browser.start(url)
                    first_session = attach(browser, first)
                    until(browser, lambda: evaluate(browser, first_session, '!!document.getElementById("next")'))
                    evaluate(browser, first_session, 'document.cookie="account=personal; path=/; max-age=3600"')
                    browser.call('Input.dispatchMouseEvent', {'type': 'mousePressed', 'button': 'middle',
                                                             'buttons': 4, 'clickCount': 1, 'x': 30, 'y': 30}, session=first_session)
                    browser.call('Input.dispatchMouseEvent', {'type': 'mouseReleased', 'button': 'middle',
                                                             'buttons': 0, 'clickCount': 1, 'x': 30, 'y': 30}, session=first_session)
                    until(browser, lambda: len(browser.targets) == 2)
                    second = next(target for target in browser.targets if target != first)
                    second_session = attach(browser, second)
                    until(browser, lambda: evaluate(browser, second_session, 'document.readyState') == 'complete')
                    assert 'account=personal' in evaluate(browser, second_session, 'document.cookie')
                    assert evaluate(browser, first_session, 'document.hasFocus()'), 'Middle click must keep the original tab active.'

                    for index in range(MAX_TABS - 2):
                        browser.call('Target.createTarget', {'url': url + '?tab=' + str(index), 'background': True})
                    until(browser, lambda: len(browser.targets) == MAX_TABS)
                    retained = set(browser.targets)
                    for index in range(8):
                        browser.call('Target.createTarget', {'url': url + '?excess=' + str(index), 'newWindow': bool(index % 2)})
                    evaluate(browser, first_session, 'void window.open(' + json.dumps(url + '?popup=excess') + ')')
                    until(browser, lambda: not browser.rejected)
                    assert browser.targets == retained, 'Overflow must preserve the original tabs.'
                    assert notices, 'The tab limit must notify the user.'
                    pages = browser.call('Target.getTargets')['targetInfos']
                    assert sum(row['type'] == 'page' for row in pages) == MAX_TABS, pages

                    browser.call('Target.closeTarget', {'targetId': second})
                    until(browser, lambda: len(browser.targets) == MAX_TABS - 1)
                    evaluate(browser, first_session, 'void window.open(' + json.dumps(url + '?popup=allowed') + ')')
                    until(browser, lambda: len(browser.targets) == MAX_TABS)
                    popup = next(target for target in browser.targets if target not in retained)
                    popup_session = attach(browser, popup)
                    until(browser, lambda: evaluate(browser, popup_session, 'document.readyState') == 'complete')
                    assert evaluate(browser, popup_session, '!!window.opener'), 'Sign-in popups must retain their opener.'
                    assert 'account=personal' in evaluate(browser, popup_session, 'document.cookie')
                    evaluate(browser, popup_session, 'window.opener.location.href=' + json.dumps(url + '?login=complete'))
                    until(browser, lambda: '?login=complete' in evaluate(browser, first_session, 'location.href'))
                    evaluate(browser, popup_session, 'window.close()')
                    until(browser, lambda: len(browser.targets) == MAX_TABS - 1)

                    for target in list(browser.targets):
                        browser.call('Target.closeTarget', {'targetId': target})
                    until(browser, lambda: not browser.targets)
                finally:
                    browser.close()

                reopened = BrowserTabs(command, environment)
                try:
                    target = reopened.start(url)
                    session = attach(reopened, target)
                    until(reopened, lambda: evaluate(reopened, session, '!!document.getElementById("next")'))
                    assert 'account=personal' in evaluate(reopened, session, 'document.cookie'), 'Cookies must persist across launches.'
                finally:
                    reopened.close()
                results.append(choice)
        assert results, 'No supported browser installed.'
        print(json.dumps({'browsers': results, 'tab_limit': MAX_TABS, 'middle_click_background': True,
                          'overflow_preserves_tabs': True, 'new_windows_limited': True,
                          'slot_reused': True, 'popup_opener_preserved': True,
                          'shared_cookies': True, 'cookies_persist': True, 'last_tab_closes': True}))
    finally:
        server.shutdown()
        server.server_close()


if __name__ == '__main__':
    main()
