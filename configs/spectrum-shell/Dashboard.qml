pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "ShellPalette.js" as ShellPalette

PanelWindow {
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-dashboard"
    id: dashboard
    required property var targetScreen
    required property var theme
    readonly property rect panelGeometry: Qt.rect(card.x, card.y, card.width, card.height)
    required property var weather
    required property var media
    property int topInset: 34
    property int leftInset: 0
    property bool expanded: false
    property string currentTime: Qt.formatDateTime(new Date(), "HH:mm")
    property string currentDate: Qt.formatDateTime(new Date(), "ddd, d MMMM")
    property var questline: ({available: false})
    property string backendDir: dashboard.theme.backend ? dashboard.theme.backend("") : (Quickshell.env("SPECTRUM_SHELL_BACKEND_DIR") || "/usr/lib/spectrumos")
    property bool questlineLoaded: false
    EvolutionCalendarState {
        id: evolutionCalendar
        backendDir: dashboard.backendDir
        active: dashboard.expanded
        month: calendarContent.item ? Qt.formatDate(calendarContent.item.month,"yyyy-MM") : Qt.formatDate(new Date(),"yyyy-MM")
        onLaunchRequested: uri => {
            dashboard.expanded = false;
            ApplicationLaunch.start(["uwsm","app","--","evolution",uri]);
        }
    }
    function appointmentState(): var {
        return {expanded:expanded,loaded:evolutionCalendar.loaded,available:evolutionCalendar.available,
            busy:evolutionCalendar.busy,month:evolutionCalendar.month,calendars:evolutionCalendar.calendars.length,
            selected:evolutionCalendar.calendars.filter(item => item.selected).length,
            appointments:evolutionCalendar.events.length,unavailable:evolutionCalendar.failures.length,
            limited:evolutionCalendar.limited,error:evolutionCalendar.error.length > 0};
    }
    signal refreshDueDates()
    signal dueItemRequested(string taskId, string stepId)
    onExpandedChanged: if (expanded) {
        currentTime = Qt.formatDateTime(new Date(), "HH:mm");
        currentDate = Qt.formatDateTime(new Date(), "ddd, d MMMM");
        calendarContent.ensureLoaded();
        calendarContent.item.today = new Date();
        refreshDueDates();
    }
    signal actionRequested(string action)

    screen: targetScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: dashboard; enabled: expanded }

    Timer {
        interval: 10000
        running: dashboard.visible
        repeat: true
        onTriggered: {
            dashboard.currentTime = Qt.formatDateTime(new Date(), "HH:mm");
            dashboard.currentDate = Qt.formatDateTime(new Date(), "ddd, d MMMM");
        }
    }

    Timer {
        interval: 30000
        repeat: true
        running: dashboard.expanded
        onTriggered: { if (calendarContent.item) calendarContent.item.today = new Date(); dashboard.refreshDueDates(); }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: dashboard.expanded = false
    }

    DockedSurface {
        dockTheme: dashboard.theme
        dockEnabled: false
        dockMonitor: dashboard.screen ? dashboard.screen.name : ""
        id: card
        transform: ShellMotion {
            id: motion
            surface: card
            animationsEnabled: dashboard.theme.animationsEnabled !== false
            bounceEnabled: dashboard.theme.widgetBounceEnabled !== false
            expanded: dashboard.expanded
            edge: "top"
            viewportWidth: dashboard.screen.width
            viewportHeight: dashboard.screen.height
        }
        undockedAttachTop: true
        topAttachmentHeight: dashboard.theme.barStyle === "islands" && dashboard.theme.barPosition === "top"
            ? Math.max(0, y - 8) : 0
        undockedWidth: Math.min(680, dashboard.width - dashboard.leftInset - 32)
        undockedHeight: Math.min(content.implicitHeight + 48, dashboard.height - dashboard.topInset - 8)
        undockedX: (dashboard.width + dashboard.leftInset - rightInset - width) / 2
        undockedY: dashboard.topInset
        radius: 32
        color: dashboard.theme.colors.surface
        focus: dashboard.visible
        Keys.onEscapePressed: dashboard.expanded = false

        MouseArea { anchors.fill: parent }

        Flickable {
            anchors.fill: parent
            anchors.margins: 24
            clip: true
            contentWidth: width
            contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: content
            width: parent.width
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 20
                ColumnLayout {
                    Layout.preferredWidth: 270
                    Layout.maximumWidth: 270
                    Text {
                        text: dashboard.currentTime
                        color: dashboard.theme.colors.foreground
                        font { family: dashboard.theme.fontFamily; pixelSize: dashboard.theme.fontSize + 34; bold: true }
                        KeyboardAction { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onActivated: dashboard.actionRequested("time") }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: dashboard.currentDate + "  ▾"
                        elide: Text.ElideRight
                        color: dashboard.theme.colors.muted
                        font { family: dashboard.theme.fontFamily; pixelSize: dashboard.theme.fontSize + 1 }
                        KeyboardAction {
                            anchors.fill: parent
                            onActivated: calendarContent.item.showToday()
                        }
                    }
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: weatherContent.implicitHeight
                    ColumnLayout {
                        id: weatherContent
                        anchors.fill: parent
                        Text {
                            Layout.fillWidth: true
                            text: dashboard.weather.icon + "  " + dashboard.weather.temperature
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            color: ShellPalette.accent(dashboard.theme.colors, "weather")
                            font { family: dashboard.theme.fontFamily; pixelSize: dashboard.theme.fontSize + 34; bold: true }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: dashboard.weather.location || qsTranslate("Spectrum", "Weather")
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            color: dashboard.theme.colors.muted
                            font { family: dashboard.theme.fontFamily; pixelSize: dashboard.theme.fontSize + 1 }
                        }
                    }
                    KeyboardAction {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onActivated: dashboard.actionRequested("weather")
                    }
                }

            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                MediaArtwork {
                    implicitWidth: 72
                    implicitHeight: 72
                    artUrl: dashboard.media.artUrl || ""
                    vinyl: true
                    spinning: !!dashboard.media.playing
                    animationActive: dashboard.expanded
                    backgroundColor: dashboard.theme.colors.surface_alt
                    foregroundColor: ShellPalette.accent(dashboard.theme.colors, "media")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Item {
                        id: mediaViewport
                        Layout.fillWidth: true
                        implicitHeight: mediaLabel.implicitHeight
                        clip: true
                        Text {
                            id: mediaLabel
                            text: dashboard.media.available ? dashboard.media.artist + " - " + dashboard.media.title : qsTranslate("Spectrum", "No media playing")
                            color: dashboard.media.available ? ShellPalette.accent(dashboard.theme.colors, "media") : dashboard.theme.colors.muted
                            font { family: dashboard.theme.fontFamily; pixelSize: dashboard.theme.fontSize }
                        }
                        SequentialAnimation {
                            id: mediaMarquee
                            running: dashboard.theme.animationsEnabled !== false && dashboard.expanded && dashboard.media.playing && mediaLabel.implicitWidth > mediaViewport.width
                            loops: Animation.Infinite
                            onRunningChanged: { if (!running) mediaLabel.x = 0; }
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                target: mediaLabel
                                property: "x"
                                from: 0
                                to: -Math.max(0, mediaLabel.implicitWidth - mediaViewport.width)
                                duration: Math.max(2200, Math.round((mediaLabel.implicitWidth - mediaViewport.width) * 32))
                            }
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                target: mediaLabel
                                property: "x"
                                from: -Math.max(0, mediaLabel.implicitWidth - mediaViewport.width)
                                to: 0
                                duration: 400
                            }
                        }
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 6
                        Repeater {
                            model: [
                                { label: "⏮", action: "mediaPrevious" },
                                { label: dashboard.media.playing ? "⏸" : "⏵", action: "mediaToggle" },
                                { label: "⏭", action: "mediaNext" }
                            ]
                            ShellButton {
                                required property var modelData
                                label: modelData.label
                                enabled: dashboard.media.available
                                fontFamily: dashboard.theme.fontFamily
                                fontSize: dashboard.theme.fontSize + 2
                                backgroundColor: dashboard.theme.colors.surface_alt
                                foregroundColor: dashboard.theme.colors.foreground
                                onClicked: dashboard.actionRequested(modelData.action)
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: dashboard.theme.colors.surface_alt }

            CachedContent {
                id: calendarContent
                requested: dashboard.expanded
                Layout.fillWidth: true
                sourceComponent: QuestlineCalendar {
                    objectName: "dashboard-calendar"
                    theme: dashboard.theme
                    questline: dashboard.questline
                    loaded: dashboard.questlineLoaded
                    evolution: evolutionCalendar
                    appointments: evolutionCalendar.events
                    onEventRequested: event => evolutionCalendar.openEvent(event)
                    onEvolutionRequested: {
                        dashboard.expanded = false;
                        ApplicationLaunch.start(["uwsm","app","--","evolution","--component=calendar"]);
                    }
                    onItemRequested: (taskId, stepId) => dashboard.dueItemRequested(taskId, stepId)
                }
            }

        }
        }
    }

}
