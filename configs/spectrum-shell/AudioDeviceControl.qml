import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: control
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(control.theme.colors, "audio")
    required property var device
    property bool output: true
    property var audioNode: (theme.audioNodes || []).find(node => node.name === device.name && !node.isStream && node.isSink === output && node.audio) || null
    readonly property bool volumeAvailable: !!(audioNode && audioNode.ready && audioNode.audio)
    property int previewPercent: -1
    property real previewBalance: NaN
    Timer { id: balanceReset; interval: 2500; onTriggered: control.previewBalance = NaN }
    readonly property bool dragging: slider.pressed || balanceSlider.pressed
    spacing: 3
    ShellButton {
        Layout.fillWidth: true
        label: (control.device[qsTranslate("Spectrum", "default")] ? "✓ " : "") + control.device.label
        fontFamily: control.theme.fontFamily
        fontSize: control.theme.fontSize - 1
        enabled: !control.theme.actionBusy
        backgroundColor: control.device["default"] ? control.featureAccent : control.theme.colors.surface_alt
        foregroundColor: control.device["default"] ? control.theme.colors.background : control.theme.colors.foreground
        onClicked: control.theme.runAction([control.theme.backend("control-adapter"), "audio", control.output ? "output" : "input", String(control.device.id)])
    }
    RowLayout {
        Layout.fillWidth: true
        ShellButton {
            objectName: "device-mute"
            label: control.device.muted ? "󰖁" : "󰕾"
            fontFamily: control.theme.fontFamily
            fontSize: control.theme.fontSize
            enabled: !control.theme.actionBusy
            backgroundColor: control.theme.colors.surface_alt
            foregroundColor: control.theme.colors.foreground
            onClicked: control.theme.runAction([control.theme.backend("control-adapter"), "audio", control.output ? "output-mute" : "input-mute", String(control.device.id)])
        }
        Controls.Slider {
            id: slider
            objectName: "device-volume"
            Layout.fillWidth: true
            implicitHeight: 30
            from: 0; to: 100; stepSize: 1
            enabled: !control.theme.actionBusy && typeof control.device.volume_percent === "number"
            Accessible.name: control.device.label + " volume"
            Binding { target: slider; property: "value"; value: control.volumeAvailable ? Math.round((control.audioNode.audio.volumes && control.audioNode.audio.volumes.length ? Math.max(...control.audioNode.audio.volumes) : control.audioNode.audio.volume) * 100) : control.previewPercent >= 0 ? control.previewPercent : control.device.volume_percent || 0; when: !slider.pressed && !control.theme.actionBusy && !control.theme.audioVolumeBusy; restoreMode: Binding.RestoreNone }
            onMoved: {
                control.previewPercent = Math.round(value);
                control.theme.setAudioVolume(control.output ? "sink" : "source", control.device.name, control.previewPercent);
            }
            background: Rectangle {
                x: slider.leftPadding; y: slider.topPadding + slider.availableHeight / 2 - 3
                width: slider.availableWidth; height: 6; radius: 3
                color: control.theme.colors.surface_alt
                Rectangle { width: parent.width * slider.visualPosition; height: parent.height; radius: 3; color: control.featureAccent }
            }
            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: slider.topPadding + slider.availableHeight / 2 - height / 2
                width: 14; height: 14; radius: 7
                color: slider.activeFocus ? control.theme.colors.foreground : control.featureAccent
            }
        }
        Text {
            objectName: "device-volume-label"
            text: typeof control.device.volume_percent === "number" ? Math.round(slider.value) + "%" : "—"
            color: control.featureAccent
            font { family: control.theme.fontFamily; pixelSize: control.theme.fontSize + 8; bold: true }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: control.device.balance_supported === true
        Text {
            text: qsTranslate("Spectrum", "Balance")
            color: control.theme.colors.muted
            font { family: control.theme.fontFamily; pixelSize: control.theme.fontSize - 2 }
        }
        Text { text: "L"; color: control.theme.colors.muted; font.pixelSize: control.theme.fontSize - 2 }
        Controls.Slider {
            id: balanceSlider
            objectName: "device-balance"
            Layout.fillWidth: true
            implicitHeight: 30
            from: -100; to: 100; stepSize: 1
            enabled: !control.theme.actionBusy
            Accessible.name: control.device.label + " " + qsTranslate("Spectrum", "Balance")
            Binding { target: balanceSlider; property: "value"; value: Number.isFinite(control.previewBalance) ? control.previewBalance : control.device.balance_percent || 0; when: !balanceSlider.pressed && !control.theme.audioVolumeBusy; restoreMode: Binding.RestoreNone }
            onMoved: {
                control.previewBalance = Math.round(value);
                balanceReset.restart();
                control.theme.setAudioBalance(control.output ? "sink" : "source", control.device.name, control.previewBalance);
            }
            background: Rectangle {
                x: balanceSlider.leftPadding; y: balanceSlider.topPadding + balanceSlider.availableHeight / 2 - 3
                width: balanceSlider.availableWidth; height: 6; radius: 3
                color: control.theme.colors.surface_alt
                Rectangle {
                    x: Math.min(parent.width / 2, parent.width * balanceSlider.visualPosition)
                    width: Math.abs(parent.width * (balanceSlider.visualPosition - 0.5)); height: parent.height; radius: 3
                    color: control.featureAccent
                }
                Rectangle { anchors.centerIn: parent; width: 2; height: 10; color: control.theme.colors.muted }
            }
            handle: Rectangle {
                x: balanceSlider.leftPadding + balanceSlider.visualPosition * (balanceSlider.availableWidth - width)
                y: balanceSlider.topPadding + balanceSlider.availableHeight / 2 - height / 2
                width: 14; height: 14; radius: 7
                color: balanceSlider.activeFocus ? control.theme.colors.foreground : control.featureAccent
            }
        }
        Text { text: "R"; color: control.theme.colors.muted; font.pixelSize: control.theme.fontSize - 2 }
        ShellButton {
            objectName: "device-balance-center"
            label: qsTranslate("Spectrum", "Center")
            fontFamily: control.theme.fontFamily
            fontSize: control.theme.fontSize - 2
            backgroundColor: control.theme.colors.surface_alt
            foregroundColor: control.theme.colors.foreground
            enabled: !control.theme.actionBusy
            onClicked: {
                control.previewBalance = 0;
                balanceReset.restart();
                control.theme.setAudioBalance(control.output ? "sink" : "source", control.device.name, 0);
            }
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        visible: control.device.balance_supported === false
        text: qsTranslate("Spectrum", "Left/right balance unavailable")
        color: control.theme.colors.muted
        font { family: control.theme.fontFamily; pixelSize: control.theme.fontSize - 2 }
    }

}
