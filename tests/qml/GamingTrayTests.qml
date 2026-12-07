import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell

Scope {
    FloatingWindow { id: outside; implicitWidth: 500; implicitHeight: 400; visible: true }
    QtObject {
        id: theme
        property string fontFamily: "monospace"
        property int fontSize: 13
        property var colors: ({surface:"#222222",surface_alt:"#333333",foreground:"white",muted:"gray",accent:"cyan"})
    }
    QtObject {
        id: item
        property string id: "fixture"
        property string title: "Test application"
        property string icon: ""
        property bool onlyMenu: false
        property bool hasMenu: true
        property var menu: ({})
        property int primary: 0
        property int secondary: 0
        property int scrollAmount: 0
        function activate() { primary++; }
        function secondaryActivate() { secondary++; }
        function scroll(amount, horizontal) { scrollAmount = amount; }
    }
    QtObject {
        id: menu
        property bool visible: false
        property var menu: null
        property var anchor: ({window:null,rect:{x:0,y:0}})
        function open() { visible=true; }
        function close() { visible=false; }
    }
    Shell.GamingTray {
        id: tray
        targetScreen: Quickshell.screens[0]
        theme: theme
        trayItems: [item]
        menuController: menu
        openDelay: 30
        closeDelay: 60
    }
    TestCase {
        name: "GamingTray"
        when: true
        onCompletedChanged: if (completed) {
            console.log("Gaming tray:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");
            Qt.quit();
        }
        function init() {
            menu.close();tray.gaming=false;tray.expanded=false;tray.trayItems=[item];tray.topInset=0;
            item.primary=0;item.secondary=0;item.onlyMenu=false;
            tray.gaming=true;wait(30);
            mouseMove(outside.contentItem,400,300);wait(30);
        }
        function cleanup() {
            if (qtest_results.failed) console.warn("Failed:",qtest_results.functionName);
            tray.gaming=false;menu.close();wait(30);
        }
        function test_only_game_mode_and_nonempty_tray_have_hotspot() {
            const edge=findChild(tray,"gaming-tray-hotspot-window");
            verify(tray.active && edge.visible && !tray.expanded);
            compare(edge.implicitWidth,32);compare(edge.implicitHeight,8);
            tray.gaming=false;verify(!edge.visible && !tray.expanded);
            tray.gaming=true;tray.trayItems=[];
            tryCompare(tray,"active",false);verify(!edge.visible);
        }
        function test_hover_opens_and_delayed_leave_closes() {
            const hotspot=findChild(tray,"gaming-tray-hotspot");
            mouseMove(hotspot,16,4);
            tryCompare(tray,"expanded",true,1000);
            const surface=findChild(tray,"gaming-tray-surface");
            mouseMove(hotspot,hotspot.width+80,hotspot.height+80);
            mouseMove(surface,20,20);wait(100);verify(tray.expanded);
            mouseMove(surface,surface.width+80,surface.height+80);
            tryCompare(tray,"expanded",false,1000);
        }
        function test_menu_holds_open_and_game_mode_exit_closes_menu() {
            tray.expanded=true;menu.open();
            tray.updateHover();wait(150);verify(tray.expanded);
            menu.close();tray.updateHover();
            const hotspot=findChild(tray,"gaming-tray-hotspot");
            const surface=findChild(tray,"gaming-tray-surface");
            mouseMove(hotspot,hotspot.width+80,hotspot.height+80);
            mouseMove(surface,surface.width+80,surface.height+80);
            tryCompare(tray,"expanded",false,1000);
            tray.expanded=true;menu.open();tray.gaming=false;
            verify(!tray.expanded && !menu.visible);
        }
        function test_icon_actions_and_menu_only_items() {
            tray.expanded=true;wait(30);
            const icon=findChild(findChild(tray,"gaming-tray-surface"),"gaming-tray-item-0");
            mouseClick(icon);compare(item.primary,1);
            mouseClick(icon,16,16,Qt.MiddleButton);compare(item.secondary,1);
            mouseClick(icon,16,16,Qt.RightButton);verify(menu.visible);compare(menu.menu,item.menu);
            menu.close();item.onlyMenu=true;mouseClick(icon);
            verify(menu.visible);compare(item.primary,1);
        }
        function test_wrapping_and_status_offset() {
            tray.trayItems=Array(10).fill(item);
            tryCompare(tray,"columns",8);
            compare(tray.shelfWidth,314);compare(tray.shelfHeight,86);
            tray.topInset=34;tray.expanded=true;
            verify(findChild(tray,"gaming-tray-shelf-window").visible);
        }
    }
}
