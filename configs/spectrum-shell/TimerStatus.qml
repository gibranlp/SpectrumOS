pragma ComponentBehavior: Bound
import QtQuick
import "ShellPalette.js" as ShellPalette

Row {
    id: status
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(status.theme.colors, "timer")
    required property var controller
    property string profile: "standard"
    property string barPosition: "top"
    property bool gaming: false
    property bool widgetOpen: false
    property bool corner: false
    readonly property bool cornerPlacement: gaming || ["minimal", "multimedia", "gaming"].includes(profile) || ["left", "right"].includes(barPosition)
    readonly property bool countdownActive: controller.countdownRunning || (!controller.countdownFinished && controller.remainingMs > 0 && controller.remainingMs < controller.durationSeconds * 1000)
    readonly property bool stopwatchActive: controller.stopwatchRunning || controller.stopwatchSavedMs > 0
    readonly property bool active: !widgetOpen && (countdownActive || stopwatchActive)
    signal openRequested(bool stopwatch)
    visible: active && corner === cornerPlacement
    spacing: 6

    function timeText(milliseconds): string {
        return controller.format(milliseconds, false).replace(/^00:/, "");
    }

    Rectangle {
        objectName: "timer-countdown-status"
        visible: status.countdownActive
        width: countdownText.implicitWidth + 12
        height: 28
        radius: 8
        color: "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: qsTranslate("Spectrum", "Timer") + " " + countdownText.text
        Accessible.onPressAction: status.openRequested(false)
        Text {
            id: countdownText
            anchors.centerIn: parent
            text: "󱎫 " + status.timeText(Math.ceil(status.controller.countdownMs / 1000) * 1000)
            color: status.controller.countdownRunning ? status.featureAccent : status.theme.colors.muted
            font { family: status.theme.fontFamily; pixelSize: status.theme.fontSize; bold: true }
        }
        KeyboardAction { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onActivated: status.openRequested(false) }
    }
    Rectangle {
        objectName: "timer-stopwatch-status"
        visible: status.stopwatchActive
        width: stopwatchText.implicitWidth + 12
        height: 28
        radius: 8
        color: "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: qsTranslate("Spectrum", "Stopwatch") + " " + stopwatchText.text
        Accessible.onPressAction: status.openRequested(true)
        Text {
            id: stopwatchText
            anchors.centerIn: parent
            text: "󰔟 " + status.timeText(Math.floor(status.controller.stopwatchMs / 1000) * 1000)
            color: status.controller.stopwatchRunning ? status.featureAccent : status.theme.colors.muted
            font { family: status.theme.fontFamily; pixelSize: status.theme.fontSize; bold: true }
        }
        KeyboardAction { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onActivated: status.openRequested(true) }
    }
}
