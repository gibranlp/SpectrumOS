#!/usr/bin/env python3
import contextlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'scripts'))
from spectrum_webapps import Store


class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path=='/manifest.json':
            body=b'{"name":"Runtime Fixture","icons":[{"src":"/icon.svg"}]}'
            content='application/json'
        elif self.path=='/icon.svg':
            body=b'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="blue"/></svg>'
            content='image/svg+xml'
        else:
            body=b'<html><head><title>Fixture</title><link rel="manifest" href="/manifest.json"></head><body><p id="ready">ready</p></body></html>'
            content='text/html'
        self.send_response(200)
        self.send_header('Content-Type',content)
        self.end_headers()
        self.wfile.write(body)

    def log_message(self,*_):
        pass


PROBE='''
import json,sys
from pathlib import Path
from unittest.mock import patch
from PyQt6.QtCore import QTimer,QUrl
from PyQt6.QtGui import QDesktopServices
from PyQt6.QtWidgets import QApplication,QMainWindow
from PyQt6.QtWebEngineWidgets import QWebEngineView
from spectrum_webapp_runtime import run
mode=sys.argv[2]
external=[]
result={}
original=QApplication.exec

def execute(app):
 def start():
  window=next(w for w in app.topLevelWidgets() if isinstance(w,QMainWindow))
  view=window.findChild(QWebEngineView)
  page=view.page()
  def loaded(value):
   if value is None:
    QTimer.singleShot(100,check)
    return
   result['before']=value
   result['desktop_file']=app.desktopFileName()
   result['profile']=page.profile().persistentStoragePath()
   result['off_the_record']=page.profile().isOffTheRecord()
   if mode=='write':
    page.runJavaScript("localStorage.setItem('account','personal');document.cookie='session=personal; path=/; max-age=3600'",lambda _:QTimer.singleShot(700,navigate))
   else:
    QTimer.singleShot(100,navigate)
  def check():
   page.runJavaScript("document.getElementById('ready') ? {storage:localStorage.getItem('account'),cookie:document.cookie} : null",loaded)
  def navigate():
   page.setUrl(QUrl('http://127.0.0.1:9/external'))
   QTimer.singleShot(200,popup)
  def popup():
   page.runJavaScript("window.open('http://127.0.0.1:9/popup','_blank')")
   QTimer.singleShot(300,finish)
  def finish():
   result['external']=external
   result['url']=page.url().toString()
   result['web_views']=len(window.findChildren(QWebEngineView))
   print('WEBAPP_PROBE '+json.dumps(result),flush=True)
   app.quit()
  check()
 QTimer.singleShot(300,start)
 QTimer.singleShot(12000,lambda:app.exit(9))
 return original()
with patch.object(QApplication,'exec',execute),patch.object(QDesktopServices,'openUrl',side_effect=lambda u:external.append(u.toString()) or True):
 raise SystemExit(run(sys.argv[1]))
'''


def main():
    with tempfile.TemporaryDirectory(prefix='spectrum-webapp-runtime-') as directory:
        folder=Path(directory)
        runtime=folder/'runtime'
        runtime.mkdir(mode=0o700)
        env={**os.environ,'PYTHONPATH':str(root/'scripts'),'XDG_DATA_HOME':str(folder/'data'),'XDG_CACHE_HOME':str(folder/'cache'),
             'XDG_RUNTIME_DIR':str(runtime),'QT_QPA_PLATFORM':'offscreen','QTWEBENGINE_CHROMIUM_FLAGS':'--disable-gpu','SPECTRUM_WEBAPP_ENGINE':'qt'}
        env.pop('WAYLAND_DISPLAY',None)
        env.pop('DISPLAY',None)
        server=ThreadingHTTPServer(('127.0.0.1',0),Site)
        thread=threading.Thread(target=server.serve_forever,daemon=True)
        thread.start()
        old={k:os.environ.get(k) for k in ['XDG_DATA_HOME','XDG_CACHE_HOME']}
        try:
            for key in old:os.environ[key]=env[key]
            store=Store()
            preview=store.preview('http://localhost:'+str(server.server_port))
            assert preview['name']=='Runtime Fixture' and preview['icon_source']=='manifest',preview
            personal=store.save({'name':'Personal','url':preview['url'],'preview_token':preview['token']})
            preview=store.preview(preview['url'])
            work=store.save({'name':'Work','url':preview['url'],'preview_token':preview['token']})
            probe=folder/'probe.py'
            probe.write_text(PROBE)
            observations=[]
            for app,mode in [(personal,'write'),(personal,'read'),(work,'read')]:
                result=subprocess.run([sys.executable,str(probe),app['id'],mode],env=env,capture_output=True,text=True,timeout=25)
                output=result.stdout+result.stderr
                assert result.returncode==0,output
                line=next((line for line in result.stdout.splitlines() if line.startswith('WEBAPP_PROBE ')),None)
                assert line,output
                row=json.loads(line[len('WEBAPP_PROBE '):])
                assert row['desktop_file']=='spectrum-webapp-'+app['id'],row
                assert not row['off_the_record'] and row['web_views']==1,row
                assert any(url.endswith('/external') for url in row['external']),row
                assert any(url.endswith('/popup') for url in row['external']),row
                assert '127.0.0.1:9' not in row['url'],row
                observations.append(row)
            assert observations[1]['before']['storage']=='personal',observations
            assert 'session=personal' in observations[1]['before']['cookie'],observations
            assert observations[2]['before']=={'storage':None,'cookie':''},observations
            for app in [personal,work]:
                assert (store.folder(app['id'])/'profile').is_dir()
                store.remove(app['id'])
                assert not store.folder(app['id']).exists()
                assert not (store.cache/app['id']).exists()
            print(json.dumps({'runtime_checks':'passed','launches':3,'manifest_svg_preview':True,'cookies_and_storage_persist':True,
                              'separate_accounts':True,'external_navigation_and_popups_routed':True,'unique_desktop_ids':True,'removal_cleans_profiles_and_caches':True}))
        finally:
            for key,value in old.items():
                if value is None:os.environ.pop(key,None)
                else:os.environ[key]=value
            server.shutdown()
            server.server_close()


if __name__=='__main__':main()
