import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='spectrum-productivity-ui-') as temporary:
    folder=Path(temporary)
    (folder/'runtime').mkdir(mode=0o700)
    shutil.copytree(root/'configs/spectrum-shell',folder/'ui')
    (folder/'shell.qml').write_text((root/'tests/qml/ProductivityToolsTests.qml').read_text().replace('../../configs/spectrum-shell','ui'))
    source='''#!/usr/bin/env python3
import json,sys
from pathlib import Path
name=Path(sys.argv[0]).name;action=sys.argv[1];request=json.loads(sys.argv[2]);path=Path(__file__).with_suffix('.json')
if name=='night-color-adapter':
 settings=json.loads(path.read_text()) if path.exists() else dict(enabled=False,scheduled=True,start='20:00',end='07:00',temperature=4500)
 if action=='save':
  if request['start']=='wrong':print(json.dumps(dict(ok=False,error='Invalid time')));sys.exit(1)
  settings=request;path.write_text(json.dumps(settings))
 print(json.dumps(dict(ok=True,settings=settings,available=True,running=settings['enabled'],scheduled_active=settings['enabled'])))
else:
 data=json.loads(path.read_text()) if path.exists() else dict(settings=dict(enabled=True,persistent=False),items=[dict(id='a',preview='fixture text',mime='text/plain',pinned=False,bytes=12)])
 if action=='settings':data['settings'].update(request)
 if action=='clear':data['items']=[]
 path.write_text(json.dumps(data));print(json.dumps(dict(ok=True,running=True,**data)))
'''
    for name in ('night-color-adapter','clipboard-adapter'):
        path=folder/name;path.write_text(source);path.chmod(0o755)
    env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=str(folder/'runtime'),SPECTRUM_PRODUCTIVITY_FIXTURE=str(folder))
    env.pop('DISPLAY',None);env.pop('WAYLAND_DISPLAY',None)
    result=subprocess.run(['qs','--path',str(folder/'shell.qml'),'--no-color'],env=env,capture_output=True,text=True,timeout=30)
    output=result.stdout+result.stderr
    print(output)
    if result.returncode or not re.search(r'Productivity UI: \d+ passed 0 failed',output):raise SystemExit(1)
