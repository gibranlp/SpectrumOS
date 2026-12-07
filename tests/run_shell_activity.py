#!/usr/bin/env python3
import os
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'configs/spectrum-shell/shell.qml').read_text()
bindings = '\n'.join(re.search(r'    readonly property bool ' + name + r':.*?(?=\n    (?:readonly|property)|\n\n)', source, re.S)[0]
                     for name in ('statisticsVisible', 'waveformVisible'))
with tempfile.TemporaryDirectory(prefix='spectrum-shell-activity-') as directory:
    test = Path(directory) / 'Test.qml'
    test.write_text('''import QtQuick
import QtTest
Item {
    id: shell
    property bool gamingActive: false
    property var media: ({playing: true})
    QtObject { id: bars; property var instances: [] }
''' + bindings + '''
    TestCase {
        name: "ShellActivity"
        when: true
        function init() { shell.gamingActive=false; shell.media=({playing:true}); bars.instances=[]; }
        function bar(profile, visible=true) {
            return {barProfile:profile,barVisible:visible,widgetOpen:false,dashboardOpen:false,controlCenterOpen:false};
        }
        function test_hidden_multimedia_does_not_capture_audio() {
            bars.instances=[bar("multimedia",false)];verify(!shell.waveformVisible);
            bars.instances=[bar("multimedia")];verify(shell.waveformVisible);
            shell.gamingActive=true;verify(!shell.waveformVisible);
            shell.gamingActive=false;verify(shell.waveformVisible);
        }
        function test_paused_media_and_hidden_stats_stop_polling() {
            bars.instances=[bar("multimedia")];shell.media=({playing:false});verify(!shell.waveformVisible);
            bars.instances=[bar("detailed",false)];verify(!shell.statisticsVisible);
            bars.instances=[bar("detailed")];verify(shell.statisticsVisible);
        }
        function test_visible_audio_and_control_panels_keep_working() {
            const panel=bar("standard");panel.widgetOpen=true;panel.widgetPage="audio";panel.controlCenterOpen=true;
            bars.instances=[panel];shell.media=({playing:false});
            verify(shell.waveformVisible);verify(shell.statisticsVisible);
            shell.gamingActive=true;verify(!shell.waveformVisible);
        }
    }
}
''')
    result = subprocess.run(['/usr/lib/qt6/bin/qmltestrunner', '-input', str(test)],
                            env=dict(os.environ, QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software'),
                            capture_output=True, text=True, timeout=15)
    print(result.stdout + result.stderr, end='')
    raise SystemExit(result.returncode)
