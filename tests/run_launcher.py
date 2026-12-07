#!/usr/bin/env python3
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="spectrum-launcher-test-") as temporary:
    directory = Path(temporary)
    shutil.copytree(root / "configs/spectrum-shell", directory / "shell")
    launcher = directory / "shell/Launcher.qml"
    source = launcher.read_text().replace("PanelWindow {", "FloatingWindow {\n    implicitWidth: 1000; implicitHeight: 900", 1)
    for line in ("    WlrLayershell.keyboardFocus: panelFocus.mode\n", "    exclusionMode: ExclusionMode.Ignore\n", "    WlrLayershell.layer: WlrLayer.Top\n", '    WlrLayershell.namespace: "spectrum-widget-launcher"\n', "    anchors { top: true; bottom: true; left: true; right: true }\n"):
        source = source.replace(line, "", 1)
    launcher.write_text(source)
    backend = directory / "application-adapter"
    shutil.copyfile(root / "scripts/application-adapter", backend)
    backend.chmod(0o755)
    unified = directory / "unified-search-adapter"
    unified.write_text("""#!/usr/bin/env python3
import json,os,sys,time
from pathlib import Path
request=json.loads(sys.argv[2])
if sys.argv[1]=='activate':
 with Path(os.environ['SPECTRUM_LAUNCHER_ACTIVATION_FILE']).open('a') as stream:stream.write(json.dumps(request)+'\\n')
 print(json.dumps(dict(ok=True)));sys.exit()
if sys.argv[1]=='browsers':
 print(json.dumps(dict(ok=True,defaultBrowser='firefox.desktop',browsers=[dict(id='firefox.desktop',name='Firefox',icon='firefox'),dict(id='chromium.desktop',name='Chromium',icon='chromium')])));sys.exit()
if sys.argv[1]=='preview':
 print(json.dumps(dict(ok=True,preview=dict(kind='text',name='Preview fixture',text='Preview body'))));sys.exit()
query=request['query']
if query in ('old','telegram'):time.sleep(.3)
results=[dict(kind='tool',id='night-color',name=query+' result',genericName='Desktop tool',icon='system-search')]
if query=='telegram':results=[dict(kind='file',id='/tmp/telegram',name='Telegram',genericName='File'),dict(kind='favorite',id='favorite',name='Telegram',genericName='Favorite')]
if query=='browser-fixture':results=[dict(kind='favorite',id='browser-bookmark',name='Browser fixture',genericName='Favorite')]
if query=='file-fixture':results=[dict(kind='file',id='/tmp/file fixture.txt',name='File fixture',genericName='File')]
print(json.dumps(dict(ok=True,query=query,scope=request['scope'],warnings=[],results=results)))
""")
    unified.chmod(0o755)
    entry = directory / "data/applications/spectrum-launcher-fixture.desktop"
    entry.parent.mkdir(parents=True)
    entry.write_text("[Desktop Entry]\nType=Application\nName=Launcher Removal Fixture\nExec=/bin/true\n")
    (entry.parent/"telegram-fixture.desktop").write_text("[Desktop Entry]\nType=Application\nName=Telegram Desktop\nExec=/bin/true\n")
    runtime = directory / "runtime"
    runtime.mkdir(mode=0o700)
    test = directory / "LauncherTests.qml"
    test.write_text((root / "tests/qml/LauncherTests.qml").read_text().replace('"../../configs/spectrum-shell"', '"shell"'))
    environment = dict(os.environ, HOME=str(directory), XDG_DATA_HOME=str(directory / "data"),
                       XDG_DATA_DIRS=str(directory / "system"), XDG_RUNTIME_DIR=str(runtime),
                       SPECTRUM_SHELL_BACKEND_DIR=str(directory), SPECTRUM_LAUNCHER_TEST_ENTRY=str(entry),
                       SPECTRUM_LAUNCHER_ACTIVATION_FILE=str(directory/"activation.jsonl"))
    result = subprocess.run(["qs", "--path", str(test), "--no-color"], env=environment, capture_output=True, text=True, timeout=15)
    output = result.stdout + result.stderr
    print(output, end="")
    if result.returncode or not re.search(r"\b\d+ passed 0 failed", output):
        raise SystemExit(1)
    import json
    requests=[json.loads(line) for line in (directory/'activation.jsonl').read_text().splitlines()]
    assert [(item['id'],item.get('browser')) for item in requests if item.get('kind')=='favorite']==[('browser-bookmark','chromium.desktop'),('browser-bookmark','firefox.desktop')],requests
    assert [item['action'] for item in requests if item.get('kind')=='file']==['copy-path','open'],requests
    print('Favorite Enter and icon click forwarded the selected browsers.')
