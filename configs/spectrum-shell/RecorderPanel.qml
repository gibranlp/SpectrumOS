import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "ShellPalette.js" as ShellPalette

PanelWindow {
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-recorderpanel"
    id: panel
    required property var targetScreen
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(panel.theme.colors, "recorder")
    readonly property rect panelGeometry: Qt.rect(card.x, card.y, card.width, card.height)
    required property string backendDir
    required property var recording
    property int topInset: 8
    property int leftInset: 0
    property bool expanded: false
    readonly property string captureTarget: recording.options?.captureTarget || "monitor"
    readonly property string recordingFormat: recording.options?.recordingFormat || "mp4"
    readonly property string videoQuality: recording.options?.videoQuality || "balanced"
    readonly property string frameRate: recording.options?.frameRate || "auto"
    readonly property string audioBitrate: recording.options?.audioBitrate || "192"
    readonly property string audioSource: recording.options?.audioSource || "none"
    readonly property bool busy: recorderAction.running || captureDelay.running
    property var audio: ({ sinks: [], sources: [] })
    property string pendingAction: ""
    property string actionError: ""
    signal recordingRefreshRequested()

    function runAction(command): void {
        if (recorderAction.running) {
            actionError = "Finish or cancel the current selection with Esc first.";
            return;
        }
        actionError = "";
        recorderAction.exec(command);
    }

    screen: targetScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: panel; enabled: expanded }

    function setOption(key, value): void {
        runAction([backendDir + "/recorder-menu", "--set", key, value]);
    }

    function beginCapture(action): void {
        if (recorderAction.running) {
            actionError = "Finish or cancel the current selection with Esc first.";
            return;
        }
        if (captureDelay.running) {
            captureDelay.stop();
            return;
        }
        actionError = "";
        if (expanded && !recording.active) {
            pendingAction = action;
            expanded = false;
            captureDelay.restart();
        } else {
            runAction([backendDir + "/recorder-menu", action]);
        }
    }

    onExpandedChanged: {
        if (expanded) {
            captureDelay.stop();
            if (!audioProcess.running)
                audioProcess.running = true;
        }
    }

    Process {
        id: recorderAction
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    panel.actionError = text.trim().split("\n")[0];
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0) {
                if (!panel.actionError)
                    panel.actionError = "Could not complete the recording action.";
                panel.expanded = true;
            }
            panel.recordingRefreshRequested();
        }
    }

    Process {
        id: audioProcess
        command: [panel.backendDir + "/control-adapter", "--audio-json"]
        stdout: StdioCollector { onStreamFinished: {
            try { panel.audio = JSON.parse(text); } catch (error) { console.warn("SpectrumShell recorder audio:", error); }
        } }
    }

    Timer {
        id: captureDelay
        interval: 370
        onTriggered: panel.runAction([panel.backendDir + "/recorder-menu", panel.pendingAction])
    }

    MouseArea {
        anchors.fill: parent
        onClicked: panel.expanded = false
    }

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
        undockedHeight: Math.min(760, panel.height - panel.topInset - Math.max(0, bottomInset - 8) - 24)
        undockedX: Math.max(leftFrameThickness, panel.leftInset)
        undockedY: panel.topInset + Math.max(0, (panel.height - panel.topInset - bottomInset - height) / 2)
        radius: 30
        color: panel.theme.colors.surface
        focus: panel.visible
        Keys.onEscapePressed: panel.expanded = false

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors { fill: parent; margins: 24 }
            spacing: 13

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: qsTranslate("Spectrum", "SCREEN RECORDER")
                    color: panel.theme.colors.foreground
                    font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize + 8; bold: true }
                }
                Item { Layout.fillWidth: true }
                ShellButton {
                    label: "✕"
                    fontFamily: panel.theme.fontFamily
                    fontSize: panel.theme.fontSize
                    backgroundColor: panel.theme.colors.surface_alt
                    foregroundColor: panel.theme.colors.foreground
                    onClicked: panel.expanded = false
                }
            }

            Text {
                Layout.fillWidth: true
                text: panel.recording.active ? qsTranslate("Spectrum", "Recording in progress") : qsTranslate("Spectrum", "Choose what to record and where to capture audio.")
                color: panel.recording.active ? panel.featureAccent : panel.theme.colors.muted
                font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize + 1 }
            }

            Text {
                Layout.fillWidth: true
                visible: panel.actionError !== ""
                text: qsTranslate("Spectrum", panel.actionError)
                wrapMode: Text.Wrap
                color: panel.featureAccent
                font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize }
            }

            Text {
                text: qsTranslate("Spectrum", "VIDEO SOURCE")
                color: panel.featureAccent
                font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize; bold: true }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { label: qsTranslate("Spectrum", "Monitor"), mode: "monitor" },
                        { label: qsTranslate("Spectrum", "Area"), mode: "area" },
                        { label: qsTranslate("Spectrum", "Window"), mode: "window" }
                    ]
                    ShellButton {
                        required property var modelData
                        objectName: "screen-record-target-" + modelData.mode
                        Layout.fillWidth: true
                        enabled: !panel.recording.active && !panel.busy
                        label: modelData.label
                        fontFamily: panel.theme.fontFamily
                        fontSize: panel.theme.fontSize
                        backgroundColor: panel.captureTarget === modelData.mode ? panel.featureAccent : panel.theme.colors.surface_alt
                        foregroundColor: panel.captureTarget === modelData.mode ? panel.theme.colors.background : panel.theme.colors.foreground
                        onClicked: panel.setOption("captureTarget", modelData.mode)
                    }
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: devices.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                Controls.ScrollBar.vertical: ThinScrollBar { thumbColor: panel.theme.colors.muted }

                ColumnLayout {
                    id: devices
                    width: parent.width
                    spacing: 10
                    Repeater {
                        model: [
                            { title: qsTranslate("Spectrum", "FORMAT"), key: "recordingFormat", choices: [{ label: qsTranslate("Spectrum", "MP4"), value: "mp4" }, { label: qsTranslate("Spectrum", "MKV"), value: "mkv" }, { label: qsTranslate("Spectrum", "WebM"), value: "webm" }] },
                            { title: qsTranslate("Spectrum", "VIDEO QUALITY"), key: "videoQuality", choices: [{ label: qsTranslate("Spectrum", "Small file"), value: "small" }, { label: qsTranslate("Spectrum", "Balanced"), value: "balanced" }, { label: qsTranslate("Spectrum", "High"), value: "high" }] },
                            { title: qsTranslate("Spectrum", "FRAME RATE"), key: "frameRate", choices: [{ label: qsTranslate("Spectrum", "Auto"), value: "auto" }, { label: qsTranslate("Spectrum", "24 fps"), value: "24" }, { label: qsTranslate("Spectrum", "30 fps"), value: "30" }, { label: qsTranslate("Spectrum", "60 fps"), value: "60" }] },
                            { title: qsTranslate("Spectrum", "AUDIO BITRATE · kbps"), key: "audioBitrate", choices: [{ label: "96", value: "96" }, { label: "128", value: "128" }, { label: "192", value: "192" }, { label: "256", value: "256" }, { label: "320", value: "320" }] }
                        ]
                        ColumnLayout {
                            id: optionRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 6
                            enabled: !panel.recording.active && !panel.busy && (modelData.key !== "audioBitrate" || panel.audioSource !== "none")
                            Text {
                                text: optionRow.modelData.title
                                color: panel.featureAccent
                                font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize; bold: true }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: optionRow.modelData.choices
                                    ShellButton {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        label: modelData.label
                                        fontFamily: panel.theme.fontFamily
                                        fontSize: panel.theme.fontSize
                                        backgroundColor: panel[optionRow.modelData.key] === modelData.value ? panel.featureAccent : panel.theme.colors.surface_alt
                                        foregroundColor: panel[optionRow.modelData.key] === modelData.value ? panel.theme.colors.background : panel.theme.colors.foreground
                                        onClicked: panel.setOption(optionRow.modelData.key, modelData.value)
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: (panel.recordingFormat === "webm" ? qsTranslate("Spectrum", "WebM uses VP9 + Opus. Encoding may use more CPU.") : qsTranslate("Spectrum", "MP4 and MKV use H.264 + AAC.")) + qsTranslate("Spectrum", "\nHigher quality makes larger files. Auto records frames as the screen changes. Audio bitrate applies when audio is enabled.")
                        wrapMode: Text.Wrap
                        color: panel.theme.colors.muted
                        font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize - 1 }
                    }
                    Text {
                        text: qsTranslate("Spectrum", "AUDIO SOURCE")
                        color: panel.featureAccent
                        font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize; bold: true }
                    }
                    ShellButton {
                        Layout.fillWidth: true
                        label: qsTranslate("Spectrum", "No audio")
                        fontFamily: panel.theme.fontFamily
                        fontSize: panel.theme.fontSize
                        backgroundColor: panel.audioSource === "none" ? panel.featureAccent : panel.theme.colors.surface_alt
                        foregroundColor: panel.audioSource === "none" ? panel.theme.colors.background : panel.theme.colors.foreground
                        enabled: !panel.recording.active && !panel.busy
                        onClicked: panel.setOption("audioSource", "none")
                    }

                    Text {
                        text: qsTranslate("Spectrum", "Desktop audio output")
                        color: panel.theme.colors.muted
                        font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize }
                    }
                    Repeater {
                        model: panel.audio.sinks || []
                        ShellButton {
                            required property var modelData
                            Layout.fillWidth: true
                            label: modelData.label + (modelData.default ? qsTranslate("Spectrum", " · default") : "")
                            fontFamily: panel.theme.fontFamily
                            fontSize: panel.theme.fontSize
                            backgroundColor: panel.audioSource === modelData.name + ".monitor" ? panel.featureAccent : panel.theme.colors.surface_alt
                            foregroundColor: panel.audioSource === modelData.name + ".monitor" ? panel.theme.colors.background : panel.theme.colors.foreground
                            enabled: !panel.recording.active && !panel.busy
                            onClicked: panel.setOption("audioSource", modelData.name + ".monitor")
                        }
                    }
                    Text {
                        text: qsTranslate("Spectrum", "Microphone input")
                        color: panel.theme.colors.muted
                        font { family: panel.theme.fontFamily; pixelSize: panel.theme.fontSize }
                    }
                    Repeater {
                        model: panel.audio.sources || []
                        ShellButton {
                            required property var modelData
                            Layout.fillWidth: true
                            label: modelData.label + (modelData.default ? qsTranslate("Spectrum", " · default") : "")
                            fontFamily: panel.theme.fontFamily
                            fontSize: panel.theme.fontSize
                            backgroundColor: panel.audioSource === modelData.name ? panel.featureAccent : panel.theme.colors.surface_alt
                            foregroundColor: panel.audioSource === modelData.name ? panel.theme.colors.background : panel.theme.colors.foreground
                            enabled: !panel.recording.active && !panel.busy
                            onClicked: panel.setOption("audioSource", modelData.name)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                ShellButton {
                    Layout.fillWidth: true
                    enabled: !panel.busy
                    objectName: "screen-record-start-stop"
                    label: panel.recording.active ? qsTranslate("Spectrum", "Stop and save recording") : qsTranslate("Spectrum", "Start recording")
                    fontFamily: panel.theme.fontFamily
                    fontSize: panel.theme.fontSize
                    backgroundColor: panel.featureAccent
                    foregroundColor: panel.theme.colors.background
                    onClicked: panel.beginCapture(panel.recording.active ? "--stop" : "--start-saved")
                }
                ShellButton {
                    label: qsTranslate("Spectrum", "Open folder")
                    fontFamily: panel.theme.fontFamily
                    fontSize: panel.theme.fontSize
                    backgroundColor: panel.theme.colors.surface_alt
                    foregroundColor: panel.theme.colors.foreground
                    onClicked: Quickshell.execDetached([panel.backendDir + "/recorder-menu", "--open"])
                }
            }
        }
    }
}
