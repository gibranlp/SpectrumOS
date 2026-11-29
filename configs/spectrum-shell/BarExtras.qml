pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Services.SystemTray

ColumnLayout {
    id: extras
    required property var theme
    required property var window
    property bool detailed: false
    property bool multimedia: false
    WidgetActions { id: catalog }
    signal chosen(string action)
    signal closeRequested()
    spacing: 12
    readonly property var directActions: multimedia ? ["keep-awake", "weather", "network", "audio"] : detailed
        ? ["favorites", "breaks", "battery", "keep-awake", "brightness", "weather", "displays", "typography", "network", "bluetooth", "audio", "notifications"]
        : ["battery", "keep-awake", "weather", "network", "bluetooth", "audio", "notifications"]
    readonly property var actions: (multimedia ? [{icon:"", label:qsTranslate("Spectrum", "Launcher"), action:"launcher", shortcut:"Super+D"}] : []).concat(catalog.widgets).filter(item => !directActions.includes(item.action)).sort((a, b) => a.label.localeCompare(b.label))
    readonly property var filteredActions: {
        const terms = query.text.toLocaleLowerCase().replace(/[+_-]+/g, " ").trim().split(/\s+/).filter(Boolean);
        return actions.filter(item => {
            const text = (item.label + " " + item.action + " " + (item.shortcut || qsTranslate("Spectrum", "Not assigned"))).toLocaleLowerCase().replace(/[+_-]+/g, " ");
            return terms.every(term => text.includes(term));
        });
    }
    onFilteredActionsChanged: {
        actionList.currentIndex = filteredActions.length ? 0 : -1;
        actionList.positionViewAtBeginning();
    }
    function activate(): void {
        query.text = "";
        actionList.currentIndex = filteredActions.length ? 0 : -1;
        actionList.positionViewAtBeginning();
        Qt.callLater(() => query.forceActiveFocus());
    }
    function moveSelection(delta): void {
        if (!filteredActions.length) return;
        actionList.currentIndex = Math.max(0, Math.min(filteredActions.length - 1, actionList.currentIndex + delta));
        actionList.positionViewAtIndex(actionList.currentIndex, ListView.Contain);
    }
    function openSelected(): void {
        if (actionList.currentIndex >= 0 && actionList.currentIndex < filteredActions.length)
            chosen(filteredActions[actionList.currentIndex].action);
    }
    function handleEscape(): void {
        if (query.text) query.text = "";
        else closeRequested();
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 44
        radius: 10
        color: extras.theme.colors.background
        Text {
            anchors.fill: parent
            anchors.leftMargin: 12
            verticalAlignment: Text.AlignVCenter
            visible: !query.text
            text: qsTranslate("Spectrum", "Search widgets…")
            color: extras.theme.colors.muted
            font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize }
        }
        TextInput {
            id: query
            objectName: "bar-extras-search"
            anchors.fill: parent
            anchors.margins: 12
            color: extras.theme.colors.foreground
            selectionColor: extras.theme.colors.accent
            font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize }
            activeFocusOnTab: true
            Keys.onDownPressed: extras.moveSelection(1)
            Keys.onUpPressed: extras.moveSelection(-1)
            Keys.onReturnPressed: extras.openSelected()
            Keys.onEnterPressed: extras.openSelected()
            Keys.onEscapePressed: extras.handleEscape()
        }
    }
    Flow {
        Layout.fillWidth: true
        visible: extras.multimedia
        spacing: 8
        Repeater {
            model: extras.multimedia ? SystemTray.items : []
            Item {
                required property var modelData
                width: 32; height: 32
                Accessible.name: modelData.title || "Tray application"
                Image { anchors.centerIn: parent; width: 22; height: 22; source: parent.modelData.icon; fillMode: Image.PreserveAspectFit }
                KeyboardAction {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onActivated: button => {
                        const point = parent.mapToItem(null, parent.width, parent.height);
                        if (button === Qt.RightButton || parent.modelData.onlyMenu)
                            parent.modelData.display(extras.window, point.x, point.y);
                        else parent.modelData.activate();
                    }
                }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        text: qsTranslate("Spectrum", "↑ / ↓ to choose · Enter to open")
        color: extras.theme.colors.muted
        font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize - 2 }
        wrapMode: Text.Wrap
    }
    Text {
        Layout.fillWidth: true
        visible: !extras.filteredActions.length
        text: qsTranslate("Spectrum", "No matching widgets")
        color: extras.theme.colors.muted
        font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize }
    }
    ListView {
        id: actionList
        objectName: "bar-extras-results"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 6
        model: extras.filteredActions
        keyNavigationEnabled: true
        highlightMoveDuration: 0
        Keys.onReturnPressed: extras.openSelected()
        Keys.onEnterPressed: extras.openSelected()
        Keys.onEscapePressed: extras.handleEscape()
        Controls.ScrollBar.vertical: Controls.ScrollBar {
            policy: Controls.ScrollBar.AsNeeded
            background: Rectangle { color: "transparent" }
            contentItem: Rectangle { implicitWidth: 4; radius: 2; color: extras.theme.colors.muted; opacity: 0.6 }
        }
        delegate: Rectangle {
            id: actionRow
            required property var modelData
            required property int index
            objectName: "bar-extra-" + modelData.action
            width: ListView.view.width
            height: Math.max(46, title.implicitHeight + 20)
            radius: 9
            color: ListView.isCurrentItem ? extras.theme.colors.surface_alt : extras.theme.colors.surface
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 12
                Text {
                    text: actionRow.modelData.icon
                    color: extras.theme.colors.accent
                    font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize + 4 }
                }
                Text {
                    id: title
                    Layout.fillWidth: true
                    text: actionRow.modelData.label
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: extras.theme.colors.foreground
                    font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize; bold: true }
                }
                Text {
                    Layout.maximumWidth: 125
                    objectName: "bar-extra-shortcut-" + actionRow.modelData.action
                    text: actionRow.modelData.shortcut || qsTranslate("Spectrum", "Not assigned")
                    elide: Text.ElideRight
                    color: extras.theme.colors.muted
                    font { family: extras.theme.fontFamily; pixelSize: extras.theme.fontSize - 3 }
                }
            }
            KeyboardAction {
                anchors.fill: parent
                Accessible.name: actionRow.modelData.label
                onActivated: extras.chosen(actionRow.modelData.action)
            }
        }
    }
}
