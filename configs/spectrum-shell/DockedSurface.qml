import QtQuick

ShellSurface {
    id: dock
    required property var dockTheme
    leftFrameThickness: dockTheme.gamingActive === true ? 0 : 8
    rightFrameThickness: dockTheme.gamingActive === true ? 0 : 8
    property bool dockEnabled: true
    property string fullHeightSide: ""
    readonly property bool fullHeight: fullHeightSide === "left" || fullHeightSide === "right"
    property bool bottomCentered: false
    property bool bottomFullWidth: false
    readonly property bool spansBottom: bottomCentered && bottomFullWidth
    property bool rightCentered: false
    property string dockMonitor: ""
    readonly property string monitorProfile: dockTheme.barProfiles && dockTheme.barProfiles[dockMonitor] || dockTheme.barProfile || "standard"
    property real undockedX: 0
    property real undockedY: 0
    property real undockedWidth: 0
    property real undockedHeight: 0
    property bool undockedAttachTop: false
    property bool undockedAttachBottom: false
    property bool undockedAttachLeft: false
    property bool undockedAttachRight: false
    property real viewportWidth: parent ? parent.width : 0
    property real viewportHeight: parent ? parent.height : 0
    readonly property string position: dockTheme.barPosition || "left"
    readonly property bool topRight: dockEnabled && !fullHeight && !bottomCentered && !rightCentered
    readonly property bool barVisible: dockTheme.gamingActive !== true && (dockTheme.barProfiles ? !["minimal", "gaming"].includes(monitorProfile) : dockTheme.barVisible !== false)
    property real barHeight: dockTheme.barHeightForMonitor ? dockTheme.barHeightForMonitor(dockMonitor) : 34
    readonly property real topInset: position === "top" && barVisible ? barHeight : dockTheme.gamingActive ? 0 : 8
    readonly property real bottomInset: position === "bottom" && barVisible ? barHeight : dockTheme.gamingActive ? 0 : 8
    readonly property real leftInset: position === "left" && barVisible ? 52 : 0
    readonly property real rightInset: position === "right" && barVisible ? 52 : 0
    readonly property string motionEdge: fullHeight ? fullHeightSide : rightCentered ? "right" : bottomCentered ? "bottom" : topRight ? "top" : ""
    readonly property real availableWidth: Math.max(0, viewportWidth - leftInset - rightInset - 16)
    readonly property real availableHeight: Math.max(0, viewportHeight - topInset - bottomInset)
    width: spansBottom ? Math.max(0, viewportWidth - leftInset - rightInset) : fullHeight || topRight ? Math.min(undockedWidth, availableWidth)
        : bottomCentered || rightCentered ? Math.min(undockedWidth, Math.max(0, viewportWidth - (bottomCentered ? leftInset : 0) - rightInset - 16)) : undockedWidth
    height: fullHeight ? availableHeight : topRight ? Math.min(undockedHeight, availableHeight)
        : bottomCentered || rightCentered ? Math.min(undockedHeight, Math.max(0, viewportHeight - bottomInset - 8)) : undockedHeight
    x: spansBottom ? leftInset : fullHeightSide === "left" ? leftInset : fullHeight || topRight || rightCentered ? viewportWidth - width - rightInset : bottomCentered ? (viewportWidth + leftInset - rightInset - width) / 2 : undockedX
    y: fullHeight || topRight ? topInset : rightCentered ? (viewportHeight - height) / 2 : bottomCentered ? viewportHeight - height - bottomInset : undockedY
    attachTop: fullHeight || topRight ? true : bottomCentered || rightCentered ? false : undockedAttachTop
    attachBottom: fullHeight ? true : topRight ? height >= availableHeight : rightCentered ? false : bottomCentered ? true : undockedAttachBottom
    attachLeft: spansBottom ? true : fullHeight ? fullHeightSide === "left" : topRight || bottomCentered || rightCentered ? false : undockedAttachLeft
    attachRight: spansBottom ? true : fullHeight ? fullHeightSide === "right" : topRight || rightCentered ? true : bottomCentered ? false : undockedAttachRight
    topAttachmentHeight: (fullHeight || topRight) && position === "top" && dockTheme.barStyle === "islands" ? Math.max(0, topInset - 8) : 0
    bottomAttachmentHeight: (fullHeight || bottomCentered || (topRight && attachBottom) || (!dockEnabled && undockedAttachBottom)) && position === "bottom" && dockTheme.barStyle === "islands" ? Math.max(0, bottomInset - 8) : 0
    leftEdgeInset: spansBottom && leftInset === 0 ? leftFrameThickness : 0
    leftAttachmentWidth: (fullHeightSide === "left" || spansBottom) && position === "left" && dockTheme.barStyle === "islands" ? Math.max(0, leftInset - 8) : 0
    rightAttachmentWidth: (fullHeightSide === "right" || topRight || rightCentered || spansBottom) && position === "right" && dockTheme.barStyle === "islands" ? Math.max(0, rightInset - 8) : 0
}
