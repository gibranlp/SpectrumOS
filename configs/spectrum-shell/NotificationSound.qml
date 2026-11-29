import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

QtObject {
    required property string backendDir
    property string settingsPath: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/spectrumos/notification-sounds.ini"
    property alias enabled: preferences.enabled
    property Settings preferences: Settings {
        id: preferences
        location: "file://" + settingsPath
        property bool enabled: true
    }

    function toggle(): void {
        enabled = !enabled;
        preferences.sync();
    }

    function play(event): void {
        if (!enabled) return;
        const process = event === "timer" ? timerSound : notificationSound;
        if (!process.running) process.exec([backendDir + "/notification-sound", event]);
    }

    property Process notificationSound: Process {}
    property Process timerSound: Process {}
}
