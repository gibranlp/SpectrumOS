from pathlib import Path
import json
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='spectrum-session-state-') as directory:
    folder = Path(directory)
    status = folder / 'session-status.json'
    status.write_text(json.dumps({'ukvm': None}))
    source = '''import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "SOURCE" as Shell
TestCase {
    name: "SessionState"
    Shell.UkvmControlState { id: state; statusPath: "STATUS" }
    FileView { id: writer; path: "STATUS" }
    onCompletedChanged: if (completed) { console.log("SESSION_TESTS", qtest_results.passCount, qtest_results.failCount); Qt.quit(); }
    function record(focus, updated) {
        return {schema_version:1,ok:true,data:{runtime:{state:"running",snapshot:{state:"running",focus:focus,updated:updated,active_peer:"other"}},peers:[{node_id:"other",name:"Other computer"}]}};
    }
    function test_runtime_changes_and_atomic_replacement() {
        writer.setText(JSON.stringify({ukvm:record("Controlled",Date.now()/1000)}));
        tryCompare(state,"active",true);
        compare(state.peerName,"Other computer");
        writer.setText(JSON.stringify({ukvm:record("Local",Date.now()/1000)}));
        tryCompare(state,"active",false);
        writer.setText(JSON.stringify({ukvm:record("Controlled",Date.now()/1000-7)}));
        wait(50);
        verify(!state.active);
        writer.setText(JSON.stringify({ukvm:record("Controlled",Date.now()/1000)}));
        tryCompare(state,"active",true);
        writer.setText("invalid json");
        tryCompare(state,"active",false);
    }
}
'''.replace('SOURCE',(ROOT/'configs/spectrum-shell').as_uri()).replace('STATUS',status.as_posix())
    path=folder/'shell.qml';path.write_text(source)
    result=subprocess.run(['qs','-p',str(path)],capture_output=True,text=True,timeout=15,
                          env={**os.environ,'QT_QPA_PLATFORM':'offscreen','QT_QUICK_BACKEND':'software','XDG_RUNTIME_DIR':directory})
    output=result.stdout+result.stderr
    print(output)
    if result.returncode or 'SESSION_TESTS 2 0' not in output:
        raise SystemExit(1)
