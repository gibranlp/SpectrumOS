pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: widget
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(widget.theme.colors, "night-color")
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
    RowLayout {
        Layout.fillWidth: true
        ShellCheckBox {
            id: enabledChoice
            objectName: "night-color-enabled"
            Layout.fillWidth: true
            theme: widget.theme
            label: qsTranslate("Spectrum", "Night Color")
            enabled: widget.loaded && !backend.busy
            onChangeRequested: newValue => value = newValue
        }
        ShellCheckBox {
            id: scheduleChoice
            objectName: "night-color-scheduled"
            Layout.fillWidth: true
            theme: widget.theme
            label: qsTranslate("Spectrum", "Schedule")
            enabled: widget.loaded && !backend.busy
            onChangeRequested: newValue => value = newValue
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            Label { text: qsTranslate("Spectrum", "Start"); color: widget.theme.colors.muted }
            Controls.TextField {
                id: startTime
                objectName: "night-color-start"
                placeholderText: "20:00"
                Accessible.name: qsTranslate("Spectrum", "Night Color start time")

                Layout.fillWidth: true
                Layout.preferredHeight: 68
                maximumLength: 5
                enabled: scheduleChoice.value && !backend.busy
                horizontalAlignment: TextInput.AlignHCenter
                color: widget.featureAccent
                selectionColor: widget.featureAccent
                selectedTextColor: widget.theme.colors.background
                font { family: widget.theme.fontFamily; pixelSize: 38; weight: Font.DemiBold }
                background: Rectangle {
                    radius: 12
                    color: widget.theme.colors.surface_alt
                    border.width: parent.activeFocus ? 1 : 0
                    border.color: widget.featureAccent
                }
            }
        }
        Label { Layout.fillWidth: false; text: "→"; color: widget.theme.colors.muted; font.pixelSize: 24 }
        ColumnLayout {
            Layout.fillWidth: true
            Label { text: qsTranslate("Spectrum", "End"); color: widget.theme.colors.muted }
            Controls.TextField {
                id: endTime
                objectName: "night-color-end"
                placeholderText: "07:00"
                Accessible.name: qsTranslate("Spectrum", "Night Color end time")

                Layout.fillWidth: true
                Layout.preferredHeight: 68
                maximumLength: 5
                enabled: scheduleChoice.value && !backend.busy
                horizontalAlignment: TextInput.AlignHCenter
                color: widget.featureAccent
                selectionColor: widget.featureAccent
                selectedTextColor: widget.theme.colors.background
                font { family: widget.theme.fontFamily; pixelSize: 38; weight: Font.DemiBold }
                background: Rectangle {
                    radius: 12
                    color: widget.theme.colors.surface_alt
                    border.width: parent.activeFocus ? 1 : 0
                    border.color: widget.featureAccent
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: false; text: "󰖔"; color: widget.featureAccent; font.pixelSize: 38 }
        Label { text: Math.round(warmth.value) + " K"; color: widget.featureAccent; font.pixelSize: 32; font.weight: Font.DemiBold }
        Label { Layout.fillWidth: false; text: qsTranslate("Spectrum", "Color temperature"); color: widget.theme.colors.muted }
    }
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
                color: widget.featureAccent
            }
        }
        handle: Rectangle {
            x: warmth.leftPadding + warmth.visualPosition * (warmth.availableWidth - width)
            y: warmth.topPadding + (warmth.availableHeight - height) / 2
            implicitWidth: 18
            implicitHeight: 18
            radius: 9
            color: widget.featureAccent
            border.width: warmth.activeFocus ? 2 : 0
            border.color: widget.theme.colors.foreground
        }
    }

    Label {
        objectName: "night-color-status"
        text: !widget.loaded ? qsTranslate("Spectrum", "Loading…") : !widget.state.available ? qsTranslate("Spectrum", "hyprsunset is not installed.")
        : widget.state.settings.enabled && !widget.state.running ? qsTranslate("Spectrum", "Night Color is enabled but its service is not running.")
            : !widget.state.settings.enabled ? qsTranslate("Spectrum", "Off")
            : widget.state.scheduled_active ? qsTranslate("Spectrum", "Active") : qsTranslate("Spectrum", "Normal colors until the next scheduled start.")
    }
    Label { visible: backend.error.length > 0; text: backend.error; color: widget.theme.colors.error || widget.theme.colors.foreground }
    ShellButton {
        Layout.fillWidth: true
        objectName: "night-color-apply"
        label: backend.busy ? qsTranslate("Spectrum", "Applying…") : qsTranslate("Spectrum", "Apply")
        enabled: widget.loaded && !backend.busy
        fontFamily: widget.theme.fontFamily
        fontSize: widget.theme.fontSize
        backgroundColor: widget.featureAccent
        foregroundColor: widget.theme.colors.background
        onClicked: widget.save()
    }

}
