pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: controls
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(controls.theme.colors, "wallpapers")
    spacing: 8
    Text {
        text: qsTranslate("Spectrum", "SCREENSAVER")
        color: controls.featureAccent
        font { family: controls.theme.fontFamily; pixelSize: controls.theme.fontSize; bold: true }
    }
    ShellCheckBox {
        objectName: "screensaver-enabled"
        theme: controls.theme
        label: qsTranslate("Spectrum", "Start when idle")
        value: controls.theme.screensaverSettings.enabled
        enabled: !controls.theme.screensaverBusy
        onChangeRequested: value => controls.theme.configureScreensaver("enabled", value ? "on" : "off")
    }
    Flow {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: [
                { key: "matrix", name: qsTranslate("Spectrum", "Matrix") },
                { key: "terminal", name: qsTranslate("Spectrum", "Terminal") },
                { key: "igor", name: qsTranslate("Spectrum", "Igor Portrait") },
                { key: "questline", name: qsTranslate("Spectrum", "Questline Atlas") }
            ]
            ShellButton {
                required property var modelData
                objectName: "screensaver-effect-" + modelData.key
                readonly property bool selected: (controls.theme.screensaverSettings.effect || "matrix") === modelData.key
                label: modelData.name
                enabled: !controls.theme.screensaverBusy
                fontFamily: controls.theme.fontFamily
                fontSize: controls.theme.fontSize - 1
                backgroundColor: selected ? controls.featureAccent : controls.theme.colors.surface_alt
                foregroundColor: selected ? controls.theme.colors.background : controls.theme.colors.foreground
                onClicked: controls.theme.configureScreensaver("effect", modelData.key)
            }
        }
        ShellButton {
            objectName: "screensaver-preview"
            label: qsTranslate("Spectrum", "Preview")
            enabled: !controls.theme.screensaverBusy
            fontFamily: controls.theme.fontFamily
            fontSize: controls.theme.fontSize - 1
            backgroundColor: controls.theme.colors.surface_alt
            foregroundColor: controls.theme.colors.foreground
            onClicked: controls.theme.previewScreensaver()
        }
    }
    Text {
        text: qsTranslate("Spectrum", "Wait before starting")
        color: controls.theme.colors.muted
        font { family: controls.theme.fontFamily; pixelSize: controls.theme.fontSize - 1 }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: [60, 120, 180, 300, 480, 600, 900]
            ShellButton {
                required property int modelData
                objectName: "screensaver-timeout-" + modelData
                label: (modelData / 60) + qsTranslate("Spectrum", " min")
                enabled: !controls.theme.screensaverBusy
                fontFamily: controls.theme.fontFamily
                fontSize: controls.theme.fontSize - 1
                backgroundColor: controls.theme.screensaverSettings.timeout === modelData ? controls.featureAccent : controls.theme.colors.surface_alt
                foregroundColor: controls.theme.screensaverSettings.timeout === modelData ? controls.theme.colors.background : controls.theme.colors.foreground
                onClicked: controls.theme.configureScreensaver("timeout", modelData)
            }
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: qsTranslate("Spectrum", "Lock after screensaver starts")
        color: controls.theme.colors.muted
        font { family: controls.theme.fontFamily; pixelSize: controls.theme.fontSize - 2 }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: [0, 1, 2, 3, 5, 10, 15, 30]
            ShellButton {
                required property int modelData
                readonly property bool selected: (controls.theme.screensaverSettings.lock_minutes || 0) === modelData
                label: modelData === 0 ? qsTranslate("Spectrum", "Off") : modelData + qsTranslate("Spectrum", " min")
                enabled: controls.theme.screensaverSettings.enabled && !controls.theme.screensaverBusy
                fontFamily: controls.theme.fontFamily
                fontSize: controls.theme.fontSize - 1
                backgroundColor: selected ? controls.featureAccent : controls.theme.colors.surface_alt
                foregroundColor: selected ? controls.theme.colors.background : controls.theme.colors.foreground
                onClicked: controls.theme.configureScreensaver("lock_minutes", modelData)
            }
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        visible: controls.theme.screensaverError.length > 0
        text: controls.theme.screensaverError
        color: controls.theme.colors.error || controls.theme.colors.foreground
        font { family: controls.theme.fontFamily; pixelSize: controls.theme.fontSize - 1 }
    }
}
