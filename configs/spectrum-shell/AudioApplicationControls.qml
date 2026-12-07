import QtQuick
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: applications
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(applications.theme.colors, "audio")
    spacing: 8
    property bool choosingDevice: false
    Timer {
        interval: 2000
        repeat: true
        running: applications.visible && !applications.choosingDevice && !applications.theme.actionBusy
        onTriggered: applications.theme.refreshControls("audio")
    }
    Repeater {
        model: ["playback", "recording"]
        ColumnLayout {
            id: section
            required property string modelData
            readonly property bool playback: modelData === "playback"
            readonly property var streams: applications.theme.audioDevices[modelData] || []
            readonly property var devices: applications.theme.audioDevices[playback ? "sinks" : "sources"] || []
            Layout.fillWidth: true
            Text {
                text: section.playback ? qsTranslate("Spectrum", "Playback") : qsTranslate("Spectrum", "Recording")
                color: applications.featureAccent
                font { family: applications.theme.fontFamily; pixelSize: applications.theme.fontSize; bold: true }
            }
            Text {
                visible: !section.streams.length
                text: section.playback ? qsTranslate("Spectrum", "No apps playing audio") : qsTranslate("Spectrum", "No apps recording audio")
                color: applications.theme.colors.muted
                font { family: applications.theme.fontFamily; pixelSize: applications.theme.fontSize - 1 }
            }
            Repeater {
                model: section.streams
                ColumnLayout {
                    id: stream
                    required property var modelData
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: stream.modelData.label + (stream.modelData.media ? " · " + stream.modelData.media : "")
                        elide: Text.ElideRight
                        color: applications.theme.colors.foreground
                        font { family: applications.theme.fontFamily; pixelSize: applications.theme.fontSize - 1 }
                    }
                    ShellComboBox {
                        Layout.fillWidth: true
                        onDownChanged: applications.choosingDevice = down
                        model: section.devices
                        textRole: "label"
                        font.family: applications.theme.fontFamily
                        font.pixelSize: applications.theme.fontSize - 1
                        palette.button: applications.theme.colors.surface_alt
                        palette.base: applications.theme.colors.surface_alt
                        palette.text: applications.theme.colors.foreground
                        palette.buttonText: applications.theme.colors.foreground
                        palette.window: applications.theme.colors.surface_alt
                        palette.windowText: applications.theme.colors.foreground
                        palette.highlight: applications.featureAccent
                        palette.highlightedText: applications.theme.colors.background
                        currentIndex: section.devices.findIndex(device => device.id === stream.modelData.device_id)
                        enabled: !applications.theme.actionBusy && section.devices.length > 0
                        Accessible.name: stream.modelData.label + " " + (section.playback ? qsTranslate("Spectrum", "Output device") : qsTranslate("Spectrum", "Input device"))
                        onActivated: index => applications.theme.runAction([
                            applications.theme.backend("control-adapter"), "audio",
                            section.playback ? "playback-device" : "recording-device",
                            stream.modelData.id, section.devices[index].id])
                    }
                }
            }
        }
    }
}
