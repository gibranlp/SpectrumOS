pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: widget
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(widget.theme.colors, "clipboard")
    required property string backendDir
    property bool active: false
    property var items: []
    property string listedQuery: ""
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
        backend.call(action, Object.assign({query: search.text}, payload));
    }
    onActiveChanged: {
        if (active) { refresh(); Qt.callLater(() => search.forceActiveFocus()); }
        else { confirmClear = false; confirmPersistence = false; items = []; listedQuery = ""; search.text = ""; }
    }
    Component.onCompleted: if (active) refresh()
    Timer { interval: 2000; repeat: true; running: widget.active; onTriggered: widget.refresh() }
    Timer { id: delay; interval: 180; onTriggered: widget.refresh() }
    BackendRequest {
        id: backend
        property string requestedQuery: ""
        executable: widget.backendDir + "/clipboard-adapter"
        onBusyChanged: if (busy) requestedQuery = search.text
        onCompleted: result => {
            if (backend.action === "copy") widget.message = qsTranslate("Spectrum", "Copied. Paste in your application.");
            if (widget.active && requestedQuery === search.text) {
                widget.listedQuery = requestedQuery;
                const updated = result.items || [];
                if (JSON.stringify(widget.items) !== JSON.stringify(updated)) widget.items = updated;
            } else if (widget.active) {
                delay.restart();
            }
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
    Label { visible: !widget.running; text: qsTranslate("Spectrum", "Clipboard watcher is not running."); color: widget.theme.colors.muted }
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
        selectionColor: widget.featureAccent
        selectedTextColor: widget.theme.colors.background
        placeholderTextColor: widget.theme.colors.muted
        font { family:widget.theme.fontFamily; pixelSize:widget.theme.fontSize }
        background: Rectangle { radius:8; color:widget.theme.colors.background }
        onTextChanged: if (widget.active) delay.restart()
        onAccepted: if (widget.listedQuery === text && widget.items.length && !backend.busy)
            widget.operation("copy", {id: widget.items[0].id})
    }
    Label { visible: backend.error.length > 0; text: backend.error; color: widget.theme.colors.error || widget.theme.colors.foreground }
    Label { visible: widget.message.length > 0; text: widget.message; color: widget.featureAccent }
    ListView {
        objectName: "clipboard-results"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 6
        model: widget.items
        delegate: Rectangle {
            id: entry
            required property var modelData
            readonly property bool isImage: String(modelData.mime).startsWith("image/")
            width: ListView.view.width
            height: row.implicitHeight + 24
            radius: 12
            color: widget.theme.colors.surface_alt
            RowLayout {
                id: row
                anchors { left:parent.left; right:parent.right; top:parent.top; margins:12 }
                Image {
                    objectName: "clipboard-thumbnail"
                    visible: entry.isImage && Boolean(entry.modelData.thumbnail)
                    Accessible.name: entry.modelData.screenshot ? qsTranslate("Spectrum", "Screenshot") : qsTranslate("Spectrum", "Image")
                    Layout.preferredWidth: Math.min(112, row.width * 0.23)
                    Layout.preferredHeight: 72
                    source: entry.isImage && entry.modelData.thumbnail ? "data:image/png;base64," + entry.modelData.thumbnail : ""
                    fillMode: Image.PreserveAspectFit
                    cache: false
                }
                Label {
                    text: !entry.isImage ? modelData.preview : modelData.screenshot
                        ? qsTranslate("Spectrum", "Screenshot") : qsTranslate("Spectrum", "Image")
                    visible: !entry.isImage || row.width >= 350 || !modelData.thumbnail
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    color: modelData.pinned ? widget.featureAccent : widget.theme.colors.foreground
                    font.pixelSize: widget.theme.fontSize + 2
                    font.weight: modelData.pinned ? Font.DemiBold : Font.Normal
                }
                Button {
                    label: qsTranslate("Spectrum", "Copy")
                    onClicked: widget.operation("copy", {id:modelData.id})
                }
                Button { label: modelData.pinned ? qsTranslate("Spectrum", "Unpin") : qsTranslate("Spectrum", "Pin"); onClicked: widget.operation("pin",{id:modelData.id}) }
                Button { label: qsTranslate("Spectrum", "Delete"); onClicked: widget.operation("delete",{id:modelData.id}) }
            }
        }
        Controls.ScrollBar.vertical: ThinScrollBar { thumbColor: widget.theme.colors.muted }
    }
    Label { visible: widget.items.length === 0; text: qsTranslate("Spectrum", "No clipboard items. Copy something to get started."); color:widget.theme.colors.muted }
}
