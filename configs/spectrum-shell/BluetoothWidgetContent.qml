import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: content
    signal settingsRequested()
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(content.theme.colors, "bluetooth")
    property bool active: false
    property var adapter: Bluetooth.defaultAdapter
    property var forgetTarget: null
    readonly property bool powered: adapter !== null && adapter.enabled
    readonly property bool changingPower: adapter !== null && (adapter.state === BluetoothAdapterState.Enabling || adapter.state === BluetoothAdapterState.Disabling)
    spacing: 9

    onActiveChanged: {
        forgetTarget = null;
        if (!active && adapter && adapter.discovering)
            adapter.discovering = false;
    }

    Text {
        Layout.fillWidth: true
        text: !content.adapter ? qsTranslate("Spectrum", "No Bluetooth adapter detected.") : content.adapter.state === BluetoothAdapterState.Blocked ? qsTranslate("Spectrum", "Bluetooth is blocked. Check your hardware switch or airplane mode.") : content.changingPower ? qsTranslate("Spectrum", "Changing Bluetooth power…") : content.powered ? qsTranslate("Spectrum", "Bluetooth is on · ") + content.adapter.name : qsTranslate("Spectrum", "Bluetooth is off. Turn it on to connect or find devices.")
        wrapMode: Text.WordWrap
        color: content.theme.colors.muted
        font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 1 }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        ShellButton {
            objectName: "bluetoothPower"
            Layout.fillWidth: true
            label: content.powered ? qsTranslate("Spectrum", "Turn off") : qsTranslate("Spectrum", "Turn on")
            enabled: content.adapter !== null && !content.changingPower && content.adapter.state !== BluetoothAdapterState.Blocked
            fontFamily: content.theme.fontFamily
            fontSize: content.theme.fontSize - 1
            backgroundColor: content.powered ? content.featureAccent : content.theme.colors.surface_alt
            foregroundColor: content.powered ? content.theme.colors.background : content.theme.colors.foreground
            onClicked: {
                if (content.adapter.discovering) content.adapter.discovering = false;
                content.adapter.enabled = !content.adapter.enabled;
            }
        }
        ShellButton {
            objectName: "bluetoothScan"
            Layout.fillWidth: true
            label: content.adapter && content.adapter.discovering ? qsTranslate("Spectrum", "Stop scan") : qsTranslate("Spectrum", "Find devices")
            enabled: content.powered && !content.changingPower
            fontFamily: content.theme.fontFamily
            fontSize: content.theme.fontSize - 1
            backgroundColor: content.theme.colors.surface_alt
            foregroundColor: content.theme.colors.foreground
            onClicked: content.adapter.discovering = !content.adapter.discovering
        }
    }
    Text {
        Layout.fillWidth: true
        visible: content.powered && !!content.adapter && content.adapter.discovering
        text: content.adapter && content.adapter.discovering ? qsTranslate("Spectrum", "Searching for nearby devices… Put your device in pairing mode.") : qsTranslate("Spectrum", "Choose Find devices to search for a new device.")
        wrapMode: Text.WordWrap
        color: content.theme.colors.muted
        font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 1 }
    }
    Repeater {
        model: content.adapter ? content.adapter.devices : []
        ColumnLayout {
            id: deviceRow
            required property var modelData
            objectName: "bluetoothDevice-" + modelData.address
            readonly property string displayName: String(modelData.name || "").trim()
            readonly property bool named: displayName.length > 0 && !/^[0-9a-f]{2}(?:[:-]?[0-9a-f]{2}){5}$/i.test(displayName)
            readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
            visible: named || modelData.paired || modelData.connected || busy
            Layout.fillWidth: true
            spacing: 5
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: content.theme.colors.surface_alt }
            Text {
                Layout.fillWidth: true
                text: deviceRow.displayName || deviceRow.modelData.address
                elide: Text.ElideRight
                color: content.theme.colors.foreground
                font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize; bold: true }
            }
            Text {
                Layout.fillWidth: true
                text: deviceRow.modelData.pairing ? qsTranslate("Spectrum", "Pairing…") : (deviceRow.modelData.state === BluetoothDeviceState.Connecting ? qsTranslate("Spectrum", "Connecting…") : deviceRow.modelData.state === BluetoothDeviceState.Disconnecting ? qsTranslate("Spectrum", "Disconnecting…") : deviceRow.modelData.connected ? qsTranslate("Spectrum", "Connected") : deviceRow.modelData.paired ? qsTranslate("Spectrum", "Paired") : qsTranslate("Spectrum", "Available")) + (deviceRow.modelData.trusted ? qsTranslate("Spectrum", " · Trusted") : "") + (deviceRow.modelData.batteryAvailable ? " · " + Math.round(deviceRow.modelData.battery * 100) + qsTranslate("Spectrum", "% battery") : "")
                color: content.theme.colors.muted
                font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 2 }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                ShellButton {
                    objectName: "bluetoothConnect"
                    Layout.fillWidth: true
                    label: deviceRow.modelData.pairing ? qsTranslate("Spectrum", "Cancel pairing") : deviceRow.modelData.connected ? qsTranslate("Spectrum", "Disconnect") : deviceRow.modelData.paired ? qsTranslate("Spectrum", "Connect") : qsTranslate("Spectrum", "Pair")
                    enabled: content.powered && (!deviceRow.busy || deviceRow.modelData.pairing)
                    fontFamily: content.theme.fontFamily
                    fontSize: content.theme.fontSize - 2
                    backgroundColor: deviceRow.modelData.connected ? content.featureAccent : content.theme.colors.surface_alt
                    foregroundColor: deviceRow.modelData.connected ? content.theme.colors.background : content.theme.colors.foreground
                    onClicked: {
                        if (deviceRow.modelData.pairing) deviceRow.modelData.cancelPair();
                        else if (deviceRow.modelData.connected) deviceRow.modelData.disconnect();
                        else if (deviceRow.modelData.paired) deviceRow.modelData.connect();
                        else deviceRow.modelData.pair();
                    }
                }
                ShellButton {
                    objectName: "bluetoothTrust"
                    visible: deviceRow.modelData.paired
                    label: deviceRow.modelData.trusted ? qsTranslate("Spectrum", "Untrust") : qsTranslate("Spectrum", "Trust")
                    enabled: content.powered && !deviceRow.busy
                    fontFamily: content.theme.fontFamily
                    fontSize: content.theme.fontSize - 2
                    backgroundColor: content.theme.colors.surface_alt
                    foregroundColor: content.theme.colors.foreground
                    onClicked: deviceRow.modelData.trusted = !deviceRow.modelData.trusted
                }
                ShellButton {
                    objectName: "bluetoothForget"
                    visible: deviceRow.modelData.paired
                    label: qsTranslate("Spectrum", "Forget")
                    enabled: content.powered && !deviceRow.busy
                    fontFamily: content.theme.fontFamily
                    fontSize: content.theme.fontSize - 2
                    backgroundColor: content.theme.colors.surface_alt
                    foregroundColor: content.theme.colors.foreground
                    onClicked: content.forgetTarget = deviceRow.modelData
                }
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: content.forgetTarget !== null
        Text {
            Layout.fillWidth: true
            text: content.forgetTarget ? qsTranslate("Spectrum", "Forget ") + (content.forgetTarget.name || content.forgetTarget.address) + qsTranslate("Spectrum", "? You will need to pair it again.") : ""
            wrapMode: Text.WordWrap
            color: content.theme.colors.foreground
            font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 1 }
        }
        RowLayout {
            ShellButton {
                objectName: "bluetoothConfirmForget"
                label: qsTranslate("Spectrum", "Forget device")
                enabled: content.powered && content.forgetTarget !== null
                fontFamily: content.theme.fontFamily
                fontSize: content.theme.fontSize - 1
                backgroundColor: content.featureAccent
                foregroundColor: content.theme.colors.background
                onClicked: {
                    const device = content.forgetTarget;
                    content.forgetTarget = null;
                    if (device) device.forget();
                }
            }
            ShellButton {
                label: qsTranslate("Spectrum", "Cancel")
                fontFamily: content.theme.fontFamily
                fontSize: content.theme.fontSize - 1
                backgroundColor: content.theme.colors.surface_alt
                foregroundColor: content.theme.colors.foreground
                onClicked: content.forgetTarget = null
            }
        }
    }
    ShellButton {
        objectName: "bluetoothSettings"
        Layout.fillWidth: true
        label: qsTranslate("Spectrum", "Pairing & device settings")
        fontFamily: content.theme.fontFamily
        fontSize: content.theme.fontSize - 1
        backgroundColor: content.theme.colors.surface_alt
        foregroundColor: content.theme.colors.foreground
        onClicked: {
            content.settingsRequested();
            content.theme.runAction(["uwsm", "app", "--", "blueman-manager"]);
        }
    }
    Text {
        Layout.fillWidth: true
        text: qsTranslate("Spectrum", "Use device settings for PIN codes, pairing confirmations, or connection troubleshooting.")
        wrapMode: Text.WordWrap
        color: content.theme.colors.muted
        font { family: content.theme.fontFamily; pixelSize: content.theme.fontSize - 2 }
    }
}
