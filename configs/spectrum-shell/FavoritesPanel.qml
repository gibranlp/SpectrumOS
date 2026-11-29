import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id:panel
    required property var theme
    readonly property rect panelGeometry: Qt.rect(frame.x, frame.y, frame.width, frame.height)
    required property var manager
    property bool expanded:false
    property int topInset:8
    property int sideInset:8
    signal closeRequested()
    WlrLayershell.layer:WlrLayer.Top
    WlrLayershell.namespace:"spectrum-widget-favorites"
    anchors {top:true;bottom:true;left:true;right:true}
    exclusionMode:ExclusionMode.Ignore
    color:"transparent"
    visible:motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: panel; enabled: expanded && !manager.choosing }
    EscapeDismissal {active:panel.expanded && !panel.manager.choosing;onDismissed:panel.closeRequested()}
    Connections {target:panel.manager;function onFavoriteOpened(){if(panel.expanded)panel.closeRequested();}}
    onExpandedChanged: {
        manager.active=expanded;
        if (expanded) { manager.refresh();contentLoader.ensureLoaded();Qt.callLater(()=>{if (expanded && contentLoader.item) contentLoader.item.focusInitial();}); }
        else manager.persist();
    }
    MouseArea {anchors.fill:parent;visible:panel.expanded;onClicked:panel.closeRequested()}
    DockedSurface {
        fullHeightSide: "left"
        dockTheme: panel.theme
        dockMonitor: panel.screen ? panel.screen.name : ""
        id:frame
        objectName:"favorites-frame"
        undockedWidth: 960
        undockedHeight: availableHeight
        color:panel.theme.colors.surface;radius:32
        transform:ShellMotion {id:motion;surface:frame;expanded:panel.expanded;edge:"top";animationsEnabled:panel.theme.animationsEnabled!==false;bounceEnabled:panel.theme.widgetBounceEnabled!==false;viewportWidth:panel.screen.width;viewportHeight:panel.screen.height}
        MouseArea {anchors.fill:parent;onClicked:{}}
        ColumnLayout {
            anchors.fill:parent;anchors.margins:22;spacing:12
            RowLayout {
                Layout.fillWidth:true
                Text {text:qsTranslate("Spectrum", "FAVORITES");color:panel.theme.colors.foreground;font {family:panel.theme.fontFamily;pixelSize:panel.theme.fontSize+8;bold:true}}
                Item {Layout.fillWidth:true}
                ShellButton {label:"✕";fontFamily:panel.theme.fontFamily;fontSize:panel.theme.fontSize;backgroundColor:panel.theme.colors.surface_alt;foregroundColor:panel.theme.colors.foreground;onClicked:panel.closeRequested()}
            }
            CachedContent {
                id:contentLoader
                requested:panel.expanded
                Layout.fillWidth:true;Layout.fillHeight:true
                sourceComponent: FavoritesContent {theme:panel.theme;manager:panel.manager}
            }
        }
    }
}
