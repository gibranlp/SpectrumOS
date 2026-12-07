import QtQuick

Item {
    id: control
    property string title: ""
    property string windowIdentity: ""
    property string fontFamily: "monospace"
    property int fontPixelSize: 13
    property color textColor: "white"
    property bool animationsEnabled: true
    onAnimationsEnabledChanged: if (!animationsEnabled) resetScroll()
    property bool autoScroll: false
    property bool centered: false
    property bool bold: false
    property bool vertical: false
    property int verticalExtent: 240
    readonly property real measuredTextWidth: label.implicitWidth
    readonly property real scrollDistance: Math.max(0, measuredTextWidth - viewport.width)
    property real scrollOffset: 0
    property bool scrollingBack: false
    implicitWidth: vertical ? 42 : 420
    implicitHeight: vertical ? verticalExtent : 30

    function resetScroll(): void {
        scrollingBack = false;
        scrollOffset = 0;
        if (autoScroll && scrollTimer.running)
            scrollTimer.restart();
    }

    HoverHandler { id: titleHover; onHoveredChanged: if (!hovered && !control.autoScroll) control.scrollOffset = 0 }

    Item {
        id: viewport
        width: control.vertical ? control.implicitHeight : control.width
        height: control.vertical ? 28 : control.height
        anchors.centerIn: parent
        rotation: control.vertical ? -90 : 0
        clip: true

        Text {
            id: label
            x: -control.scrollOffset
            width: Math.max(viewport.width, control.measuredTextWidth)
            height: viewport.height
            text: control.title
            textFormat: Text.PlainText
            color: control.textColor
            font { family: control.fontFamily; pixelSize: control.fontPixelSize; bold: control.bold }
            horizontalAlignment: control.centered ? Text.AlignHCenter : Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.NoWrap
        }

        Timer {
            id: scrollTimer
            interval: control.autoScroll && (control.scrollOffset === 0 || control.scrollOffset >= control.scrollDistance)
                ? 1500 : 30
            repeat: true
            running: control.animationsEnabled && control.visible
                && (control.autoScroll || titleHover.hovered) && control.scrollDistance > 0
            onTriggered: {
                if (control.autoScroll) {
                    if (control.scrollOffset >= control.scrollDistance)
                        control.scrollingBack = true;
                    else if (control.scrollOffset === 0)
                        control.scrollingBack = false;

                    control.scrollOffset = control.scrollingBack
                        ? Math.max(0, control.scrollOffset - 1)
                        : Math.min(control.scrollDistance, control.scrollOffset + 1);
                    return;
                }
                control.scrollOffset = control.scrollOffset >= control.scrollDistance
                    ? 0 : Math.min(control.scrollDistance, control.scrollOffset + 1);
            }
        }
    }

    onTitleChanged: resetScroll()
    onWindowIdentityChanged: resetScroll()
    onScrollDistanceChanged: if (autoScroll || scrollDistance === 0) resetScroll()
    onVisibleChanged: if (!visible && autoScroll) resetScroll()
}
