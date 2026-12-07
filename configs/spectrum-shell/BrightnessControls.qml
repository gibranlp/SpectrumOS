pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: content
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(content.theme.colors, "brightness")
    spacing: 5
    Text {
        Layout.fillWidth: true
        visible: !!content.theme.brightnessActionError
        text: qsTranslate("Spectrum", content.theme.brightnessActionError) || ""
        wrapMode: Text.Wrap
        color: content.theme.colors.muted
        font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 1 }
    }
    Repeater {
        model: content.theme.brightness.devices || []
        ColumnLayout {
            id: deviceRow
            required property var modelData
            Layout.fillWidth: true
            RowLayout {
                Layout.fillWidth: true
                Text {
                    objectName: "brightness-device-" + deviceRow.modelData.id
                    Layout.fillWidth: true
                    text: deviceRow.modelData.name
                    elide: Text.ElideRight
                    color: content.theme.colors.foreground
                    font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize }
                }
                Text {
                    objectName: "brightness-value-" + deviceRow.modelData.id
                    text: deviceRow.modelData.available ? deviceRow.modelData.percent + "%" : qsTranslate("Spectrum", "Unavailable")
                    color: content.featureAccent
                    font { family: content.theme.fontFamily; pixelSize: deviceRow.modelData.available ? content.theme.fontSize + 14 : content.theme.fontSize; bold: true }
                }
                Repeater {
                    model: ["down", "up"]
                    ShellButton {
                        required property string modelData
                        objectName: "brightness-" + modelData + "-" + deviceRow.modelData.id
                        label: modelData === "up" ? "+" : "−"
                        enabled: deviceRow.modelData.available && !content.theme.brightnessBusy
                        fontFamily: content.theme.fontFamily
                        fontSize: content.theme.fontSize + 2
                        backgroundColor: content.theme.colors.surface_alt
                        foregroundColor: content.theme.colors.foreground
                        onClicked: content.theme.changeBrightness(modelData, deviceRow.modelData.id)
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                visible: !!deviceRow.modelData.error
                text: qsTranslate("Spectrum", deviceRow.modelData.error) || ""
                wrapMode: Text.Wrap
                color: content.theme.colors.muted
                font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 1 }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: !!content.theme.brightness.error
        text: qsTranslate("Spectrum", content.theme.brightness.error) || ""
        wrapMode: Text.Wrap
        color: content.theme.colors.muted
        font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 1 }
    }
}
