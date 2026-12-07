import QtQuick
import Quickshell.Hyprland
import "ShellPalette.js" as ShellPalette

Item {
    id: multimedia
    required property var theme
    required property var monitor
    property string screenName: ""
    property bool vertical: false
    property string currentTime: Qt.formatDateTime(new Date(), "HH:mm")
    property bool active: true
    property real trailingStatusInset: 0
    readonly property real extent: vertical ? height : width
    readonly property real gap: 64
    readonly property real mediaExtent: vertical
        ? Math.max(140, Math.min(326, extent * 0.31) - 2 * Math.max(0, clockText.implicitHeight - 26))
        : Math.min(480, Math.max(190, extent - 2 * (Math.max(workspaces.width, icons.width) + 160)))
    readonly property real edgeExtent: Math.max(vertical ? 64 : 80, Math.min(360,
        (vertical ? workspaceIsland.y : workspaceIsland.x) - 64,
        extent - (vertical ? iconIsland.y + iconIsland.height : iconIsland.x + iconIsland.width) - 64))
    readonly property var segments: islands.segments
    readonly property var groups: [
        {start: 0, length: edgeExtent},
        {start: vertical ? workspaceIsland.y : workspaceIsland.x, length: vertical ? workspaceIsland.height : workspaceIsland.width},
        {start: extent / 2 - mediaExtent / 2, length: mediaExtent},
        {start: vertical ? iconIsland.y : iconIsland.x, length: vertical ? iconIsland.height : iconIsland.width},
        {start: extent - edgeExtent, length: edgeExtent}
    ]
    signal dismissed()
    function focusFirst(): void { forceActiveFocus(); navigation.move(true); }
    KeyboardNavigation { id: navigation }
    Keys.onEscapePressed: dismissed()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            navigation.move(event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier));
            event.accepted = true;
        } else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) {
            navigation.moveDirection(event.key);
            event.accepted = true;
        }
    }
    signal chosen(string action)
    signal mediaRequested(string action)

    function maskRect(index): rect { return islands.maskRect(index); }

    BarIslands {
        id: islands
        anchors.fill: parent
        horizontal: !multimedia.vertical
        reversed: ["right", "bottom"].includes(multimedia.theme.barPosition)
        visible: multimedia.theme.barStyle === "islands"
        surfaceColor: multimedia.theme.colors.surface
        groups: multimedia.groups
        padding: 6
        attachEnds: true
    }
    MediaWaveform {
        id: visualStart
        objectName: "multimedia-start-waveform"
        edgeColor: ShellPalette.accent(multimedia.theme.colors, "displays")
        centerColor: ShellPalette.accent(multimedia.theme.colors, "network")
        x: 0
        y: 0
        width: multimedia.vertical ? parent.width : multimedia.edgeExtent
        height: multimedia.vertical ? multimedia.edgeExtent : parent.height
        horizontal: !multimedia.vertical
        theme: multimedia.theme
        samples: multimedia.theme.waveSamples
    }
    MediaWaveform {
        id: visualEnd
        objectName: "multimedia-end-waveform"
        edgeColor: ShellPalette.accent(multimedia.theme.colors, "rose")
        centerColor: ShellPalette.accent(multimedia.theme.colors, "weather")
        width: multimedia.vertical ? visualStart.width : Math.max(0, visualStart.width - multimedia.trailingStatusInset)
        height: visualStart.height
        x: multimedia.vertical ? 0 : parent.width - multimedia.edgeExtent
        y: multimedia.vertical ? parent.height - height : 0
        horizontal: !multimedia.vertical
        theme: multimedia.theme
        samples: multimedia.theme.waveSamples
    }
    Item {
        id: workspaceIsland
        x: multimedia.vertical ? (parent.width - width) / 2 : mediaCard.x - width - multimedia.gap
        y: multimedia.vertical ? mediaCard.y - height - multimedia.gap : (parent.height - height) / 2
        width: multimedia.vertical ? parent.width : workspaces.width + 16
        height: multimedia.vertical ? workspaces.height + 6 : parent.height
        Grid {
            id: workspaces
            anchors.centerIn: parent
            columns: multimedia.vertical ? 1 : 100
            spacing: 4
            Repeater {
                model: multimedia.theme.workspacesForMonitor(multimedia.screenName)
                Rectangle {
                    required property int modelData
                    readonly property bool selected: !!multimedia.monitor && !!multimedia.monitor.activeWorkspace && multimedia.monitor.activeWorkspace.id === modelData
                    width: 28
                    height: multimedia.vertical ? 18 : 26
                    radius: 10
                    color: selected ? multimedia.theme.colors.accent : multimedia.theme.workspaceOccupied(modelData) ? multimedia.theme.colors.surface_alt : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: multimedia.theme.workspaceGlyph(parent.modelData, parent.selected ? "active" : multimedia.theme.workspaceOccupied(parent.modelData) ? "occupied" : "empty")
                        color: parent.selected ? multimedia.theme.colors.background : multimedia.theme.colors.foreground
                        font { family: multimedia.theme.fontFamily; pixelSize: multimedia.theme.fontSize; bold: true }
                    }
                    KeyboardAction { anchors.fill: parent; onActivated: Hyprland.dispatch("hl.dsp.focus({ workspace = " + parent.modelData + " })") }
                }
            }
        }
    }
    Item {
        id: mediaCard
        x: multimedia.vertical ? 0 : (parent.width - width) / 2
        y: multimedia.vertical ? (parent.height - height) / 2 : 0
        width: multimedia.vertical ? parent.width : multimedia.mediaExtent
        height: multimedia.vertical ? multimedia.mediaExtent : parent.height
        Grid {
            id: mediaContents
            anchors.centerIn: parent
            columns: multimedia.vertical ? 1 : 6
            spacing: 5
            MediaArtwork {
                objectName: "multimedia-artwork"
                width: 28; height: 28
                artUrl: multimedia.theme.media.artUrl || ""
                vinyl: true
                spinning: multimedia.theme.media.playing && !!multimedia.theme.mediaPlayer && /(^|[. _-])stash($|[. _-])/i.test([multimedia.theme.mediaPlayer.identity, multimedia.theme.mediaPlayer.desktopEntry, multimedia.theme.mediaPlayer.dbusName].join(" "))
                animationActive: multimedia.active && multimedia.theme.animationsEnabled
                backgroundColor: multimedia.theme.colors.surface_alt
                foregroundColor: ShellPalette.accent(multimedia.theme.colors, "media")
                KeyboardAction { anchors.fill: parent; onActivated: multimedia.chosen("dashboard") }
            }
            Item {
                width: multimedia.vertical ? 28 : mediaCard.width - 150
                height: multimedia.vertical ? mediaCard.height - 135 : 28
                ScrollingTitle {
                    objectName: "multimedia-title"
                    anchors.centerIn: parent
                    width: multimedia.vertical ? parent.height : parent.width
                    height: 28
                    vertical: multimedia.vertical
                    verticalExtent: parent.height
                    title: multimedia.theme.media.available ? [multimedia.theme.media.artist, multimedia.theme.media.title].filter(Boolean).join(" - ") : qsTranslate("Spectrum", "No media")
                    autoScroll: true
                    centered: false
                    bold: true
                    animationsEnabled: multimedia.active && multimedia.theme.animationsEnabled
                    fontFamily: multimedia.theme.fontFamily
                    fontPixelSize: multimedia.theme.fontSize
                    textColor: ShellPalette.accent(multimedia.theme.colors, "media")
                }
                KeyboardAction { anchors.fill: parent; onActivated: multimedia.chosen("dashboard") }
            }
            Repeater {
                model: [{icon:"⏮", action:"previous"}, {icon:multimedia.theme.media.playing ? "⏸" : "⏵", action:"toggle"}, {icon:"⏭", action:"next"}]
                ShellButton {
                    required property var modelData
                    width: 28; height: 28
                    label: modelData.icon
                    enabled: multimedia.theme.media.available
                    fontFamily: multimedia.theme.fontFamily
                    fontSize: multimedia.theme.fontSize - 1
                    backgroundColor: multimedia.theme.colors.surface_alt
                    foregroundColor: ShellPalette.accent(multimedia.theme.colors, modelData.action === "toggle" ? "media" : "displays")
                    onClicked: multimedia.mediaRequested(modelData.action)
                }
            }
        }
    }
    Item {
        id: iconIsland
        x: multimedia.vertical ? (parent.width - width) / 2 : mediaCard.x + mediaCard.width + multimedia.gap
        y: multimedia.vertical ? mediaCard.y + mediaCard.height + multimedia.gap : (parent.height - height) / 2
        width: multimedia.vertical ? parent.width : icons.width + 12
        height: multimedia.vertical ? icons.height + 6 : parent.height
        Grid {
            id: icons
            anchors.centerIn: parent
            columns: multimedia.vertical ? 1 : 6
            spacing: multimedia.vertical ? 4 : 6
            Item {
                objectName: "multimedia-clock"
                width: clockText.implicitWidth
                height: multimedia.vertical ? clockText.implicitHeight : 26
                Accessible.name: qsTranslate("Spectrum", "Time & region")
                Text {
                    id: clockText
                    anchors.centerIn: parent
                    text: multimedia.vertical ? multimedia.currentTime.replace(":", "\n") : multimedia.currentTime
                    horizontalAlignment: Text.AlignHCenter
                    color: multimedia.theme.colors.accent
                    font { family: multimedia.theme.fontFamily; pixelSize: multimedia.vertical ? multimedia.theme.fontSize + 6 : multimedia.theme.fontSize; bold: true }
                }
                KeyboardAction { anchors.fill: parent; onActivated: multimedia.chosen("time") }
            }
            Repeater {
                model: ["keep-awake", "weather", "network", "audio", "extras"]
                Item {
                    required property string modelData
                    width: 24; height: 26
                    Accessible.name: ({"keep-awake":qsTranslate("Spectrum", "Keep Awake"), weather:qsTranslate("Spectrum", "Weather"), network:qsTranslate("Spectrum", "Network"), audio:qsTranslate("Spectrum", "Audio"), extras:qsTranslate("Spectrum", "More bar controls")})[modelData]
                    Text {
                        anchors.centerIn: parent
                        text: ({"keep-awake":multimedia.theme.idle.active ? "󰅶" : "󰾪", weather:multimedia.theme.weather.icon || "󰖕", network:multimedia.theme.network.connection_type === "ethernet" ? "󰈀" : multimedia.theme.network.connection_type === "wifi" ? "󰖩" : "󰖪", audio:multimedia.theme.volumeMuted ? "󰖁" : "󰕾", extras:"󰇘"})[parent.modelData]
                        color: parent.modelData === "keep-awake" && !multimedia.theme.idle.active
                            ? multimedia.theme.colors.muted : ShellPalette.accent(multimedia.theme.colors, parent.modelData)
                        font { family: multimedia.theme.fontFamily; pixelSize: multimedia.theme.fontSize + 2 }
                    }
                    KeyboardAction { anchors.fill: parent; onActivated: multimedia.chosen(parent.modelData) }
                }
            }
        }
    }
}
