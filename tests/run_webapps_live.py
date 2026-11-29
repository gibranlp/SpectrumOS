#!/usr/bin/env python3
from http.server import ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0,'/usr/lib/spectrumos')
from spectrum_webapps import Store
sys.path.insert(0,str(Path(__file__).resolve().parent))
from run_webapps_runtime import Site

store=Store()
server=ThreadingHTTPServer(('127.0.0.1',0),Site)
threading.Thread(target=server.serve_forever,daemon=True).start()
apps=[]
processes=[]
with tempfile.TemporaryDirectory(prefix='spectrum-webapp-live-') as directory:
    folder=Path(directory)
    try:
        for name in ['Spectrum Web App QA Personal','Spectrum Web App QA Work']:
            preview=store.preview('http://localhost:'+str(server.server_port))
            with store.locked():
                apps.append(store.save({'name':name,'url':preview['url'],'preview_token':preview['token']}))
        catalogue=json.loads(subprocess.run(['/usr/lib/spectrumos/application-adapter','--json'],capture_output=True,text=True,check=True).stdout)
        for app in apps:
            assert any(row['id']=='spectrum-webapp-'+app['id'] for row in catalogue['applications']),app['id']
            subprocess.run(['desktop-file-validate',str(store.desktop_path(app['id']))],check=True)
            log=(folder/(app['id']+'.log')).open('w')
            process=subprocess.Popen(['/usr/lib/spectrumos/spectrum-webapp',app['id']],stdout=log,stderr=log)
            processes.append((process,log))
        clients=[]
        deadline=time.monotonic()+15
        while time.monotonic()<deadline:
            clients=json.loads(subprocess.run(['hyprctl','-j','clients'],capture_output=True,text=True,check=True).stdout)
            if all(any(row['class']=='spectrum-webapp-'+app['id'] for row in clients) for app in apps):break
            if any(process.poll() is not None for process,_ in processes):
                raise AssertionError('Runtime exited: '+''.join(p.read_text() for p in folder.glob('*.log')))
            time.sleep(.2)
        for app in apps:
            assert sum(row['class']=='spectrum-webapp-'+app['id'] for row in clients)==1,'Missing unique Wayland app class: '+json.dumps([{'class':r['class'],'title':r['title']} for r in clients if 'Fixture' in r['title'] or 'chrome' in r['class'] or 'webapp' in r['class']])
        for app in apps:
            window = next(row for row in clients if row['class']=='spectrum-webapp-'+app['id'])
            assert not window['floating'], 'Webapp must follow normal tiled layout'
        try:
            with store.locked():store.remove(apps[0]['id'])
            raise AssertionError('Removed a running app')
        except ValueError as error:
            assert 'Close this web app' in str(error)
        subprocess.run(['/usr/lib/spectrumos/spectrum-webapp',apps[0]['id']],capture_output=True,text=True,check=True,timeout=8)
        time.sleep(.3)
        active=json.loads(subprocess.run(['hyprctl','-j','activewindow'],capture_output=True,text=True,check=True).stdout)
        assert active['class']=='spectrum-webapp-'+apps[0]['id'], 'Second launch must focus the existing app'
        clients=json.loads(subprocess.run(['hyprctl','-j','clients'],capture_output=True,text=True,check=True).stdout)
        assert sum(row['class']=='spectrum-webapp-'+apps[0]['id'] for row in clients)==1
        print(json.dumps({'installed_runtime':'passed','live_hyprland_unique_classes':2,'launcher_entries_visible':2,'second_launch_reuses_window':True,'running_delete_protection':True,'webapps_tiled':True}))
    finally:
        for process,log in processes:
            if process.poll() is None:
                process.terminate()
                try:process.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            log.close()
        for app in apps:
            if store.folder(app['id']).exists():
                with store.locked():store.remove(app['id'])
        server.shutdown()
        server.server_close()
print('LIVE_TEST_APPS_AND_PROFILES_REMOVED')
