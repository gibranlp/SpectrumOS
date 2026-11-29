#!/usr/bin/env python3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from urllib.parse import parse_qs, urlsplit

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root/'scripts'))
from spectrum_webapps import Store

reports = {}
finished = threading.Event()

class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        parsed = urlsplit(self.path)
        query = parse_qs(parsed.query)
        case = query.get('case', [''])[0]
        port = self.server.server_port
        if parsed.path == '/report':
            reports.setdefault(case, {}).update({k:v[0] for k,v in query.items() if k != 'case'})
            if query.get('done') == ['1']:
                finished.set()
            body = 'ok'
        elif parsed.path == '/start':
            body = '<script>location.href=' + json.dumps(f'http://127.0.0.1:{port}/login?'+parsed.query) + '</script>'
        elif parsed.path == '/login':
            body = '''<script>
(async()=>{
 await fetch('/report?case=' + CASE + '&before=' + encodeURIComponent(document.cookie || 'empty'));
 if (WRITE) document.cookie='account=personal; path=/; max-age=3600';
 window.open('/popup?case=' + CASE, 'signin');
})()</script>'''.replace('CASE', json.dumps(case)).replace('WRITE', 'true' if query.get('write') == ['1'] else 'false')
        elif parsed.path == '/popup':
            body = '''<script>
(async()=>{
 await fetch('/report?case=' + CASE + '&popup=' + encodeURIComponent(document.cookie || 'empty'));
 opener.location.href=RETURN;
 window.close();
})()</script>'''.replace('CASE', json.dumps(case)).replace('RETURN', json.dumps(f'http://localhost:{port}/finish?case={case}'))
        elif parsed.path == '/finish':
            body = '<script>fetch("/report?case="+'+json.dumps(case)+'+"&done=1")</script>'
        else:
            body = '<title>Standalone sign-in fixture</title>'
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.end_headers()
        self.wfile.write(body.encode())
    def log_message(self, *_):
        pass


def main():
    server = ThreadingHTTPServer(('127.0.0.1', 0), Site)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    probe = '''import sys
import spectrum_webapp_runtime as runtime
original = runtime.browser_command
runtime.browser_command = lambda *a: original(*a) + ['--disable-popup-blocking']
raise SystemExit(runtime.run_browser(sys.argv[1]))
'''
    with tempfile.TemporaryDirectory(prefix='spectrum-browser-auth-') as directory:
        folder = Path(directory)
        env = {**os.environ, 'XDG_DATA_HOME':str(folder/'data'), 'XDG_CACHE_HOME':str(folder/'cache'), 'PYTHONPATH':str(root/'scripts')}
        old = {k:os.environ.get(k) for k in ('XDG_DATA_HOME','XDG_CACHE_HOME')}
        try:
            for key in old: os.environ[key] = env[key]
            store = Store()
            icon = folder/'icon.png'
            from PIL import Image
            Image.new('RGB', (32,32), 'blue').save(icon)
            apps = {}
            for case, account, write in [('first','personal',True),('again','personal',False),('separate','work',False)]:
                url = f'http://localhost:{server.server_port}/start?case={case}&write={int(write)}'
                with store.locked():
                    app = store.save({'id':apps.get(account,{}).get('id'), 'name':'Auth fixture', 'url':url, 'icon_path':str(icon)})
                apps[account] = app
                finished.clear()
                with (folder/(case+'.log')).open('w') as log:
                    process = subprocess.Popen([sys.executable, '-c', probe, app['id']], env=env, stdout=log, stderr=log)
                    try:
                        assert finished.wait(30), (folder/(case+'.log')).read_text()[-2000:]
                    finally:
                        process.terminate()
                        process.wait(timeout=15)
            assert reports['first']['before'] == 'empty', reports
            assert 'account=personal' in reports['first']['popup'], reports
            assert 'account=personal' in reports['again']['before'], reports
            assert reports['separate']['before'] == reports['separate']['popup'] == 'empty', reports
            print(json.dumps({'native_browser_auth':'passed','cross_domain_redirect':True,'popup_same_profile':True,'cookies_persist':True,'accounts_isolated':True,'launches':3}))
        finally:
            for key,value in old.items():
                if value is None: os.environ.pop(key,None)
                else: os.environ[key] = value
            server.shutdown()
            server.server_close()

if __name__ == '__main__':
    main()
