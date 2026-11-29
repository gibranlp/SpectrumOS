pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls

ColumnLayout {
    id: widget
    required property var theme
    required property string backendDir
    property bool active: false
    property var items: []
    property var preferences: ({enabled:true,persistent:false})
    property bool running: false
    property string message: ""
    property bool confirmClear: false
    property bool confirmPersistence: false
    property alias busy: backend.busy
    spacing: 8
    function refresh(): void { if (!backend.busy) backend.call("list", {query:search.text}); }
    function operation(action, payload): void {
        message = "";
        backend.call(action, payload);
    }
    onActiveChanged: {
        if (active) { refresh(); Qt.callLater(() => search.forceActiveFocus()); }
        else { confirmClear = false; confirmPersistence = false; items = []; search.text = ""; }
    }
    Component.onCompleted: if (active) refresh()
    Timer { interval: 2000; repeat: true; running: widget.active; onTriggered: widget.refresh() }
    Timer { id: delay; interval: 180; onTriggered: widget.refresh() }
    BackendRequest {
        id: backend
        executable: widget.backendDir + "/clipboard-adapter"
        onCompleted: result => {
            if (backend.action === "copy") widget.message = qsTranslate("Spectrum", "Copied. Paste in your application.");
            if (widget.active) widget.items = result.items || [];
            widget.preferences = result.settings;
            widget.running = result.running;
        }
    }
    component Label: Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: widget.theme.colors.foreground
        font { family:widget.theme.fontFamily; pixelSize:widget.theme.fontSize }
    }
    component Button: ShellButton {
        fontFamily: widget.theme.fontFamily
        fontSize: widget.theme.fontSize
        backgroundColor: widget.theme.colors.surface_alt
        foregroundColor: widget.theme.colors.foreground
        enabled: !backend.busy
    }
    RowLayout {
        Layout.fillWidth: true
        Button { objectName: "clipboard-pause"; label: widget.preferences.enabled ? qsTranslate("Spectrum", "Pause history") : qsTranslate("Spectrum", "Resume history"); onClicked: widget.operation("settings",{enabled:!widget.preferences.enabled}) }
        Button { label: qsTranslate("Spectrum", "Clear history"); onClicked: widget.confirmClear = !widget.confirmClear }
        Item { Layout.fillWidth: true }
    }
    Label { text: !widget.running ? qsTranslate("Spectrum", "Clipboard watcher is not running.") : widget.preferences.enabled ? qsTranslate("Spectrum", "Capturing text and PNG images on this PC.") : qsTranslate("Spectrum", "History is paused."); color: widget.theme.colors.muted }
    ShellCheckBox {
        id: persistenceChoice
        objectName: "clipboard-persistence"
        theme: widget.theme
        label: qsTranslate("Spectrum", "Keep history after signing out")
        value: widget.preferences.persistent
        enabled: !backend.busy
        onChangeRequested: widget.confirmPersistence = true
    }
    RowLayout {
        visible: widget.confirmPersistence
        Layout.fillWidth: true
        Label { text: qsTranslate("Spectrum", "Changing persistence clears existing history.") }
        Button { label: qsTranslate("Spectrum", "Change and clear"); onClicked: { widget.operation("settings",{persistent:!widget.preferences.persistent}); widget.confirmPersistence = false; } }
        Button { label: qsTranslate("Spectrum", "Cancel"); onClicked: widget.confirmPersistence = false }
    }
    RowLayout {
        visible: widget.confirmClear
        Layout.fillWidth: true
        Label { text: qsTranslate("Spectrum", "Delete all history, including pins? The current clipboard stays available.") }
        Button { label: qsTranslate("Spectrum", "Delete all"); onClicked: { widget.operation("clear",{}); widget.confirmClear = false; } }
        Button { label: qsTranslate("Spectrum", "Cancel"); onClicked: widget.confirmClear = false }
    }
    Controls.TextField {
        id: search
        objectName: "clipboard-search"
        Layout.fillWidth: true
        placeholderText: qsTranslate("Spectrum", "Search clipboard history")
        Accessible.name: placeholderText
        color: widget.theme.colors.foreground
        selectionColor: widget.theme.colors.accent
        selectedTextColor: widget.theme.colors.background
        placeholderTextColor: widget.theme.colors.muted
        font { family:widget.theme.fontFamily; pixelSize:widget.theme.fontSize }
        background: Rectangle { radius:8; color:widget.theme.colors.background }
        onTextChanged: if (widget.active) delay.restart()
        onAccepted: if (widget.items.length) { widget.operation("copy",{id:widget.items[0].id}); }
    }
    Label { visible: backend.error.length > 0; text: backend.error; color: widget.theme.colors.error || widget.theme.colors.foreground }
    Label { visible: widget.message.length > 0; text: widget.message; color: widget.theme.colors.accent }
    ListView {
        objectName: "clipboard-results"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 6
        model: widget.items
        delegate: Rectangle {
            required property var modelData
            width: ListView.view.width
            height: row.implicitHeight + 16
            radius: 8
            color: widget.theme.colors.background
            RowLayout {
                id: row
                anchors { left:parent.left; right:parent.right; top:parent.top; margins:8 }
                Label { text: modelData.preview; maximumLineCount:3; elide:Text.ElideRight }
                Button { label: qsTranslate("Spectrum", "Copy"); onClicked: { widget.operation("copy",{id:modelData.id}); } }
                Button { label: modelData.pinned ? qsTranslate("Spectrum", "Unpin") : qsTranslate("Spectrum", "Pin"); onClicked: widget.operation("pin",{id:modelData.id}) }
                Button { label: qsTranslate("Spectrum", "Delete"); onClicked: widget.operation("delete",{id:modelData.id}) }
            }
        }
        Controls.ScrollBar.vertical: Controls.ScrollBar {
            id: historyScroll
            policy: Controls.ScrollBar.AsNeeded
            implicitWidth: 6
            padding: 0
            contentItem: Rectangle {
                implicitWidth: 6
                implicitHeight: 32
                radius: 3
                color: historyScroll.pressed ? widget.theme.colors.accent : widget.theme.colors.muted
                opacity: historyScroll.active ? 0.9 : 0.5
            }
            background: Rectangle { color: "transparent" }
        }
    }
    Label { visible: widget.items.length === 0; text: qsTranslate("Spectrum", "No clipboard items. Copy something to get started."); color:widget.theme.colors.muted }
    Label { text: qsTranslate("Spectrum", "Session-only by default · 100 items · 2 MiB per item. Sensitive hints are honored when supplied by the source application."); color:widget.theme.colors.muted; font.pixelSize:widget.theme.fontSize-2 }
}
