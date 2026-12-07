import QtQuick 2.11
import QtQuick.Window 2.11
import QtQuick.Controls 2.4
import QtGraphicalEffects 1.11
import "Components"

Pane {
    id: root
    width: config.ScreenWidth || Screen.width
    height: config.ScreenHeight || Screen.height
    padding: 0
    focus: true

    font.family: config.Font
    font.pointSize: Number(config.FontSize) || 10.5
    readonly property int baseFontSize: Math.round(font.pointSize * 4 / 3)
    readonly property real usernameCenter: Math.min(height * 0.695,
        height - loginForm.implicitHeight + loginForm.usernameHeight / 2 - 12)
    palette.button: "transparent"
    palette.highlight: colors.accent
    palette.text: colors.foreground
    palette.buttonText: colors.foreground
    palette.window: colors.background

    QtObject {
        id: colors

        function readColor(key, fallback) {
            var request = new XMLHttpRequest()
            request.open("GET", "file:///var/lib/spectrumos/appearance/colors.conf", false)
            request.send()
            if (request.status !== 0 && request.status !== 200)
                return fallback
            var lines = request.responseText.split("\n")
            for (var index = 0; index < lines.length; index++) {
                if (lines[index].indexOf(key + "=") === 0)
                    return lines[index].substring(key.length + 1)
            }
            return fallback
        }

        property string background: readColor("background", "#111827")
        property string surface: readColor("surface", "#1f2937")
        property string foreground: readColor("foreground", "#f8fafc")
        property string muted: readColor("muted", "#aab3c2")
        property string accent: readColor("accent", "#7db7ff")
        property string accentAlt: readColor("accent_alt", "#c09cff")
        property string color0: background
        property string color1: accent
        property string color2: accentAlt
        property string color3: accent
        property string color4: muted
        property string color5: accentAlt
        property string color6: accentAlt
        property string color7: "#ffffff"
    }

    Rectangle {
        anchors.fill: parent
        color: colors.background
    }

    Image {
        id: backgroundImage
        anchors.fill: parent
        source: config.Background
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        mipmap: true
    }

    FastBlur {
        anchors.fill: parent
        source: backgroundImage
        radius: 20
        visible: backgroundImage.status === Image.Ready
    }

    Rectangle {
        anchors.fill: parent
        color: "#73000000"
    }

    Item {
        id: timeAndDate
        objectName: "login-clock"
        x: root.width * 0.04
        y: 64
        property date now: new Date()

        Text {
            text: Qt.formatTime(timeAndDate.now, "HH:mm")
            color: colors.accent
            font { family: root.font.family; pixelSize: root.baseFontSize * 6; bold: true }
        }

        Text {
            y: root.baseFontSize * 9 + 12
            text: Qt.formatDate(timeAndDate.now, "dddd, MMMM d")
            color: colors.foreground
            font { family: root.font.family; pixelSize: Math.round(root.baseFontSize * 1.5) }
        }

        Timer {
            interval: 1000
            running: true
            repeat: true
            onTriggered: timeAndDate.now = new Date()
        }
    }

    Image {
        id: branding
        objectName: "login-branding"
        anchors.horizontalCenter: parent.horizontalCenter
        width: height * 278 / 346
        height: Math.max(0, Math.min(378 * 346 / 278, avatar.y - 18))
        y: Math.min(root.height * 0.32 - height / 2, avatar.y - height - 10)
        source: "file:///var/lib/spectrumos/appearance/lock-branding.png"
        fillMode: Image.PreserveAspectFit
        cache: false
        mipmap: true

        SpectrumLogo {
            anchors.centerIn: parent
            width: parent.width
            height: width * 250 / 278
            visible: branding.status === Image.Error
            color0: colors.background
            color1: colors.accent
            color2: colors.accentAlt
            color3: colors.muted
            color4: colors.accent
            color5: colors.accentAlt
            color6: colors.accentAlt
            color7: "#ffffff"
        }
    }

    UserAvatar {
        id: avatar
        objectName: "login-avatar"
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(120, root.height * 0.18)
        height: width
        y: Math.min(root.height * 0.60 - height / 2, loginForm.y - height - 8)
        username: loginForm.username
        accent: colors.accent
        surface: colors.surface
        foreground: colors.foreground
        border.width: 0
    }

    LoginForm {
        id: loginForm
        objectName: "login-form"
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(0, Math.min(360, root.width - 32))
        y: root.usernameCenter - usernameHeight / 2
    }
}
