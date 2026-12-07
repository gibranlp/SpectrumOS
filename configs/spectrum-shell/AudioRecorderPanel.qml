import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "ShellPalette.js" as ShellPalette

PanelWindow {
    id: panel
    required property var targetScreen
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(panel.theme.colors, "audioRecorder")
    readonly property rect panelGeometry: Qt.rect(card.x, card.y, card.width, card.height)
    required property string backendDir
    property int topInset: 8
    property int leftInset: 0
    property bool expanded: false
    property var state: ({ active: false, available: false, sources: [], sinks: [] })
    property string captureMode: "input"
    property string inputName: ""
    property string outputName: ""
    property string recordingFormat: "mp3"
    property int bitrate: 192
    property int sampleRate: 48000
    property int channels: 2
    property string actionError: ""
    readonly property bool busy: action.running || status.running
    readonly property bool inputSelected: captureMode === "input" || captureMode === "both"
    readonly property bool outputSelected: captureMode === "output" || captureMode === "both"
    readonly property var selectedInput: (state.sources || []).find(row => row.name === inputName) || null
    readonly property var selectedOutput: (state.sinks || []).find(row => row.name === outputName) || null
    readonly property bool canStart: !!state.available && !busy && !state.active &&
        (!inputSelected || !!selectedInput) && (!outputSelected || (!!selectedOutput && selectedOutput.recordable))
    signal recordingRefreshRequested()

    function refresh(): void { if (!status.running) status.running = true; }
    function runAction(args): void {
        if (busy) return;
        actionError = "";
        action.exec([backendDir + "/audio-recorder", ...args]);
    }
    function options(): var {
        return {mode: captureMode, input: inputName, output: outputName, format: recordingFormat,
            bitrate: bitrate, sample_rate: sampleRate, channels: channels};
    }
    function configure(key, value): void {
        const next = options();
        next[key] = value;
        if (next.format === "opus")
            next.sample_rate = 48000;
        runAction(["--configure", JSON.stringify(next)]);
    }
    function start(): void {
        runAction(["--start", JSON.stringify(options())]);
    }
    function duration(seconds): string {
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0");
    }
    onExpandedChanged: if (expanded) refresh()

    screen: targetScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-audiorecorderpanel"
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: panel; enabled: expanded }

    Process {
        id: status
        command: [panel.backendDir + "/audio-recorder", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const next = JSON.parse(text);
                    panel.state = next;
                    const settings = next.active && next.options ? next.options : next.preferences;
                    if (settings) {
                        panel.captureMode = settings.mode;
                        panel.inputName = settings.input;
                        panel.outputName = settings.output;
                        panel.recordingFormat = settings.format;
                        panel.bitrate = settings.bitrate;
                        panel.sampleRate = settings.sample_rate;
                        panel.channels = settings.channels;
                    }
                } catch (error) { panel.actionError = "Could not read audio recording settings"; }
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) panel.actionError = text.trim() }
    }
    Process {
        id: action
        stderr: StdioCollector { onStreamFinished: panel.actionError = text.trim() }
        onExited: (code) => {
            if (code !== 0 && !panel.actionError) panel.actionError = "Audio recording action failed";
            panel.refresh();
            panel.recordingRefreshRequested();
        }
    }
    Timer { interval: 2000; repeat: true; running: panel.expanded && !panel.busy; onTriggered: panel.refresh() }

    component Label: Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: panel.theme.colors.foreground
        font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize }
    }
    component Button: ShellButton {
        enabled: !panel.busy
        fontFamily: panel.theme.fontFamily
        fontSize: panel.theme.fontSize
        backgroundColor: panel.theme.colors.surface_alt
        foregroundColor: panel.theme.colors.foreground
    }
    component DeviceControls: ColumnLayout {
        required property var device
        required property string kind
        Layout.fillWidth: true
        spacing: 5
        Label {
            text: parent.device ? qsTranslate("Spectrum", "Device level · ") + parent.device.volume + "%" + (parent.device.muted ? qsTranslate("Spectrum", " · muted") : "") : qsTranslate("Spectrum", "Selected device is unavailable")
            color: panel.theme.colors.muted
            font.pixelSize: panel.theme.fontSize - 1
        }
        RowLayout {
            Layout.fillWidth: true
            Controls.Slider {
                id: level
                readonly property var controls: parent.parent
                Layout.fillWidth: true
                from: 0; to: 150; stepSize: 1
                enabled: !!controls.device && !panel.busy
                value: controls.device ? controls.device.volume : 0
                focusPolicy: Qt.StrongFocus
                palette.highlight: panel.featureAccent
                palette.button: panel.theme.colors.surface_alt
                function apply(): void {
                    if (controls.device) panel.runAction(["--device", controls.kind, controls.device.name, "volume", String(Math.round(value))]);
                }
                onPressedChanged: if (!pressed) apply()
                onMoved: if (!pressed) apply()
            }
            Button {
                readonly property var controls: parent.parent
                label: controls.device && controls.device.muted ? qsTranslate("Spectrum", "Unmute") : qsTranslate("Spectrum", "Mute")
                enabled: !!controls.device && !panel.busy
                onClicked: panel.runAction(["--device", controls.kind, controls.device.name, "mute", controls.device.muted ? "off" : "on"])
            }
        }
    }

    MouseArea { anchors.fill: parent; onClicked: panel.expanded = false }
    DockedSurface {
        dockTheme: panel.theme
        dockEnabled: false
        dockMonitor: panel.screen ? panel.screen.name : ""
        id: card
        transform: ShellMotion {
            id: motion
            surface: card
            animationsEnabled: panel.theme.animationsEnabled !== false
            bounceEnabled: panel.theme.widgetBounceEnabled !== false
            expanded: panel.expanded
            edge: "left"
            viewportWidth: panel.screen.width
            viewportHeight: panel.screen.height
        }
        undockedAttachLeft: true
        leftAttachmentWidth: panel.theme.barStyle === "islands" && panel.theme.barPosition === "left"
            ? Math.max(0, x - leftFrameThickness) : 0
        undockedWidth: Math.min(570, panel.width - panel.leftInset - rightInset - 24)
        undockedHeight: Math.min(840, panel.height - panel.topInset - Math.max(0, bottomInset - 8) - 24)
        undockedX: Math.max(leftFrameThickness, panel.leftInset)
        undockedY: panel.topInset + Math.max(0, (panel.height - panel.topInset - bottomInset - height) / 2)
        radius: 30
        color: panel.theme.colors.surface
        focus: panel.expanded
        Keys.onEscapePressed: panel.expanded = false
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors { fill: parent; margins: 24 }
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                Label { text: qsTranslate("Spectrum", "AUDIO RECORDER"); font.pixelSize: panel.theme.fontSize + 8; font.bold: true }
                Button { label: "✕"; enabled: true; onClicked: panel.expanded = false }
            }
            Label {
                visible: panel.state.active || panel.state.phase === "saved"
                font.pixelSize: panel.theme.fontSize + 10
                font.bold: true
                text: panel.state.active ? qsTranslate("Spectrum", "● Recording · ") + panel.duration(panel.state.elapsed || 0) : panel.state.phase === "saved" ? qsTranslate("Spectrum", "Saved · ") + panel.duration(panel.state.duration || 0) : qsTranslate("Spectrum", "Record an input, desktop output, or both.")
                color: panel.state.active ? panel.featureAccent : panel.theme.colors.muted
            }
            Label { visible: !!panel.actionError || !!panel.state.error || !!panel.state.device_error; text: qsTranslate("Spectrum", panel.actionError) || panel.state.error || panel.state.device_error || ""; color: panel.featureAccent; font.pixelSize: panel.theme.fontSize - 1 }
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: body.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                Controls.ScrollBar.vertical: ThinScrollBar { thumbColor: panel.theme.colors.muted }
                ColumnLayout {
                    id: body
                    width: parent.width
                    spacing: 9
                    Label { text: qsTranslate("Spectrum", "AUDIO SOURCE"); color: panel.featureAccent; font.bold: true }
                    RowLayout {
                        Layout.fillWidth: true
                        Repeater {
                            model: [{label: qsTranslate("Spectrum", "Input"), key: "input"}, {label: qsTranslate("Spectrum", "Output"), key: "output"}, {label: qsTranslate("Spectrum", "Both"), key: "both"}]
                            Button {
                                required property var modelData
                                Layout.fillWidth: true
                                enabled: !panel.busy && !panel.state.active
                                label: modelData.label
                                backgroundColor: panel.captureMode === modelData.key ? panel.featureAccent : panel.theme.colors.surface_alt
                                foregroundColor: panel.captureMode === modelData.key ? panel.theme.colors.background : panel.theme.colors.foreground
                                onClicked: panel.configure("mode", modelData.key)
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: panel.inputSelected
                        Label { text: qsTranslate("Spectrum", "INPUT DEVICE"); color: panel.featureAccent; font.bold: true }
                        Label { visible: !(panel.state.sources || []).length; text: qsTranslate("Spectrum", "No input devices connected"); color: panel.theme.colors.muted }
                        Repeater {
                            model: panel.state.sources || []
                            Button {
                                required property var modelData
                                Layout.fillWidth: true
                                enabled: !panel.busy && !panel.state.active
                                label: modelData.label + (modelData.default ? qsTranslate("Spectrum", " · default") : "")
                                backgroundColor: panel.inputName === modelData.name ? panel.featureAccent : panel.theme.colors.surface_alt
                                foregroundColor: panel.inputName === modelData.name ? panel.theme.colors.background : panel.theme.colors.foreground
                                onClicked: panel.configure("input", modelData.name)
                            }
                        }
                        DeviceControls { device: panel.selectedInput; kind: "input" }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: panel.outputSelected
                        Label { text: qsTranslate("Spectrum", "OUTPUT DEVICE"); color: panel.featureAccent; font.bold: true }
                        Label { visible: !(panel.state.sinks || []).length; text: qsTranslate("Spectrum", "No output devices connected"); color: panel.theme.colors.muted }
                        Repeater {
                            model: panel.state.sinks || []
                            Button {
                                required property var modelData
                                Layout.fillWidth: true
                                enabled: !panel.busy && !panel.state.active && modelData.recordable
                                label: modelData.label + (modelData.default ? qsTranslate("Spectrum", " · default") : "") + (modelData.recordable ? "" : qsTranslate("Spectrum", " · capture unavailable"))
                                backgroundColor: panel.outputName === modelData.name ? panel.featureAccent : panel.theme.colors.surface_alt
                                foregroundColor: panel.outputName === modelData.name ? panel.theme.colors.background : panel.theme.colors.foreground
                                onClicked: panel.configure("output", modelData.name)
                            }
                        }
                        DeviceControls { device: panel.selectedOutput; kind: "output" }
                    }
                    Label { text: qsTranslate("Spectrum", "Levels and mute affect the selected system devices, including during recording. Both sources are mixed into one file."); color: panel.theme.colors.muted; font.pixelSize: panel.theme.fontSize - 1 }
                    Repeater {
                        model: [
                            {title: qsTranslate("Spectrum", "FORMAT"), key: "recordingFormat", choices: [{label: "MP3", value: "mp3"}, {label: "Opus", value: "opus"}, {label: "AAC", value: "aac"}, {label: "FLAC", value: "flac"}, {label: "WAV", value: "wav"}]},
                            {title: qsTranslate("Spectrum", "BITRATE · kbps"), key: "bitrate", choices: [64, 96, 128, 192, 256, 320].map(value => ({label: String(value), value: value}))},
                            {title: qsTranslate("Spectrum", "SAMPLE RATE"), key: "sampleRate", choices: [{label: qsTranslate("Spectrum", "44.1 kHz"), value: 44100}, {label: qsTranslate("Spectrum", "48 kHz"), value: 48000}]},
                            {title: qsTranslate("Spectrum", "CHANNELS"), key: "channels", choices: [{label: qsTranslate("Spectrum", "Mono"), value: 1}, {label: qsTranslate("Spectrum", "Stereo"), value: 2}]}
                        ]
                        ColumnLayout {
                            id: option
                            required property var modelData
                            Layout.fillWidth: true
                            enabled: !panel.busy && !panel.state.active && (modelData.key !== "bitrate" || !["flac", "wav"].includes(panel.recordingFormat))
                            Label { text: option.modelData.title; color: panel.featureAccent; font.bold: true }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                Repeater {
                                    model: option.modelData.choices
                                    Button {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        enabled: option.enabled && !(option.modelData.key === "sampleRate" && panel.recordingFormat === "opus" && modelData.value === 44100)
                                        label: modelData.label
                                        backgroundColor: panel[option.modelData.key] === modelData.value ? panel.featureAccent : panel.theme.colors.surface_alt
                                        foregroundColor: panel[option.modelData.key] === modelData.value ? panel.theme.colors.background : panel.theme.colors.foreground
                                        onClicked: panel.configure(({recordingFormat: "format", sampleRate: "sample_rate"})[option.modelData.key]
                                            || option.modelData.key, modelData.value)
                                    }
                                }
                            }
                        }
                    }
                    Label { text: panel.recordingFormat === "flac" || panel.recordingFormat === "wav" ? qsTranslate("Spectrum", "Lossless audio · bitrate is determined by the sample rate and channels.") : qsTranslate("Spectrum", "Higher bitrate improves quality and increases file size. AAC saves as .m4a."); color: panel.theme.colors.muted; font.pixelSize: panel.theme.fontSize - 1 }
                    Label { visible: !!panel.state.file; text: panel.state.file || ""; color: panel.theme.colors.muted; font.pixelSize: panel.theme.fontSize - 2 }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Button {
                    Layout.fillWidth: true
                    enabled: !panel.busy && (panel.state.active || panel.canStart)
                    objectName: "audio-record-start-stop"
                    label: panel.busy ? qsTranslate("Spectrum", "Please wait…") : panel.state.active ? qsTranslate("Spectrum", "Stop and save") : qsTranslate("Spectrum", "Start recording")
                    backgroundColor: panel.featureAccent
                    foregroundColor: panel.theme.colors.background
                    onClicked: panel.state.active ? panel.runAction(["--stop"]) : panel.start()
                }
                Button { label: qsTranslate("Spectrum", "Open folder"); onClicked: Quickshell.execDetached([panel.backendDir + "/audio-recorder", "--open"]) }
            }
        }
    }
}
