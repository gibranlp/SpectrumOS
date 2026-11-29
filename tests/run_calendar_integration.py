import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='spectrum-calendar-ui-') as temporary:
    folder=Path(temporary);(folder/'runtime').mkdir(mode=0o700)
    shutil.copytree(root/'configs/spectrum-shell',folder/'ui')
    (folder/'shell.qml').write_text((root/'tests/qml/CalendarIntegrationTests.qml').read_text().replace('../../configs/spectrum-shell','ui'))
    helper=folder/'calendar-adapter'
    helper.write_text('''#!/usr/bin/env python3
import json,sys,time
from pathlib import Path
request=json.loads(sys.argv[2]);action=sys.argv[1];month=request.get('month','2026-11');path=Path(__file__).with_suffix('.json')
selected=json.loads(path.read_text()) if path.exists() else True
if action=='set-selection':selected=request['selected'];path.write_text(json.dumps(selected))
if action=='open':print(json.dumps(dict(ok=True,uri='calendar:?source-uid=work&comp-uid=event')));sys.exit()
if month=='2026-10':time.sleep(.25)
print(json.dumps(dict(ok=True,available=True,month=month,calendars=[dict(uid='work',name='Work',color='#8899cc',selected=selected)],events=[dict(kind='event',uid='event',source_uid='work',date=month+'-24',title='Fixture',calendar='Work',color='#8899cc')] if selected else [],errors=[],limited=False)))
''');helper.chmod(0o755)
    env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=str(folder/'runtime'),SPECTRUM_CALENDAR_FIXTURE=str(folder))
    env.pop('WAYLAND_DISPLAY',None);env.pop('DISPLAY',None)
    result=subprocess.run(['qs','--path',str(folder/'shell.qml'),'--no-color'],env=env,capture_output=True,text=True,timeout=20)
    output=result.stdout+result.stderr
    print(output)
    if result.returncode or not re.search(r'Calendar integration UI: \d+ passed 0 failed',output):raise SystemExit(1)
