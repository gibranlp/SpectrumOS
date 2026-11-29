import QtQuick
import QtQuick.Window
import QtQuick.Effects

Item {
    id: artwork
    property string artUrl: ""
    property bool vinyl: false
    property bool spinning: false
    property bool animationActive: true
    readonly property real rasterScale: Screen.devicePixelRatio * (vinyl ? 2 : 1)
    readonly property real artworkRotation: disc.rotation
    property color backgroundColor: "#242424"
    property color foregroundColor: "#ffffff"
    readonly property bool hasArtwork: cover.status === Image.Ready
    readonly property int imageStatus: cover.status
    implicitWidth: 64
    implicitHeight: 64
    Rectangle {
        id: backdrop
        anchors.centerIn: parent
        width: artwork.vinyl ? Math.min(artwork.width, artwork.height) : artwork.width
        height: artwork.vinyl ? width : artwork.height
        color: artwork.backgroundColor
        radius: artwork.vinyl ? width / 2 : 4
        antialiasing: true
    }

    Text {
        anchors.centerIn: parent
        visible: !artwork.hasArtwork
        text: "♫"
        color: artwork.foregroundColor
        font { family: "sans-serif"; pixelSize: Math.min(artwork.width, artwork.height) * 0.6 }
    }

    Rectangle {
        id: roundMask
        width: disc.width
        height: disc.height
        radius: width / 2
        antialiasing: true
        visible: false
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * artwork.rasterScale)), Math.max(1, Math.ceil(height * artwork.rasterScale)))
    }

    NumberAnimation {
        target: disc
        property: "rotation"
        from: 0
        to: 360
        duration: 20000
        loops: Animation.Infinite
        running: artwork.vinyl && artwork.hasArtwork
        paused: running && (!artwork.spinning || !artwork.animationActive || !artwork.visible)
        easing.type: Easing.Linear
    }

    Item {
        id: disc
        objectName: "artwork-disc"
        anchors.centerIn: backdrop
        width: Math.max(0, backdrop.width - 4)
        height: Math.max(0, backdrop.height - 4)
        layer.enabled: artwork.vinyl
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * artwork.rasterScale)), Math.max(1, Math.ceil(height * artwork.rasterScale)))
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: roundMask
        }
        visible: artwork.hasArtwork
        clip: true
        Image {
            id: cover
            objectName: "artwork-cover"
            anchors.fill: parent
            smooth: true
            mipmap: true
            source: artwork.artUrl
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.max(1, Math.ceil(width * artwork.rasterScale))
            sourceSize.height: Math.max(1, Math.ceil(height * artwork.rasterScale))
        }
    }
}
