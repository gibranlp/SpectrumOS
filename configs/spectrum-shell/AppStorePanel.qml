import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel
    required property var theme
    readonly property rect panelGeometry: Qt.rect(frame.x, frame.y, frame.width, frame.height)
    required property var manager
    property bool expanded: false
    property int topInset: 8
    property int sideInset: 8
    signal closeRequested()
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-app-store"
    anchors { top:true; bottom:true; left:true; right:true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: panel; enabled: expanded && !manager.authenticating }
    EscapeDismissal { active:panel.expanded && !panel.manager.authenticating; onDismissed:panel.closeRequested() }
    Connections { target:panel.manager; function onInstallationRequested() { if (panel.expanded) panel.closeRequested(); } }
    onExpandedChanged: if (expanded) { manager.refresh(); contentLoader.ensureLoaded(); Qt.callLater(() => { if (expanded && contentLoader.item) contentLoader.item.focusInitial(); }); }
    MouseArea { anchors.fill:parent; visible:panel.expanded; onClicked:panel.closeRequested() }
    DockedSurface {
        fullHeightSide: "left"
        dockTheme: panel.theme
        dockMonitor: panel.screen ? panel.screen.name : ""
        id: frame
        objectName: "app-store-frame"
        undockedWidth: 1040
        undockedHeight: availableHeight
        radius:32
        color: panel.theme.colors.surface
        transform: ShellMotion {
            id:motion; surface:frame; expanded:panel.expanded; edge:"top"
            animationsEnabled:panel.theme.animationsEnabled !== false
            bounceEnabled:panel.theme.widgetBounceEnabled !== false
            viewportWidth:panel.width; viewportHeight:panel.height
        }
        MouseArea { anchors.fill:parent }
        ColumnLayout {
            anchors.fill:parent; anchors.margins:22; spacing:12
            RowLayout {
                Layout.fillWidth:true
                Text {
                    text:qsTranslate("Spectrum", "APP STORE"); color:panel.theme.colors.foreground
                    font { family:panel.theme.fontFamily; pixelSize:panel.theme.fontSize+8; bold:true }
                }
                Item { Layout.fillWidth:true }
                ShellButton {
                    label:"✕"; fontFamily:panel.theme.fontFamily; fontSize:panel.theme.fontSize
                    backgroundColor:panel.theme.colors.surface_alt; foregroundColor:panel.theme.colors.foreground
                    onClicked:panel.closeRequested()
                }
            }
            CachedContent {
                id: contentLoader
                requested: panel.expanded
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: AppStoreContent {
                    id:content; Layout.fillWidth:true; Layout.fillHeight:true; theme:panel.theme; manager:panel.manager
                    onRouteRequested: route => { panel.closeRequested(); Quickshell.execDetached([panel.theme.backend("spectrum-shell-open"), route]); }
                }
            }
        }
    }
}
