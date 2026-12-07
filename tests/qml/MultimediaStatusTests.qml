import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell"
Scope {
    QtObject {
        id: shell
        property string barPosition: "top"
        property bool gamingActive: false
        readonly property bool gamingDesktopHidden: gamingActive
        function focusedBar() { return bar; }
        property bool animationsEnabled: false
        property int fontSize: 13
        property string fontFamily: "monospace"
        property var colors: ({surface:"#232029",foreground:"white",accent:"cyan",muted:"gray"})
        property var recording: ({active:false})
        property var audioRecording: ({active:false})
        property var focusState: ({phase:"idle",remaining:60})
    }
    QtObject {
        id: bar
        property string barProfile: "multimedia"
        property var modelData: Quickshell.screens[0]
        property int recorderClicks: 0
        property int audioClicks: 0
        function toggleRecorder() {recorderClicks++;}
        function toggleAudioRecorder() {audioClicks++;}
        function openUtility(page) {}
        function openFocusTimer() {}
    }
    QtObject {id: shellFrame; property int curveRadius: 20; property int thickness: 8}
    QtObject {id: breakReminders; property bool breakActive: false; property int remaining: 30}
    QtObject {id: ukvmControl; property bool active: false; property string peerName: "Test PC"}
    QtObject { id: utilityPanel; property bool expanded: false; property string page: "" }
    QtObject {
        id: simpleTimer
        property bool countdownRunning: false
        property int countdownMs: 0
        property bool stopwatchRunning: false
        property int stopwatchMs: 0
    }
    QtObject {
        id: gamingHydration
        property bool compact: false
        property bool paused: false
        property bool busy: false
    }
    STATUS_CORNER
    TestCase {
        name: "MultimediaStatus"
        when: true
        onCompletedChanged: if(completed) {console.log("Multimedia status:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit();}
        function cleanup() {if(qtest_results.failed) console.warn("Failed:",qtest_results.functionName);}
        function test_indicators_data() {
            const rows=[];
            for(const edge of ["top","bottom","left","right"])
                for(let bits=0;bits<16;bits++) rows.push({tag:edge+bits,edge:edge,bits:bits});
            return rows;
        }
        function test_indicators(data) {
            shell.barPosition=data.edge;
            shell.recording={active:!!(data.bits&1)};
            shell.audioRecording={active:!!(data.bits&2)};
            ukvmControl.active=!!(data.bits&4);
            shell.focusState={phase:data.bits&8?"work":"idle",remaining:60};
            wait(5);
            compare(focusCorner.visible,data.bits!==0);
            const recording=findChild(focusCorner,"corner-recording");
            const remote=findChild(focusCorner,"corner-remote-control");
            compare(recording.visible,!!(data.bits&3));
            compare(remote.visible,!!(data.bits&4));
            compare(findChild(focusCorner,"corner-focus").visible,!!(data.bits&8));
            if(data.bits&1) {recording.screenRequested();compare(bar.recorderClicks>0,true);}
            if(data.bits&2) {recording.audioRequested();compare(bar.audioClicks>0,true);}
            compare(remote.peerName,"Test PC");
            shell.gamingActive=true;compare(focusCorner.visible,false);shell.gamingActive=false;
        }
    }
}
