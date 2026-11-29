import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import "UkvmControlModel.js" as Model

Item {
    id: state
    property string statusPath: StandardPaths.writableLocation(StandardPaths.RuntimeLocation) + "/spectrumos/session-status.json"
    property var record: null
    property double now: Date.now() / 1000
    readonly property var incoming: Model.incoming(record, now)
    readonly property bool active: incoming.active
    readonly property string peerName: incoming.peerName
    visible: false
    FileView {
        path: state.statusPath
        watchChanges: true
        preload: true
        printErrors: false
        onFileChanged: reload()
        onTextChanged: {
            try { state.record = JSON.parse(text()).ukvm || null; }
            catch (error) { state.record = null; }
            state.now = Date.now() / 1000;
        }
    }
    Timer {
        interval: 1000
        running: state.active
        repeat: true
        onTriggered: state.now = Date.now() / 1000
    }
}
