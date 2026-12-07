pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: scene
    required property var colors
    property bool running: false
    property real elapsed: 0
    property double startedAt: 0
    readonly property int cycle: Math.floor(elapsed / 54)
    readonly property real playhead: elapsed % 54
    readonly property real challengeAt: 5.1
    readonly property real authenticatedAt: [20.5, 24.0, 22.1][cycle % 3]
    readonly property real privilegedAt: authenticatedAt + 6.2
    readonly property real transferAt: privilegedAt + 5.4
    readonly property real transferEnd: transferAt + 9.4
    readonly property var cursorPeriods: [0.79, 1.11, 0.93, 0.67]
    readonly property var cursorOffsets: [0.0, 0.46, 0.71, 0.26]
    readonly property bool narrow: width < 740
    readonly property int textSize: Math.max(9, Math.min(28, Math.floor(Math.min(width / (narrow ? 38 : 90), height / (narrow ? 48 : 31)))))
    readonly property color background: colors.background
    readonly property color panel: colors.surface || colors.background
    readonly property color panelHeader: colors.surface_alt || colors.background
    readonly property color accent: colors.accent
    readonly property color secondary: colors.accent_alt || colors.accent
    readonly property color muted: colors.muted || colors.foreground
    readonly property color foreground: colors.foreground
    readonly property color success: colors.success || colors.foreground
    readonly property var archives: [
        ["UFO-041", "ORBIT_041.RAW", "NIGHT_PASS.MKV", "IGOR_FIELD_NOTES.TXT"],
        ["VAULT-09", "ARRAY_SCAN.RAW", "GLASS_SKY.MKV", "QUESTLINE_SCROLL_09.TXT"],
        ["ECHO-77", "DEBRIS_FIELD.RAW", "UNTRACKED_OBJECT.MKV", "SPECTRUMOS_BOOT_LOG.TXT"]
    ]
    readonly property var archive: archives[cycle % archives.length]
    readonly property var transcripts: [
        [
            [0.15, "SPECTRUM LOGIN CONSOLE", "accent"],
            [0.95, "node: SIM-07  tty: 03", "muted"],
            [1.65, "login: observer", "plain"],
            [2.55, "password: ********", "plain"],
            [3.45, "[denied] response rejected", "secondary"],
            [4.35, "[replay] loading challenge fixture", "muted"],
            [8.9, "[retry] fixture rejected batch 01", "secondary"],
            [13.2, "[wait] testing remaining masked candidates", "muted"],
            [authenticatedAt - 2.2, "[check] verifying response envelope", "muted"],
            [authenticatedAt, "[match] challenge accepted", "success"],
            [authenticatedAt + 1.15, "[ok] observer session established", "success"],
            [authenticatedAt + 2.05, "observer@sim-07:~$", "accent"],
            [transferEnd + 1.1, "[ok] activity log sealed", "muted"]
        ],
        [
            [0.32, "POLICY ENGINE  /  STANDBY", "secondary"],
            [2.10, "[wait] awaiting identity challenge", "muted"],
            [4.80, "trace { identity: observer, state: pending }", "secondary"],
            [11.4, "[wait] authorization request queued", "muted"],
            [16.7, "[trace] Igor agent crossed the console", "secondary"],
            [authenticatedAt + 1.3, "[ok] observer token received", "success"],
            [authenticatedAt + 2.6, "role request: ROOT", "plain"],
            [authenticatedAt + 3.85, "checking virtual trust chain...", "muted"],
            [privilegedAt, "[ok] role changed: observer -> root", "success"],
            [privilegedAt + 0.85, "root@sim-07:/vault#", "accent"],
            [privilegedAt + 2.4, "[scope] archive access active", "plain"],
            [transferEnd + 2.0, "[ok] scope closed", "muted"]
        ],
        [
            [0.70, "RESTRICTED ARCHIVE MIRROR", "accent"],
            [1.65, "catalog: sealed", "muted"],
            [5.55, "index unavailable at current scope", "secondary"],
            [10.8, "[wait] holding sealed entries", "muted"],
            [privilegedAt + 1.1, "[ok] catalog opened", "success"],
            [privilegedAt + 2.0, archive[0] + "  //  EYES ONLY", "accent"],
            [privilegedAt + 3.1, "[IMG] " + archive[1], "plain"],
            [privilegedAt + 3.9, "[VID] " + archive[2], "plain"],
            [privilegedAt + 4.7, "[TXT] " + archive[3], "plain"],
            [transferEnd, "[ok] transfer complete: 3 items", "success"],
            [transferEnd + 1.15, "[ok] archive digest verified", "muted"]
        ],
        [
            [0.20, "SIGNAL MONITOR  //  LOOPBACK", "secondary"],
            [1.45, "[rx] carrier detected", "muted"],
            [2.23, "[rx] header: 00 FF 2A 7C", "plain"],
            [4.10, "trace id: ECHO-72 / ORBITAL", "plain"],
            [5.20, "[ok] reconstructed 64 frames", "success"],
            [8.85, "decode: object in low orbit", "accent"],
            [9.65, "frame { class: UNKNOWN, locked: true }", "muted"],
            [14.5, "[rx] Questline beacon: scroll found", "accent"],
            [18.35, "[rx] SpectrumOS signature recognized", "plain"],
            [privilegedAt + 1.3, "buffer open: " + archive[0], "plain"],
            [transferAt + 4.2, "[rx] payload validated", "success"],
            [transferEnd + 2.4, "00 00 00 00  //  signal quiet", "muted"]
        ]
    ]
    readonly property var titles: [qsTranslate("Spectrum", "Access"), qsTranslate("Spectrum", "Privileges"),
        qsTranslate("Spectrum", "Archive"), qsTranslate("Spectrum", "Signal")]
    readonly property var identifiers: ["TTY 03", "POLICY", "VAULT", "HEX DUMP"]

    function sync(): void {
        elapsed = Math.max(0, (Date.now() - startedAt) / 1000);
    }

    function tone(name): color {
        switch (name) {
        case "accent": return accent;
        case "secondary": return secondary;
        case "success": return success;
        case "muted": return muted;
        default: return foreground;
        }
    }

    function styled(text, color): string {
        const escaped = text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        return '<font color="' + color + '">' + escaped + '</font>';
    }

    function cursorVisible(index, t): bool {
        return (t + cursorOffsets[index]) % cursorPeriods[index] < cursorPeriods[index] * 0.53;
    }

    function trailingLines(index, t): var {
        if (index === 0 && t >= challengeAt && t < authenticatedAt) {
            const age = t - challengeAt;
            const progress = age / (authenticatedAt - challengeAt);
            const filled = Math.floor(progress * 16);
            const marker = Math.floor(age * 4) % 8;
            const mask = "*".repeat(marker) + "?" + "*".repeat(7 - marker);
            return [styled("candidate: " + mask, secondary),
                styled("challenge [" + "=".repeat(filled) + ".".repeat(16 - filled) + "] "
                    + Math.floor(progress * 100) + "%", muted)];
        }
        if (index === 2 && t >= transferAt && t < transferEnd) {
            const progress = (t - transferAt) / (transferEnd - transferAt);
            const filled = Math.floor(progress * 14);
            const asset = archive[1 + Math.min(2, Math.floor(progress * 3))];
            return [
                styled("stream: " + asset, muted),
                styled("copy [" + "=".repeat(filled) + ".".repeat(14 - filled) + "] "
                    + Math.round(progress * 100) + "%", accent)
            ];
        }
        if (index === 3 && t >= 6 && t < transferEnd + 2.4) {
            const tick = Math.floor(t * 5);
            return Array.from({length: 3}, (_, index) => {
                const frame = tick - 2 + index;
                const packet = Array.from({length: 8}, (_, offset) =>
                    ((frame * 23 + offset * 117) & 255).toString(16).padStart(2, "0").toUpperCase());
                return styled("0x" + (4096 + frame * 16).toString(16).toUpperCase() + "  " + packet.join(" "),
                    index === 2 ? secondary : muted);
            });
        }
        return [];
    }

    function terminalText(index, maxLines): string {
        const t = playhead;
        const events = transcripts[index];
        const lines = [];
        for (const event of events) {
            if (t < event[0]) break;
            const written = Math.min(event[1].length, Math.floor((t - event[0]) * [37, 61, 49, 92][index]));
            lines.push(styled(event[1].slice(0, written), tone(event[2])));
        }
        lines.push(...trailingLines(index, t));
        lines.push(styled(cursorVisible(index, t) ? "_" : "\u00a0", accent));
        return lines.slice(-Math.max(1, maxLines)).join("<br/>");
    }

    onRunningChanged: if (running) {
        startedAt = Date.now();
        elapsed = 0;
    }
    Timer {
        id: clock
        objectName: "screensaver-terminal-clock"
        interval: 66
        repeat: true
        running: scene.running && scene.visible
        onTriggered: scene.sync()
    }

    Rectangle {
        anchors.fill: parent
        color: scene.background
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.max(10, Math.min(scene.width, scene.height) * 0.045)
        spacing: Math.max(7, scene.textSize * 0.75)

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "SPECTRUM // TERMINAL"
                color: scene.accent
                font { family: "monospace"; pixelSize: scene.textSize + 3; bold: true }
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                text: qsTranslate("Spectrum", "Simulation")
                color: scene.secondary
                font { family: "monospace"; pixelSize: scene.textSize - 1; bold: true }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: scene.narrow ? 1 : 2
            rowSpacing: Math.max(6, scene.textSize * 0.6)
            columnSpacing: rowSpacing
            uniformCellWidths: true
            uniformCellHeights: true

            Repeater {
                model: scene.titles
                Rectangle {
                    id: pane
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 0
                    color: scene.panel
                    radius: 6
                    clip: true

                    Rectangle {
                        id: heading
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        height: scene.textSize * 2.15
                        color: scene.panelHeader

                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: pane.modelData
                            color: pane.index % 2 ? scene.secondary : scene.accent
                            font { family: "monospace"; pixelSize: scene.textSize; bold: true }
                        }

                        Text {
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: scene.identifiers[pane.index]
                            color: scene.muted
                            font { family: "monospace"; pixelSize: scene.textSize - 2 }
                        }
                    }

                    Text {
                        objectName: "screensaver-terminal-pane-" + pane.index
                        anchors { top: heading.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
                        anchors.margins: 10
                        clip: true
                        textFormat: Text.StyledText
                        renderType: Text.QtRendering
                        wrapMode: Text.NoWrap
                        font { family: "monospace"; pixelSize: scene.textSize }
                        lineHeightMode: Text.FixedHeight
                        lineHeight: scene.textSize * 1.44
                        text: scene.terminalText(pane.index, Math.floor(height / lineHeight))
                    }
                }
            }
        }
    }
}
