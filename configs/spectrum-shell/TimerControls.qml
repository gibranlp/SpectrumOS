import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: timer
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(timer.theme.colors, "timer")
    required property var controller
    property bool stopwatch: false
    spacing: 16
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Repeater {
            model: [qsTranslate("Spectrum", "Countdown"), qsTranslate("Spectrum", "Stopwatch")]
            ShellButton {
                required property int index
                required property string modelData
                label: modelData
                fontFamily: timer.theme.fontFamily
                fontSize: timer.theme.fontSize
                backgroundColor: timer.stopwatch === (index === 1) ? timer.featureAccent : timer.theme.colors.surface_alt
                foregroundColor: timer.stopwatch === (index === 1) ? timer.theme.colors.background : timer.theme.colors.foreground
                onClicked: timer.stopwatch = index === 1
            }
        }
    }
    Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: timer.controller.format(timer.stopwatch ? timer.controller.stopwatchMs : Math.ceil(timer.controller.countdownMs / 1000) * 1000, timer.stopwatch)
        color: timer.featureAccent
        font { family: timer.theme.fontFamily; pixelSize: timer.stopwatch ? 58 : 72; bold: true }
        fontSizeMode: Text.Fit
        minimumPixelSize: 28
    }
    Text {
        Layout.fillWidth: true
        visible: !timer.stopwatch && timer.controller.countdownFinished
        horizontalAlignment: Text.AlignHCenter
        text: qsTranslate("Spectrum", "Time’s up!")
        color: timer.featureAccent
        font { family: timer.theme.fontFamily; pixelSize: timer.theme.fontSize + 3; bold: true }
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: !timer.stopwatch
        spacing: 16
        Repeater {
            model: [{label:qsTranslate("Spectrum", "Hours"), factor:3600, max:99},
                {label:qsTranslate("Spectrum", "Minutes"), factor:60, max:59},
                {label:qsTranslate("Spectrum", "Seconds"), factor:1, max:59}]
            ColumnLayout {
                required property var modelData
                Text {
                    text: parent.modelData.label
                    color: timer.theme.colors.muted
                    font { family: timer.theme.fontFamily; pixelSize: timer.theme.fontSize }
                }
                Controls.SpinBox {
                    id: duration
                    implicitWidth: 110
                    implicitHeight: 44
                    from: 0
                    to: parent.modelData.max
                    value: Math.floor(timer.controller.durationSeconds / parent.modelData.factor) % (parent.modelData.factor === 3600 ? 100 : 60)
                    enabled: !timer.controller.countdownRunning
                    editable: true
                    Accessible.name: parent.modelData.label
                    font { family: timer.theme.fontFamily; pixelSize: timer.theme.fontSize + 6; bold: true }
                    palette.base: timer.theme.colors.surface_alt
                    palette.button: timer.theme.colors.surface_alt
                    palette.text: timer.theme.colors.foreground
                    palette.buttonText: timer.theme.colors.foreground
                    palette.highlight: timer.featureAccent
                    palette.highlightedText: timer.theme.colors.background
                    background: Rectangle { radius: 6; color: timer.theme.colors.surface_alt; border.color: duration.activeFocus ? timer.featureAccent : timer.theme.colors.muted }
                    onValueModified: {
                        const factor = parent.modelData.factor;
                        const old = Math.floor(timer.controller.durationSeconds / factor) % (factor === 3600 ? 100 : 60);
                        timer.controller.setDuration(timer.controller.durationSeconds + (value - old) * factor);
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        ShellButton {
            readonly property bool running: timer.stopwatch ? timer.controller.stopwatchRunning : timer.controller.countdownRunning
            label: running ? qsTranslate("Spectrum", "Pause") : qsTranslate("Spectrum", "Start")
            enabled: timer.stopwatch || running || timer.controller.durationSeconds > 0
            fontFamily: timer.theme.fontFamily
            fontSize: timer.theme.fontSize + 2
            backgroundColor: timer.featureAccent
            foregroundColor: timer.theme.colors.background
            onClicked: {
                if (timer.stopwatch) {
                    if (running) timer.controller.pauseStopwatch(); else timer.controller.startStopwatch();
                } else {
                    if (running) timer.controller.pauseCountdown(); else timer.controller.startCountdown();
                }
            }
        }
        ShellButton {
            visible: timer.stopwatch
            label: qsTranslate("Spectrum", "Lap")
            enabled: timer.controller.stopwatchRunning
            fontFamily: timer.theme.fontFamily
            fontSize: timer.theme.fontSize + 2
            backgroundColor: timer.theme.colors.surface_alt
            foregroundColor: timer.theme.colors.foreground
            onClicked: timer.controller.lap()
        }
        ShellButton {
            label: qsTranslate("Spectrum", "Reset")
            fontFamily: timer.theme.fontFamily
            fontSize: timer.theme.fontSize + 2
            backgroundColor: timer.theme.colors.surface_alt
            foregroundColor: timer.theme.colors.foreground
            onClicked: { if (timer.stopwatch) timer.controller.resetStopwatch(); else timer.controller.resetCountdown(); }
        }
    }
    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: visible ? 160 : 0
        visible: timer.stopwatch && timer.controller.laps.length > 0
        clip: true
        model: timer.controller.laps.slice().reverse()
        spacing: 6
        delegate: Text {
            required property var modelData
            width: ListView.view.width
            text: qsTranslate("Spectrum", "Lap") + " " + modelData.number + "    +" + timer.controller.format(modelData.split, true) + "    " + timer.controller.format(modelData.total, true)
            color: timer.theme.colors.foreground
            font { family: timer.theme.fontFamily; pixelSize: timer.theme.fontSize }
            horizontalAlignment: Text.AlignHCenter
        }
        Controls.ScrollBar.vertical: ThinScrollBar { thumbColor: timer.theme.colors.muted }
    }
}
