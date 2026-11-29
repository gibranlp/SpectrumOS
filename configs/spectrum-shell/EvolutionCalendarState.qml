import QtQuick

QtObject {
    id: state
    required property string backendDir
    property bool active: false
    property string month: Qt.formatDate(new Date(), "yyyy-MM")
    property bool available: false
    property bool loaded: false
    property var calendars: []
    property var events: []
    property var failures: []
    property bool limited: false
    property bool pending: false
    property string submittedMonth: ""
    readonly property bool busy: backend.busy
    readonly property string error: backend.error ? qsTranslate("Spectrum", "Could not read Evolution calendars. Open Evolution to check your accounts.") : ""
    signal launchRequested(string uri)

    function refresh(): void {
        pending = true;
        if (active && !busy) delay.restart();
    }
    function select(uid, selected): void {
        if (busy || !active) return;
        pending = false;
        submittedMonth = month;
        backend.call("set-selection", {uid:uid,selected:selected,month:month});
    }
    function openEvent(event): void {
        if (busy || !active) return;
        backend.call("open", {source_uid:event.source_uid,uid:event.uid,recurrence_id:event.recurrence_id || ""});
    }
    onMonthChanged: { events = []; refresh(); }
    onActiveChanged: {
        if (active) refresh();
        else { pending = false; delay.stop(); events = []; }
    }
    Component.onCompleted: if (active) refresh()
    property Timer delay: Timer {
        interval: 120
        onTriggered: {
            if (!state.active || state.busy) return;
            state.pending = false;
            state.submittedMonth = state.month;
            backend.call("snapshot", {month:state.month});
        }
    }
    property Timer poll: Timer {
        interval: 60000
        repeat: true
        running: state.active
        onTriggered: state.refresh()
    }
    property BackendRequest backend: BackendRequest {
        executable: state.backendDir + "/calendar-adapter"
        onBusyChanged: if (!busy && state.pending && state.active) state.delay.restart()
        onCompleted: result => {
            if (!state.active) return;
            if (result.uri) { state.launchRequested(result.uri); return; }
            if (result.month !== state.month) { state.pending = true; return; }
            state.available = result.available === true;
            state.loaded = true;
            state.calendars = result.calendars || [];
            state.events = result.events || [];
            state.failures = result.errors || [];
            state.limited = result.limited === true;
        }
    }
}
