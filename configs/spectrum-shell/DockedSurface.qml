import QtQuick

ShellSurface {
    id: dock
    required property var dockTheme
    readonly property bool gamingDesktopHidden: (dockTheme.gamingDesktopHidden ?? dockTheme.gamingActive) === true
    leftFrameThickness: gamingDesktopHidden ? 0 : 8
    rightFrameThickness: gamingDesktopHidden ? 0 : 8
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
    readonly property bool cornerDocked: dockEnabled && !fullHeight && !bottomCentered && !rightCentered
    readonly property bool topCorner: cornerDocked && position === "top"
    readonly property bool leftCorner: cornerDocked && position === "left"
    readonly property bool barVisible: !gamingDesktopHidden && (dockTheme.barProfiles ? !["minimal", "gaming"].includes(monitorProfile) : dockTheme.barVisible !== false)
    property real barHeight: dockTheme.barHeightForMonitor ? dockTheme.barHeightForMonitor(dockMonitor) : 34
    readonly property real topInset: position === "top" && barVisible ? barHeight : gamingDesktopHidden ? 0 : 8
    readonly property real bottomInset: position === "bottom" && barVisible ? barHeight : gamingDesktopHidden ? 0 : 8
    readonly property real leftInset: position === "left" && barVisible ? 52 : 0
    readonly property real rightInset: position === "right" && barVisible ? 52 : 0
    readonly property string motionEdge: fullHeight ? fullHeightSide : rightCentered ? "right" : bottomCentered ? "bottom" : cornerDocked ? position : ""
    readonly property real availableWidth: Math.max(0, viewportWidth - leftInset - rightInset - 16)
    readonly property real availableHeight: Math.max(0, viewportHeight - topInset - bottomInset)
    readonly property int topIslandWidthBonus: topCorner && barVisible && dockTheme.barStyle === "islands" ? 32 : 0
    width: spansBottom ? Math.max(0, viewportWidth - leftInset - rightInset) : fullHeight || cornerDocked ? Math.min(undockedWidth + topIslandWidthBonus, availableWidth)
        : bottomCentered || rightCentered ? Math.min(undockedWidth, Math.max(0, viewportWidth - (bottomCentered ? leftInset : 0) - rightInset - 16)) : undockedWidth
    height: fullHeight ? availableHeight : cornerDocked ? Math.min(undockedHeight, availableHeight)
        : bottomCentered || rightCentered ? Math.min(undockedHeight, Math.max(0, viewportHeight - bottomInset - 8)) : undockedHeight
    x: spansBottom ? leftInset : fullHeightSide === "left" || leftCorner ? leftInset : fullHeight || cornerDocked || rightCentered ? viewportWidth - width - rightInset : bottomCentered ? (viewportWidth + leftInset - rightInset - width) / 2 : undockedX
    y: fullHeight || topCorner ? topInset : rightCentered ? (viewportHeight - height) / 2 : bottomCentered || cornerDocked ? viewportHeight - height - bottomInset : undockedY
    attachTop: fullHeight || topCorner ? true : cornerDocked ? height >= availableHeight : bottomCentered || rightCentered ? false : undockedAttachTop
    attachBottom: fullHeight ? true : cornerDocked ? !topCorner || height >= availableHeight : rightCentered ? false : bottomCentered ? true : undockedAttachBottom
    attachLeft: spansBottom ? true : fullHeight ? fullHeightSide === "left" : cornerDocked ? leftCorner : bottomCentered || rightCentered ? false : undockedAttachLeft
    attachRight: spansBottom ? true : fullHeight ? fullHeightSide === "right" : cornerDocked ? !leftCorner : rightCentered ? true : bottomCentered ? false : undockedAttachRight
    topAttachmentHeight: (fullHeight || cornerDocked) && position === "top" && dockTheme.barStyle === "islands" ? Math.max(0, topInset - 8) : 0
    bottomAttachmentHeight: (fullHeight || bottomCentered || (cornerDocked && attachBottom) || (!dockEnabled && undockedAttachBottom)) && position === "bottom" && dockTheme.barStyle === "islands" ? Math.max(0, bottomInset - 8) : 0
    leftEdgeInset: spansBottom && leftInset === 0 ? leftFrameThickness : 0
    leftAttachmentWidth: (fullHeightSide === "left" || leftCorner || spansBottom) && position === "left" && dockTheme.barStyle === "islands" ? Math.max(0, leftInset - 8) : 0
    rightAttachmentWidth: (fullHeightSide === "right" || cornerDocked || rightCentered || spansBottom) && position === "right" && dockTheme.barStyle === "islands" ? Math.max(0, rightInset - 8) : 0
}
