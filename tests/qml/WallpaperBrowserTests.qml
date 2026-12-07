import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell

Scope {
    QtObject {
        id: theme
        property var colors: ({surface:"#222222", background:"#111111", foreground:"#eeeeee", muted:"#aaaaaa", accent:"#66ccee"})
        property string fontFamily: "sans-serif"
        property int fontSize: 14
        property string barPosition: "top"
        property string barStyle: "full"
        property bool barVisible: true
        property bool gamingActive: false
        property bool animationsEnabled: false
        property bool widgetBounceEnabled: false
        property int barLeftInset: barPosition === "left" && barVisible ? 52 : 0
    }
    Shell.WallpaperBrowser {
        id: browser
        theme: theme
        implicitWidth: 1400
        onCloseRequested: expanded = false
    }
    SignalSpy { id: applied; target: browser; signalName: "applyWallpaper" }
    SignalSpy { id: randomized; target: browser; signalName: "randomWallpaper" }
    TestCase {
        name: "AdaptiveWallpaperBrowser"
        when: true
        onCompletedChanged: if (completed) {
            console.log("Wallpaper browser:", qtest_results.passCount, "passed", qtest_results.failCount, "failed");
            Qt.quit();
        }
        function collection(count) {
            return {wallpapers:Array.from({length:count}, (_,index) => ({token:"wallpaper-"+index, path:Quickshell.env("SPECTRUM_WALLPAPER_TEST_IMAGE"), current:index === 1}))};
        }
        function init() {
            browser.expanded = false;
            theme.barPosition = "top";
            theme.barStyle = "full";
            theme.barVisible = true;
            theme.gamingActive = false;
            theme.animationsEnabled = false;
            theme.fontSize = 14;
            browser.implicitWidth = 1400;
            tryCompare(browser, "width", 1400);
            surface().viewportWidth = Qt.binding(() => browser.width);
            browser.catalog = collection(1);
            applied.clear(); randomized.clear();
            browser.open();
            wait(30);
        }
        function surface() { return findChild(browser,"wallpaper-surface"); }
        function corners() { return Array.from(surface().children).filter(item => item.curveRadius !== undefined && item.mirrorY !== undefined && item.visible); }
        function test_grows_with_count_and_returns_to_compact_size() {
            try {
            const compact = browser.panelGeometry.width;
            verify(compact < 500);
            verify(!browser.fillsScreenWidth);
            browser.catalog = collection(4);
            verify(browser.panelGeometry.width > compact);
            compare(browser.panelGeometry.width, browser.desiredStripWidth);
            verify(!browser.fillsScreenWidth);
            browser.catalog = collection(30);
            compare(browser.panelGeometry.width, browser.width);
            verify(browser.fillsScreenWidth);
            browser.catalog = collection(1);
            compare(browser.panelGeometry.width, compact);
            verify(!surface().attachLeft && !surface().attachRight);
            compare(corners().length, 2);
            verify(corners().every(corner => corner.y >= 0));
            } catch (error) { console.warn("test_grows_with_count_and_returns_to_compact_size",error.message,String(error.stack)); throw error; }
        }
        function test_full_width_top_corner_joins_data() {
            const cases = [];
            for (const position of ["top","bottom","left","right"])
                for (const style of ["full","islands"])
                    cases.push({tag:position+"-"+style,position:position,style:style});
            return cases;
        }
        function test_full_width_top_corner_joins(data) {
            try {
            theme.barPosition = data.position;
            theme.barStyle = data.style;
            browser.catalog = collection(30);
            const dock = surface();
            const left = data.position === "left" ? 52 : 0;
            const right = data.position === "right" ? 52 : 0;
            compare(dock.x, left);
            compare(dock.width, browser.width - left - right);
            verify(dock.attachLeft && dock.attachRight && dock.attachBottom && !dock.attachTop);
            compare(dock.motionEdge, "bottom");
            compare(corners().length, 2);
            verify(corners().every(corner => corner.y < 0));
            compare(dock.leftAttachmentWidth, data.style === "islands" && left ? 44 : 0);
            compare(dock.rightAttachmentWidth, data.style === "islands" && right ? 44 : 0);
            const list = findChild(browser,"wallpaper-thumbnails");
            verify(list.contentWidth > list.width);
            } catch (error) { console.warn("test_full_width_top_corner_joins",error.message,String(error.stack)); throw error; }
        }
        function test_resizing_and_curve_clearance_trigger_full_width() {
            try {
            browser.catalog = collection(2);
            verify(!browser.fillsScreenWidth);
            surface().viewportWidth = 600;
            verify(browser.desiredStripWidth < 600);
            verify(browser.fillsScreenWidth);
            compare(browser.panelGeometry.width, 600);
            surface().viewportWidth = 1400;
            verify(!browser.fillsScreenWidth);
            compare(browser.panelGeometry.width, browser.desiredStripWidth);
            } catch (error) { console.warn("test_resizing_and_curve_clearance_trigger_full_width",error.message,String(error.stack)); throw error; }
        }
        function test_empty_collection_and_large_font_fit() {
            try {
            browser.catalog = collection(0);
            verify(browser.panelGeometry.width >= 300);
            theme.fontSize = 28;
            const button = findChild(browser,"wallpaper-random-button");
            const label = findChild(browser,"wallpaper-random-label");
            tryVerify(() => button.width >= label.implicitHeight + 24);
            tryVerify(() => button.height >= label.implicitWidth + 20);
            surface().viewportWidth = 420;
            verify(browser.panelGeometry.width <= 420);
            } catch (error) { console.warn("test_empty_collection_and_large_font_fit",error.message,String(error.stack),"dimensions",browser.randomButtonWidth,findChild(browser,"wallpaper-random-button").width,findChild(browser,"wallpaper-random-button").height,findChild(browser,"wallpaper-random-label").implicitHeight,findChild(browser,"wallpaper-random-label").implicitWidth); throw error; }
        }
        function test_minimal_and_gaming_occupy_available_width() {
            try {
            theme.barPosition = "right";
            theme.barVisible = false;
            browser.catalog = collection(30);
            compare(browser.panelGeometry.x, 0);
            compare(browser.panelGeometry.width, browser.width);
            theme.gamingActive = true;
            compare(browser.panelGeometry.y + browser.panelGeometry.height, browser.height);
            compare(surface().leftFrameThickness, 0);
            compare(surface().rightFrameThickness, 0);
            } catch (error) { console.warn("test_minimal_and_gaming_occupy_available_width",error.message,String(error.stack)); throw error; }
        }
        function test_selection_and_random_action_still_work() {
            try {
            browser.catalog = collection(4);
            browser.open();
            const list = findChild(browser,"wallpaper-thumbnails");
            compare(list.currentIndex, 1);
            const previous = list.currentItem;
            compare(findChild(previous, "wallpaper-selection-shape").selection, 1);
            const thumbnailWidth = previous.width;
            browser.moveSelection(1);
            compare(findChild(previous, "wallpaper-selection-shape").selection, 0);
            compare(findChild(list.currentItem, "wallpaper-selection-shape").selection, 1);
            compare(list.currentItem.width, thumbnailWidth);
            browser.applySelection();
            compare(applied.signalArguments[0][0], "wallpaper-2");
            const random = findChild(browser,"wallpaper-random-button");
            mouseClick(random, random.width/2, random.height/2);
            compare(randomized.count, 1);
            } catch (error) { console.warn("test_selection_and_random_action_still_work",error.message,String(error.stack)); throw error; }
        }
        function test_click_shows_corner_transition_before_applying() {
            browser.catalog = collection(3);
            browser.open();
            const list = findChild(browser, "wallpaper-thumbnails");
            const previous = findChild(list.currentItem, "wallpaper-selection-shape");
            const next = list.itemAtIndex(2);
            verify(next);
            const shape = findChild(next, "wallpaper-selection-shape");
            theme.animationsEnabled = true;
            mouseClick(next, next.width / 2, next.height / 2);
            compare(list.currentIndex, 2);
            compare(applied.count, 0);
            tryVerify(() => shape.selection > 0 && shape.selection < 1 && previous.selection > 0 && previous.selection < 1);
            compare(applied.count, 0);
            tryCompare(applied, "count", 1);
            compare(applied.signalArguments[0][0], "wallpaper-2");
            tryCompare(shape, "selection", 1);
            tryCompare(previous, "selection", 0);
        }
        function test_selection_centers_until_gallery_edges() {
            browser.catalog = collection(30);
            browser.open();
            wait(30);
            const list = findChild(browser, "wallpaper-thumbnails");
            const selectedCenter = () => list.currentItem.mapToItem(list, list.currentItem.width / 2, 0).x;
            browser.moveSelection(10);
            compare(list.currentIndex, 11);
            fuzzyCompare(selectedCenter(), list.width / 2, 1);
            browser.moveSelection(1);
            fuzzyCompare(selectedCenter(), list.width / 2, 1);
            browser.moveSelection(30);
            compare(list.currentIndex, 29);
            fuzzyCompare(selectedCenter(), list.width - list.currentItem.width / 2, 1);
            browser.moveSelection(-1);
            fuzzyCompare(selectedCenter(), list.width - list.currentItem.width * 1.5 - list.spacing, 1);
            browser.moveSelection(-30);
            compare(list.currentIndex, 0);
            fuzzyCompare(selectedCenter(), list.currentItem.width / 2, 1);
            browser.moveSelection(1);
            fuzzyCompare(selectedCenter(), list.currentItem.width * 1.5 + list.spacing, 1);
        }
    }
}
