pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

ThinScrollView {
    thumbColor: widget.theme.colors.muted
    id: widget
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(widget.theme.colors, "breaks")
    required property var manager
    contentWidth: availableWidth
    clip: true
    ColumnLayout {
        width: widget.availableWidth
        spacing: 10
        Text {
            Layout.fillWidth: true
            text: widget.manager.status
            color: widget.featureAccent
            wrapMode: Text.WordWrap
            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 2; bold:true }
        }
        ShellButton {
            Layout.fillWidth: true
            label: widget.manager.settings.enabled ? qsTranslate("Spectrum", "Turn reminders off") : qsTranslate("Spectrum", "Enable break reminders")
            enabled: widget.manager.ready && !widget.manager.busy
            fontFamily: widget.theme.fontFamily
            fontSize: widget.theme.fontSize
            backgroundColor: widget.featureAccent
            foregroundColor: widget.theme.colors.background
            onClicked: widget.manager.configure({enabled: !widget.manager.settings.enabled})
        }
        Repeater {
            model: [{key:"eye_minutes", label:qsTranslate("Spectrum", "Rest your eyes"), elapsed:widget.manager.eyeElapsed},
                    {key:"movement_minutes", label:qsTranslate("Spectrum", "Move and change position"), elapsed:widget.manager.movementElapsed}]
            ColumnLayout {
                id: reminder
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth:true
                    text: reminder.modelData.label
                    color: widget.theme.colors.foreground
                    wrapMode: Text.WordWrap
                    font { family:widget.theme.fontFamily; pixelSize:widget.theme.fontSize; bold:true }
                }
                Text {
                    Layout.fillWidth: true
                    visible: widget.manager.settings.enabled
                    text: widget.manager.minutesLeft(reminder.modelData.elapsed, widget.manager.settings[reminder.modelData.key]) + qsTranslate("Spectrum", " remaining")
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 14; bold: true }
                }
                Flow {
                    Layout.fillWidth:true
                    spacing:6
                    Repeater {
                        model: reminder.modelData.key === "eye_minutes" ? [15,20,30] : [30,50,60]
                        ShellButton {
                            required property int modelData
                            label: modelData + qsTranslate("Spectrum", " min")
                            enabled: widget.manager.ready && !widget.manager.busy
                            fontFamily:widget.theme.fontFamily
                            fontSize:widget.theme.fontSize
                            backgroundColor: widget.manager.settings[reminder.modelData.key] === modelData ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: widget.manager.settings[reminder.modelData.key] === modelData ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: { const change = {}; change[reminder.modelData.key] = modelData; widget.manager.configure(change); }
                        }
                    }
                }
            }
        }
        ShellButton {
            Layout.fillWidth: true
            label: widget.manager.settings.enforce_breaks ? qsTranslate("Spectrum", "Enforced breaks: on") : qsTranslate("Spectrum", "Enforced breaks: off")
            enabled: widget.manager.ready && !widget.manager.busy && !widget.manager.breakActive
            fontFamily: widget.theme.fontFamily
            fontSize: widget.theme.fontSize
            backgroundColor: widget.manager.settings.enforce_breaks ? widget.featureAccent : widget.theme.colors.surface_alt
            foregroundColor: widget.manager.settings.enforce_breaks ? widget.theme.colors.background : widget.theme.colors.foreground
            onClicked: widget.manager.configure({enforce_breaks: !widget.manager.settings.enforce_breaks})
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [5, 10, 30]
                ShellButton {
                    required property int modelData
                    label: qsTranslate("Spectrum", "Snooze") + " " + modelData + " min"
                    enabled: widget.manager.settings.enabled && !widget.manager.breakActive && widget.manager.snoozeCount < 2
                    fontFamily: widget.theme.fontFamily
                    fontSize: widget.theme.fontSize
                    backgroundColor: widget.theme.colors.surface_alt
                    foregroundColor: widget.theme.colors.foreground
                    onClicked: widget.manager.snooze(modelData)
                }
            }
        }
        Text {
            Layout.fillWidth: true
            visible: widget.manager.settings.enforce_breaks === true
            text: qsTranslate("Spectrum", "Blocks input for 3 minutes.\n10-second warning. Snooze twice.")
            color: widget.theme.colors.muted
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font { family: widget.theme.fontFamily; pixelSize: Math.max(10, widget.theme.fontSize - 2) }
        }
        Text {
            Layout.fillWidth: true
            visible: !!widget.manager.error
            text: qsTranslate("Spectrum", widget.manager.error || "")
            color: widget.theme.colors.error || "#f38ba8"
            wrapMode: Text.WordWrap
            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
        }
    }
}
