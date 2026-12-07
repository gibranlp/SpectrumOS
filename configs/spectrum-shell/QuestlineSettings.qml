import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

ThinScrollView {
    thumbColor: settings.theme.colors.muted
    id: settings
    required property var theme
    required property var snapshot
    palette.base: theme.colors.surface_alt
    palette.button: theme.colors.surface_alt
    palette.window: theme.colors.surface
    palette.text: theme.colors.foreground
    palette.buttonText: theme.colors.foreground
    palette.windowText: theme.colors.foreground
    palette.highlight: theme.colors.accent
    palette.highlightedText: theme.colors.background
    palette.mid: theme.colors.muted
    palette.light: theme.colors.surface_alt
    palette.dark: theme.colors.surface
    font.family: theme.fontFamily
    font.pixelSize: theme.fontSize
    property bool busy: false
    property var values: ({})
    property var savedValues: ({})
    property bool dirty: false
    property string profileKey: ""
    property string draftProfileKey: ""
    onProfileKeyChanged: reset()
    signal saveRequested(var payload)
    function reset(): void {
        savedValues = Object.assign({}, snapshot || {});
        values = Object.assign({}, savedValues);
        dirty = false;
        draftProfileKey = profileKey;
    }
    function setValue(key, value): void {
        values = Object.assign({}, values, {[key]: value});
        dirty = true;
    }
    Component.onCompleted: reset()
    onSnapshotChanged: if (!dirty) reset()
    contentWidth: availableWidth
    clip: true
    ColumnLayout {
        width: settings.availableWidth
        spacing: 12
        Text {
            text: qsTranslate("Spectrum", "Oath calendar")
            color: settings.theme.colors.foreground
            font { family: settings.theme.fontFamily; pixelSize: settings.theme.fontSize + 3; bold: true }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
                Controls.CheckBox {
                    required property string modelData
                    required property int index
                    text: qsTranslate("Spectrum", modelData)
                    checked: !!((settings.values.streak_workday_mask || 0) & (1 << index))
                    palette.windowText: settings.theme.colors.foreground
                    enabled: !settings.busy
                    onToggled: settings.setValue("streak_workday_mask", checked ? (settings.values.streak_workday_mask | (1 << index)) : (settings.values.streak_workday_mask & ~(1 << index)))
                }
            }
        }
        Repeater {
            model: [
                {key:"streak_active_from", label:qsTranslate("Spectrum", "Streak start hour"), min:0, max:23},
                {key:"streak_active_to", label:qsTranslate("Spectrum", "Streak end hour"), min:0, max:24}
            ]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: modelData.label; color: settings.theme.colors.foreground }
                Controls.SpinBox {
                    id: numberField
                    background: Rectangle {
                        implicitWidth: 140
                        implicitHeight: 36
                        radius: 6
                        color: settings.theme.colors.surface_alt
                        border.width: numberField.activeFocus ? 2 : 1
                        border.color: numberField.activeFocus ? settings.theme.colors.accent : settings.theme.colors.muted
                        opacity: numberField.enabled ? 1 : 0.5
                    }
                    from: modelData.min; to: modelData.max
                    value: settings.values[modelData.key] || 0
                    enabled: !settings.busy
                    onValueModified: settings.setValue(modelData.key, value)
                }
            }
        }
        Text { text: qsTranslate("Spectrum", "Show quests up to"); color: settings.theme.colors.foreground }
        FocusChoice {
            Layout.fillWidth: true
            theme: settings.theme
            translateModel: true
            model: ["Today", "Tomorrow", "1 week", "15 days", "1 month", "6 months", "1 year", "All"]
            readonly property var horizons: [0,1,7,15,30,180,365,-1]
            currentIndex: Math.max(0, horizons.indexOf(settings.values.quest_visibility_horizon_days))
            enabled: !settings.busy
            onActivated: settings.setValue("quest_visibility_horizon_days", horizons[currentIndex])
        }
        Text {
            text: qsTranslate("Spectrum", "Hydration configuration")
            color: settings.theme.colors.foreground
            font { family: settings.theme.fontFamily; pixelSize: settings.theme.fontSize + 3; bold: true }
        }
        Controls.CheckBox {
            text: qsTranslate("Spectrum", "Enable hydration reminders")
            palette.windowText: settings.theme.colors.foreground
            checked: settings.values.hydration_enabled === true
            enabled: !settings.busy
            onToggled: settings.setValue("hydration_enabled", checked)
        }
        Repeater {
            model: [
                {key:"hydration_target", label:qsTranslate("Spectrum", "Daily target (glasses)"), min:1, max:100},
                {key:"hydration_interval_mins", label:qsTranslate("Spectrum", "Reminder interval (minutes)"), min:1, max:1440},
                {key:"hydration_active_from", label:qsTranslate("Spectrum", "Hydration start hour"), min:0, max:23},
                {key:"hydration_active_to", label:qsTranslate("Spectrum", "Hydration end hour"), min:0, max:24}
            ]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: modelData.label; color: settings.theme.colors.foreground }
                Controls.SpinBox {
                    id: hydrationNumberField
                    background: Rectangle {
                        implicitWidth: 140
                        implicitHeight: 36
                        radius: 6
                        color: settings.theme.colors.surface_alt
                        border.width: hydrationNumberField.activeFocus ? 2 : 1
                        border.color: hydrationNumberField.activeFocus ? settings.theme.colors.accent : settings.theme.colors.muted
                        opacity: hydrationNumberField.enabled ? 1 : 0.5
                    }
                    from: modelData.min; to: modelData.max
                    value: settings.values[modelData.key] || 0
                    enabled: !settings.busy
                    onValueModified: settings.setValue(modelData.key, value)
                }
            }
        }
        Controls.CheckBox {
            text: qsTranslate("Spectrum", "Pause hydration reminders during focus")
            palette.windowText: settings.theme.colors.foreground
            checked: settings.values.hydration_pause_focus === true
            enabled: !settings.busy
            onToggled: settings.setValue("hydration_pause_focus", checked)
        }
        Text {
            Layout.fillWidth: true
            text: qsTranslate("Spectrum", "Hours use the 24-hour clock. Equal start and end hours mean all day. Select at least one Oath weekday.")
            wrapMode: Text.Wrap
            color: settings.theme.colors.muted
        }
        RowLayout {
            ShellButton {
                objectName: "questline-settings-save"
                label: qsTranslate("Spectrum", "Save settings")
                enabled: settings.dirty && !settings.busy && settings.values.streak_workday_mask > 0 && settings.profileKey === settings.draftProfileKey
                fontFamily: settings.theme.fontFamily; fontSize: settings.theme.fontSize
                backgroundColor: settings.theme.colors.accent; foregroundColor: settings.theme.colors.background
                onClicked: { settings.saveRequested({action:"configure_settings", settings:settings.values, expected_settings:settings.savedValues}); }
            }
            ShellButton {
                label: qsTranslate("Spectrum", "Reset changes")
                enabled: settings.dirty && !settings.busy
                fontFamily: settings.theme.fontFamily; fontSize: settings.theme.fontSize
                onClicked: settings.reset()
            }
        }
    }
}
