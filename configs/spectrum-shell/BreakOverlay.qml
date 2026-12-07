pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "ShellPalette.js" as ShellPalette

Item {
    id: overlay
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(overlay.theme.colors, "breaks")
    required property var manager
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: breakWindow
            required property var modelData
            screen: modelData
            visible: overlay.manager.inputBlocked
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: overlay.theme.colors.background
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "spectrum-enforced-break"
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            ShortcutInhibitor { window: breakWindow; enabled: breakWindow.visible }
            IdleInhibitor { window: breakWindow; enabled: breakWindow.visible }
            FocusScope {
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => event.accepted = true
                Keys.onReleased: event => event.accepted = true
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    cursorShape: Qt.BlankCursor
                    onWheel: wheel => wheel.accepted = true
                }
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 20
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTranslate("Spectrum", "Time for a break")
                        color: overlay.theme.colors.foreground
                        font { family: overlay.theme.fontFamily; pixelSize: 30; bold: true }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(Math.floor(overlay.manager.remaining / 60)).padStart(2, "0") + ":" + String(overlay.manager.remaining % 60).padStart(2, "0")
                        color: overlay.featureAccent
                        font { family: overlay.theme.fontFamily; pixelSize: 80; bold: true }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTranslate("Spectrum", "Rest your eyes, stretch and change position.")
                        color: overlay.theme.colors.muted
                        font { family: overlay.theme.fontFamily; pixelSize: 18 }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTranslate("Spectrum", "Mouse and keyboard return when the timer finishes.")
                        color: overlay.theme.colors.muted
                        font { family: overlay.theme.fontFamily; pixelSize: 16 }
                    }
                }
            }
        }
    }
}
