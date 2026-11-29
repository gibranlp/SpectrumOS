#!/usr/bin/env python3
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
if '--session' not in sys.argv:
    with tempfile.TemporaryDirectory(prefix='spectrum-calendar-eds-') as temporary:
        base=Path(temporary)
        environment=dict(os.environ,GSETTINGS_BACKEND='memory',TZ='America/Cancun')
        for key,name in [('XDG_CONFIG_HOME','config'),('XDG_DATA_HOME','data'),('XDG_CACHE_HOME','cache'),('XDG_RUNTIME_DIR','runtime')]:
            folder=base/name;folder.mkdir(mode=0o700);environment[key]=str(folder)
        environment.pop('DBUS_SESSION_BUS_ADDRESS',None)
        result=subprocess.run(['dbus-run-session','--',sys.executable,__file__,'--session'],env=environment,capture_output=True,text=True,timeout=40)
        print(result.stdout+result.stderr)
        raise SystemExit(result.returncode)

api=runpy.run_path(str(ROOT/'scripts/calendar-adapter'))
ECal,EDataServer,ICal,_,GLib=api['libraries']()
registry=EDataServer.SourceRegistry.new_sync(None)
source=EDataServer.Source.new_with_uid('spectrum-calendar-fixture',None)
source.set_parent('local-stub');source.set_display_name('Spectrum calendar fixture');source.set_enabled(True)
extension=source.get_extension(EDataServer.SOURCE_EXTENSION_CALENDAR)
extension.set_backend_name('local');extension.set_color('#88aaee');extension.set_selected(True)
assert registry.commit_source_sync(source,None)
client=ECal.Client.connect_sync(source,ECal.ClientSourceType.EVENTS,2,None)

def component(text):return ICal.Component.new_from_string(text.replace('\n','\r\n'))

master=component('''BEGIN:VEVENT
UID:recurring-fixture
DTSTART:20261124T140000Z
DTEND:20261124T150000Z
RRULE:FREQ=DAILY;COUNT=3
EXDATE:20261126T140000Z
SUMMARY:Recurring fixture
END:VEVENT
''')
assert client.create_object_sync(master,ECal.OperationFlags.NONE,None)[0]
changed=component('''BEGIN:VEVENT
UID:recurring-fixture
RECURRENCE-ID:20261125T140000Z
DTSTART:20261125T160000Z
DTEND:20261125T170000Z
SUMMARY:Moved fixture
END:VEVENT
''')
assert client.modify_object_sync(changed,ECal.ObjModType.THIS,ECal.OperationFlags.NONE,None)
all_day=component('''BEGIN:VEVENT
UID:all-day-fixture
DTSTART;VALUE=DATE:20261120
DTEND;VALUE=DATE:20261122
SUMMARY:All-day fixture
END:VEVENT
''')
assert client.create_object_sync(all_day,ECal.OperationFlags.NONE,None)[0]
before=sorted(c.as_ical_string() for c in client.get_object_list_sync('#t',None)[1])
result=api['snapshot'](dict(month='2026-11'))
assert result['available'],result
assert not result['errors'],result['errors']
rows=[r for r in result['events'] if r['source_uid']=='spectrum-calendar-fixture']
recurring=[r for r in rows if r['uid']=='recurring-fixture']
assert [(r['date'],r['start_text']) for r in recurring]==[('2026-11-24','09:00'),('2026-11-25','11:00')],recurring
assert [r['date'] for r in rows if r['uid']=='all-day-fixture']==['2026-11-20','2026-11-21'],rows
assert all(r['all_day'] for r in rows if r['uid']=='all-day-fixture')
opened=api['worker']('open',recurring[1])
assert 'comp-uid=recurring-fixture' in opened['uri'] and 'comp-rid=' in opened['uri'],opened
sources=api['list_sources']()
api['select_source']('spectrum-calendar-fixture',False,sources)
hidden=api['snapshot'](dict(month='2026-11'))
assert not any(r['source_uid']=='spectrum-calendar-fixture' for r in hidden['events'])
assert source.get_extension(EDataServer.SOURCE_EXTENSION_CALENDAR).get_selected()
after=sorted(c.as_ical_string() for c in client.get_object_list_sync('#t',None)[1])
assert before==after
print(json.dumps(dict(eds_fixture=True,recurrence_exception=True,exdate=True,all_day_exclusive_end=True,source_selection=True,event_uri=True,calendar_objects_unchanged=True)))
