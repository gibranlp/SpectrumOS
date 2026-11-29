pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls

ColumnLayout {
    id: widget
    required property var theme
    required property string backendDir
    property bool active: false
    property var state: ({})
    property bool loaded: false
    property alias error: backend.error
    property alias busy: backend.busy
    spacing: 12
    function load(): void { backend.call("status", {}); }
    function save(): void {
        backend.call("save", {enabled:enabledChoice.value, scheduled:scheduleChoice.value,
            start:startTime.text, end:endTime.text, temperature:Math.round(warmth.value)});
    }
    onActiveChanged: if (active) load()
    Component.onCompleted: if (active) load()
    BackendRequest {
        id: backend
        executable: widget.backendDir + "/night-color-adapter"
        onCompleted: result => {
            widget.state = result;
            const settings = result.settings;
            enabledChoice.value = settings.enabled;
            scheduleChoice.value = settings.scheduled;
            startTime.text = settings.start;
            endTime.text = settings.end;
            warmth.value = settings.temperature;
            widget.loaded = true;
        }
    }
    component Label: Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: widget.theme.colors.foreground
        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
        textFormat: Text.PlainText
    }
    ShellCheckBox {
        id: enabledChoice
        objectName: "night-color-enabled"
        theme: widget.theme
        label: qsTranslate("Spectrum", "Enable Night Color")
        enabled: widget.loaded && !backend.busy
        onChangeRequested: newValue => value = newValue
    }
    ShellCheckBox {
        id: scheduleChoice
        objectName: "night-color-scheduled"
        theme: widget.theme
        label: qsTranslate("Spectrum", "Use a daily schedule")
        enabled: widget.loaded && !backend.busy
        onChangeRequested: newValue => value = newValue
    }
    Label { text: qsTranslate("Spectrum", "Local time · 24-hour format. Turn off scheduling for warmth all day."); color: widget.theme.colors.muted }
    RowLayout {
        Layout.fillWidth: true
        Label { text: qsTranslate("Spectrum", "Start") }
        Controls.TextField {
            id: startTime
            objectName: "night-color-start"
            Layout.preferredWidth: 100
            placeholderText: "20:00"
            maximumLength: 5
            enabled: scheduleChoice.checked && !backend.busy
            Accessible.name: qsTranslate("Spectrum", "Night Color start time")
            color: widget.theme.colors.foreground
            selectionColor: widget.theme.colors.accent
            selectedTextColor: widget.theme.colors.background
            placeholderTextColor: widget.theme.colors.muted
            font { family:widget.theme.fontFamily; pixelSize:widget.theme.fontSize }
            background: Rectangle { radius: 8; color: widget.theme.colors.background }
        }
        Label { text: qsTranslate("Spectrum", "End") }
        Controls.TextField {
            id: endTime
            objectName: "night-color-end"
            Layout.preferredWidth: 100
            placeholderText: "07:00"
            maximumLength: 5
            enabled: scheduleChoice.checked && !backend.busy
            Accessible.name: qsTranslate("Spectrum", "Night Color end time")
            color: widget.theme.colors.foreground
            selectionColor: widget.theme.colors.accent
            selectedTextColor: widget.theme.colors.background
            placeholderTextColor: widget.theme.colors.muted
            font { family:widget.theme.fontFamily; pixelSize:widget.theme.fontSize }
            background: Rectangle { radius: 8; color: widget.theme.colors.background }
        }
    }
    Label { text: qsTranslate("Spectrum", "Color temperature") + " · " + Math.round(warmth.value) + " K" }
    Controls.Slider {
        id: warmth
        objectName: "night-color-temperature"
        Layout.fillWidth: true
        from: 2500
        to: 6500
        stepSize: 100
        value: 4500
        enabled: widget.loaded && !backend.busy
        Accessible.name: qsTranslate("Spectrum", "Color temperature")
        background: Rectangle {
            x: warmth.leftPadding
            y: warmth.topPadding + (warmth.availableHeight - height) / 2
            width: warmth.availableWidth
            implicitHeight: 6
            height: implicitHeight
            radius: 3
            color: widget.theme.colors.surface_alt
            Rectangle {
                width: warmth.visualPosition * parent.width
                height: parent.height
                radius: parent.radius
                color: widget.theme.colors.accent
            }
        }
        handle: Rectangle {
            x: warmth.leftPadding + warmth.visualPosition * (warmth.availableWidth - width)
            y: warmth.topPadding + (warmth.availableHeight - height) / 2
            implicitWidth: 18
            implicitHeight: 18
            radius: 9
            color: widget.theme.colors.accent
            border.width: warmth.activeFocus ? 2 : 0
            border.color: widget.theme.colors.foreground
        }
    }
    Label { text: qsTranslate("Spectrum", "Lower values are warmer. Changes apply to all displays after Apply."); color: widget.theme.colors.muted }
    Label {
        objectName: "night-color-status"
        text: !widget.loaded ? qsTranslate("Spectrum", "Loading…") : !widget.state.available ? qsTranslate("Spectrum", "hyprsunset is not installed.")
            : widget.state.settings.enabled && !widget.state.running ? qsTranslate("Spectrum", "Night Color is enabled but its service is not running.")
            : !widget.state.running ? qsTranslate("Spectrum", "Night Color is off.")
            : widget.state.scheduled_active ? qsTranslate("Spectrum", "Warm colors are scheduled now.") : qsTranslate("Spectrum", "Normal colors until the next scheduled start.")
    }
    Label { visible: backend.error.length > 0; text: backend.error; color: widget.theme.colors.error || widget.theme.colors.foreground }
    ShellButton {
        objectName: "night-color-apply"
        label: backend.busy ? qsTranslate("Spectrum", "Applying…") : qsTranslate("Spectrum", "Apply")
        enabled: widget.loaded && !backend.busy
        fontFamily: widget.theme.fontFamily
        fontSize: widget.theme.fontSize
        backgroundColor: widget.theme.colors.accent
        foregroundColor: widget.theme.colors.background
        onClicked: widget.save()
    }
    Item { Layout.fillHeight: true }
}
