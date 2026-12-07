import QtQuick
import QtQuick.Layouts
import "ShellPalette.js" as ShellPalette

GridLayout {
    id: controls
    required property var theme
    property string profile: "standard"
    property bool vertical: false
    property string currentTime: Qt.formatDateTime(new Date(), "HH:mm")
    readonly property bool clockVisible: ["detailed", "multimedia"].includes(profile)
    property var trayItems: []
    property var panelWindow: null
    property var batteryDevice: null
    property bool charging: false
    property bool externalPower: false
    readonly property bool hasBattery: !!batteryDevice && batteryDevice.ready && batteryDevice.isLaptopBattery
    readonly property real batteryPercent: hasBattery ? batteryDevice.percentage * 100 : 0
    readonly property var actions: (theme.liveSession === true ? ["install"] : []).concat(batteryActions)
    readonly property var batteryActions: hasBattery
        ? baseActions.slice(0, baseActions.indexOf("battery")).concat(["battery-level"], baseActions.slice(baseActions.indexOf("battery"))) : baseActions
    readonly property var baseActions: profile === "detailed"
        ? ["favorites", "breaks", "battery", "keep-awake", "brightness", "weather", "displays", "typography", "network", "bluetooth", "audio", "notifications", "extras"]
        : ["battery", "keep-awake", "weather", "network", "bluetooth", "audio", "notifications", "extras"]
    readonly property var labels: ({install:qsTranslate("Spectrum", "Install SpectrumOS"), favorites:qsTranslate("Spectrum", "Favorites"), breaks:qsTranslate("Spectrum", "Break reminders"),
        battery:qsTranslate("Spectrum", "Power & battery"), "keep-awake":qsTranslate("Spectrum", "Keep Awake"),
        "battery-level":qsTranslate("Spectrum", "Power & battery"),
        brightness:qsTranslate("Spectrum", "Brightness"), weather:qsTranslate("Spectrum", "Weather"),
        displays:qsTranslate("Spectrum", "Displays"), typography:qsTranslate("Spectrum", "Typography"),
        network:qsTranslate("Spectrum", "Network"), bluetooth:qsTranslate("Spectrum", "Bluetooth"),
        audio:qsTranslate("Spectrum", "Audio"), notifications:qsTranslate("Spectrum", "Notifications"),
        extras:qsTranslate("Spectrum", "More bar controls")})
    signal chosen(string action)
    columns: vertical ? 1 : actions.length + tray.count + (clockVisible ? 1 : 0)
    columnSpacing: 8
    rowSpacing: 5

    function icon(action): string {
        if (action === "install") return vertical ? "󰋩" : "󰋩  " + qsTranslate("Spectrum", "Install SpectrumOS");
        if (action === "battery") return theme.performance.mode === "performance" ? "󰓅" : theme.performance.mode === "power-saver" ? "󰌪" : "";
        if (action === "keep-awake") return theme.idle.active ? "󰅶" : "󰾪";
        if (action === "weather") return (theme.weather.icon || "󰖕") + (!vertical && theme.weather.temperature !== "—" ? " " + theme.weather.temperature : "");
        if (action === "network") return theme.network.connection_type === "ethernet" ? "󰈀" : theme.network.connection_type === "wifi" ? "󰖩" : "󰖪";
        return ({favorites:"★", breaks:"󰒲", brightness:"󰃠", displays:"󰍹", typography:"Aa", bluetooth:"󰂯", notifications:"󰂚", extras:"󰇘"})[action] || "";
    }

    Repeater {
        model: controls.actions
        Item {
            id: entry
            required property string modelData
            objectName: "bar-control-" + modelData
            Layout.alignment: controls.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
            implicitWidth: controls.vertical ? 44 : modelData === "audio" ? volume.implicitWidth : modelData === "battery-level" ? batteryLevel.implicitWidth : glyph.implicitWidth
            implicitHeight: modelData === "audio" ? volume.implicitHeight : modelData === "battery-level" ? batteryLevel.implicitHeight : controls.vertical && modelData === "weather" ? 40 : 28
            Accessible.name: modelData === "battery-level" ? batteryLevel.Accessible.name : controls.labels[modelData]
            Text {
                id: glyph
                anchors.horizontalCenter: parent.horizontalCenter
                y: controls.vertical && entry.modelData === "weather" ? 0 : (parent.height - height) / 2
                visible: !["audio", "battery-level"].includes(entry.modelData)
                text: controls.icon(entry.modelData)
                color: entry.modelData === "keep-awake" && !controls.theme.idle.active
                    ? controls.theme.colors.muted : ShellPalette.accent(controls.theme.colors, entry.modelData)
                font { family: controls.theme.fontFamily; pixelSize: controls.theme.fontSize + (controls.vertical ? 3 : 1); bold: ["weather", "typography", "install"].includes(entry.modelData) }
            }
            Text {
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                visible: controls.vertical && entry.modelData === "weather"
                text: controls.theme.weather.temperature
                color: ShellPalette.accent(controls.theme.colors, "weather")
                font { family: controls.theme.fontFamily; pixelSize: Math.max(9, controls.theme.fontSize - 3); bold: true }
            }
            VolumeIndicator {
                id: volume
                anchors.centerIn: parent
                visible: entry.modelData === "audio"
                theme: controls.theme
                compact: controls.vertical
                percent: controls.theme.volumePercent
                muted: controls.theme.volumeMuted
                available: controls.theme.volumeAvailable
                onClicked: controls.chosen("audio")
            }
            BatteryIndicator {
                id: batteryLevel
                objectName: "bar-battery-indicator"
                anchors.centerIn: parent
                visible: entry.modelData === "battery-level"
                theme: controls.theme
                compact: controls.vertical
                percent: controls.batteryPercent
                charging: controls.charging
                pluggedIn: controls.externalPower
            }
            KeyboardAction {
                id: button
                objectName: "bar-action-" + entry.modelData
                anchors.fill: parent
                visible: entry.modelData !== "audio"
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onActivated: controls.chosen(entry.modelData === "battery-level" ? "battery" : entry.modelData)
            }
        }
    }
    Text {
        id: clock
        objectName: "bar-profile-clock"
        visible: controls.clockVisible
        Layout.alignment: controls.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
        text: controls.vertical ? controls.currentTime.replace(":", "\n") : controls.currentTime
        horizontalAlignment: Text.AlignHCenter
        color: controls.theme.colors.accent
        font { family: controls.theme.fontFamily; pixelSize: controls.vertical ? controls.theme.fontSize + 6 : controls.theme.fontSize; bold: true }
        Accessible.name: qsTranslate("Spectrum", "Time & region")
        KeyboardAction {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onActivated: controls.chosen("time")
        }
    }
    function clockState(): var {
        const first = tray.count ? tray.itemAt(0) : null;
        return {visible: clock.visible, text: clock.text, vertical: vertical,
            position: vertical ? clock.y : clock.x,
            end: vertical ? clock.y + clock.height : clock.x + clock.width,
            firstTray: first ? (vertical ? first.y : first.x) : null};
    }
    Repeater {
        id: tray
        model: controls.trayItems
        Item {
            id: application
            required property var modelData
            objectName: "bar-tray-application"
            Layout.alignment: controls.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
            implicitWidth: controls.vertical ? 36 : 22
            implicitHeight: 28
            Accessible.name: modelData.title || "Tray application"
            Image { anchors.centerIn: parent; width: 18; height: 18; source: application.modelData.icon; fillMode: Image.PreserveAspectFit }
            KeyboardAction {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onActivated: button => {
                    const point = application.mapToItem(null, application.width, application.height);
                    if (button === Qt.RightButton || application.modelData.onlyMenu)
                        application.modelData.display(controls.panelWindow, point.x, point.y);
                    else application.modelData.activate();
                }
            }
        }
    }
}
