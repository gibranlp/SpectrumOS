pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "ShellPalette.js" as ShellPalette

PanelWindow {
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-screenshotpanel"
    id: panel
    required property var targetScreen
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(panel.theme.colors, "screenshot")
    readonly property rect panelGeometry: Qt.rect(card.x, card.y, card.width, card.height)
    property int topInset: 34
    property int leftInset: 0
    readonly property bool leftBar: theme.barPosition === "left"
    property bool expanded: false
    property bool annotate: false
    property string pendingMode: ""
    signal captureRequested(string mode)

    screen: targetScreen
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: panel; enabled: expanded }

    function select(mode): void {
        pendingMode = annotate || mode === "area-text" || mode === "area-qr" ? mode : "quick-" + mode;
        expanded = false;
        captureDelay.restart();
    }

    onExpandedChanged: {
        if (expanded) {
            captureDelay.stop();
        }
    }

    Timer {
        id: captureDelay
        interval: 370
        onTriggered: panel.captureRequested(panel.pendingMode)
    }

    MouseArea {
        anchors.fill: parent
        onClicked: panel.expanded = false
    }

    DockedSurface {
        dockTheme: panel.theme
        dockMonitor: panel.screen ? panel.screen.name : ""
        id: card
        transform: ShellMotion {
            id: motion
            surface: card
            animationsEnabled: panel.theme.animationsEnabled !== false
            bounceEnabled: panel.theme.widgetBounceEnabled !== false
            expanded: panel.expanded
            edge: "top"
            viewportWidth: panel.screen ? panel.screen.width : 0
            viewportHeight: panel.screen ? panel.screen.height : 0
        }
        undockedWidth: 460
        undockedHeight: body.implicitHeight + 40
        radius: 28
        color: panel.theme.colors.surface
        focus: panel.visible
        Keys.onEscapePressed: panel.expanded = false

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: 20
            spacing: 9

            Text {
                text: qsTranslate("Spectrum", "SCREENSHOT")
                color: panel.featureAccent
                font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize + 2; bold: true }
            }
            ShellButton {
                Layout.fillWidth: true
                label: panel.annotate ? qsTranslate("Spectrum", "Annotations · On") : qsTranslate("Spectrum", "Annotations · Off")
                fontFamily: panel.theme.fontFamily
                fontSize: panel.theme.fontSize
                backgroundColor: panel.annotate ? panel.featureAccent : panel.theme.colors.surface_alt
                foregroundColor: panel.annotate ? panel.theme.colors.background : panel.theme.colors.foreground
                onClicked: panel.annotate = !panel.annotate
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                uniformCellWidths: true
                rowSpacing: 8
                columnSpacing: 8
                Repeater {
                    model: [
                        { label: qsTranslate("Spectrum", "Capture area"), mode: "area" },
                        { label: qsTranslate("Spectrum", "Capture window"), mode: "window" },
                        { label: qsTranslate("Spectrum", "Capture monitor"), mode: "monitor" },
                        { label: qsTranslate("Spectrum", "Capture full screen"), mode: "full" },
                        { label: qsTranslate("Spectrum", "Capture after 5 seconds"), mode: "delay" },
                        { label: qsTranslate("Spectrum", "Copy text from area"), mode: "area-text" },
                        { label: qsTranslate("Spectrum", "Scan QR code"), mode: "area-qr" }
                    ]
                    ShellButton {
                        required property var modelData
                        objectName: "screenshot-" + modelData.mode
                        Layout.fillWidth: true
                        Layout.columnSpan: modelData.mode === "delay" ? 2 : 1
                        Layout.preferredHeight: 56
                        wrapLabel: true
                        label: modelData.label
                        fontFamily: panel.theme.fontFamily
                        fontSize: panel.theme.fontSize
                        backgroundColor: panel.theme.colors.surface_alt
                        foregroundColor: panel.theme.colors.foreground
                        onClicked: panel.select(modelData.mode)
                    }
                }
            }
        }
    }

}
