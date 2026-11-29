#!/usr/bin/env python3
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='spectrum-webapps-ui-') as directory:
    folder=Path(directory)
    runtime=folder/'runtime'
    runtime.mkdir(mode=0o700)
    shutil.copytree(root/'configs/spectrum-shell',folder/'ui')
    (folder/'shell.qml').write_text((root/'tests/qml/WebAppsTests.qml').read_text().replace('../../configs/spectrum-shell','ui'))
    fixture=folder/'webapps-adapter'
    fixture.write_text('''#!/usr/bin/env python3
import json,sys,time
from pathlib import Path
request=json.loads(sys.argv[2]);action=sys.argv[1]
state=Path(__file__).with_name('apps.json')
apps=json.loads(state.read_text()) if state.exists() else []
if request.get('fail'):
 print(json.dumps({'ok':False,'error':'Fixture failure'}));sys.exit(1)
if action=='preview':
 time.sleep(.1);print(json.dumps({'ok':True,'preview':{'url':'https://example.com/','name':'Example','domain':'example.com','token':'a','icon':'','warning':''}}));sys.exit()
if action=='save':apps=[dict(request,id='a',domain='example.com',allowed_domains=['example.com'],icon='')]
if action=='remove':apps=[]
state.write_text(json.dumps(apps))
print(json.dumps({'ok':True,'apps':apps}))
''')
    fixture.chmod(0o755)
    env={**os.environ,'QT_QPA_PLATFORM':'offscreen','QT_QUICK_BACKEND':'software','XDG_RUNTIME_DIR':str(runtime),'SPECTRUM_WEBAPPS_FIXTURE':str(folder)}
    env.pop('WAYLAND_DISPLAY',None)
    env.pop('DISPLAY',None)
    result=subprocess.run(['qs','--path',str(folder/'shell.qml')],env=env,capture_output=True,text=True,timeout=30)
    output=result.stdout+result.stderr
    print(output)
    assert result.returncode==0 and re.search(r'Web Apps UI: \d+ passed 0 failed',output),output
