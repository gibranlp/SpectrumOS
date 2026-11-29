import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "spectrum-frame"
    id: frame
    required property var targetScreen
    required property var theme
    required property string barPosition
    ShellGeometry { id: geometry }
    readonly property int thickness: geometry.frameThickness
    readonly property int curveRadius: geometry.curveRadius
    readonly property int cornerExtent: thickness + curveRadius
    readonly property int contentInset: 14
    readonly property int barClearance: 5
    property int barHeight: 34
    property string barProfile: theme.barProfile
    readonly property bool barVisible: barProfile !== "minimal" && barProfile !== "gaming"
    visible: barProfile !== "gaming"
    readonly property bool islands: theme.barStyle === "islands"
    readonly property int topBarHeight: barVisible && !islands && barPosition === "top" ? barHeight : thickness
    readonly property int bottomBarHeight: barVisible && !islands && barPosition === "bottom" ? barHeight : thickness
    readonly property int leftBarWidth: barVisible && !islands && barPosition === "left" ? 52 : thickness
    readonly property int rightBarWidth: barVisible && !islands && barPosition === "right" ? 52 : thickness

    screen: targetScreen
    anchors { top: true; bottom: true; left: true; right: true }
    implicitWidth: targetScreen ? targetScreen.width : 0
    implicitHeight: targetScreen ? targetScreen.height : 0
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    focusable: false
    mask: Region {}
    IdleInhibitor {
        window: frame
        enabled: frame.theme.screensaverMediaBlocked === true
    }

    PanelWindow {
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "spectrum-frame-reservation"
        visible: frame.visible
        screen: frame.targetScreen
        anchors { top: true; left: true; right: true }
        implicitHeight: frame.contentInset
        exclusiveZone: frame.barVisible && frame.barPosition === "top" ? frame.barHeight + frame.barClearance : frame.contentInset
        color: "transparent"
        focusable: false
        mask: Region {}
    }

    PanelWindow {
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "spectrum-frame-reservation"
        visible: frame.visible
        screen: frame.targetScreen
        anchors { top: true; bottom: true; left: true }
        implicitWidth: frame.contentInset
        exclusiveZone: frame.barVisible && frame.barPosition === "left" ? 52 + frame.barClearance : frame.contentInset
        color: "transparent"
        focusable: false
        mask: Region {}
    }

    PanelWindow {
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "spectrum-frame-reservation"
        visible: frame.visible
        screen: frame.targetScreen
        anchors { top: true; bottom: true; right: true }
        implicitWidth: frame.contentInset
        exclusiveZone: frame.barVisible && frame.barPosition === "right" ? 52 + frame.barClearance : frame.contentInset
        color: "transparent"
        focusable: false
        mask: Region {}
    }

    PanelWindow {
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "spectrum-frame-reservation"
        visible: frame.visible
        screen: frame.targetScreen
        anchors { bottom: true; left: true; right: true }
        implicitHeight: frame.contentInset
        exclusiveZone: frame.barVisible && frame.barPosition === "bottom" ? frame.barHeight + frame.barClearance : frame.contentInset
        color: "transparent"
        focusable: false
        mask: Region {}
    }

    Rectangle {
        x: frame.leftBarWidth + frame.curveRadius
        y: frame.topBarHeight - frame.thickness
        width: Math.max(0, frame.width - x - frame.rightBarWidth - frame.curveRadius)
        height: frame.thickness
        color: frame.theme.colors.surface
    }
    Rectangle {
        x: frame.leftBarWidth + frame.curveRadius
        y: frame.height - frame.bottomBarHeight
        width: Math.max(0, frame.width - x - frame.rightBarWidth - frame.curveRadius)
        height: frame.thickness
        color: frame.theme.colors.surface
    }
    Rectangle {
        x: frame.leftBarWidth - frame.thickness
        y: frame.topBarHeight + frame.curveRadius
        width: frame.thickness
        height: Math.max(0, frame.height - y - frame.bottomBarHeight - frame.curveRadius)
        color: frame.theme.colors.surface
    }
    Rectangle {
        x: frame.width - frame.rightBarWidth
        y: frame.topBarHeight + frame.curveRadius
        width: frame.thickness
        height: Math.max(0, frame.height - y - frame.bottomBarHeight - frame.curveRadius)
        color: frame.theme.colors.surface
    }
    ShellCorner {
        x: frame.leftBarWidth - frame.thickness
        y: frame.topBarHeight - frame.thickness
        frameThickness: frame.thickness
        curveRadius: frame.curveRadius
        surfaceColor: frame.theme.colors.surface
    }
    ShellCorner {
        x: frame.width - frame.rightBarWidth - frame.curveRadius
        y: frame.topBarHeight - frame.thickness
        frameThickness: frame.thickness
        curveRadius: frame.curveRadius
        surfaceColor: frame.theme.colors.surface
        mirrorX: true
    }
    ShellCorner {
        x: frame.width - frame.rightBarWidth - frame.curveRadius
        y: frame.height - frame.bottomBarHeight - frame.curveRadius
        frameThickness: frame.thickness
        curveRadius: frame.curveRadius
        surfaceColor: frame.theme.colors.surface
        mirrorX: true
        mirrorY: true
    }
    ShellCorner {
        x: frame.leftBarWidth - frame.thickness
        y: frame.height - frame.bottomBarHeight - frame.curveRadius
        frameThickness: frame.thickness
        curveRadius: frame.curveRadius
        surfaceColor: frame.theme.colors.surface
        mirrorY: true
    }
}
