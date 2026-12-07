import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell

Scope {
    QtObject {
        id: theme
        property var colors: ({surface: "#222222", surface_alt: "#333333", background: "#111111", foreground: "#eeeeee", muted: "#aaaaaa", accent: "#66ccee"})
        property string fontFamily: "sans-serif"
        property int fontSize: 14
        property bool animationsEnabled: false
        property bool widgetBounceEnabled: false
        property bool gamingActive: false
    }
    Shell.Launcher { id: launcher; theme: theme }
    TestCase {
        name: "LauncherCatalog"
        function test_zz_file_actions_preview_and_copy_keep_search_open() {
            try {
            launcher.expanded=true;
            const query=findChild(launcher,"unified-search-query");
            query.text="file-fixture";
            tryVerify(()=>launcher.selectedResult !== null && launcher.selectedResult.kind === "file",4000);
            const actions=findChild(launcher,"unified-action-buttons");
            tryCompare(actions,"count",5,2000);
            const copy=actions.itemAt(3);verify(copy.visible);
            mouseClick(copy);wait(100);verify(launcher.expanded);
            const preview=actions.itemAt(1);
            mouseClick(preview);
            tryVerify(()=>launcher.previewData !== null,3000);
            compare(launcher.previewData.text,"Preview body");
            verify(launcher.expanded);
            launcher.previewData=null;
            mouseClick(actions.itemAt(0));
            compare(launcher.expanded,false);
            wait(150);
            } catch(error) { console.warn("file_actions",error.message,String(error.stack));throw error; }
        }
        when: true
        onCompletedChanged: if (completed) {
            console.log("Launcher catalog:", qtest_results.passCount, "passed", qtest_results.failCount, "failed");
            Qt.quit();
        }
        function test_launch_command_preserves_arguments_and_captures_before_delay() {
            const command = Shell.ApplicationLaunch.dispatchCommand(["uwsm", "app", "--", "a'b $HOME `id` ]=] é.desktop"], 380);
            verify(command.startsWith("hl.dsp.exec_cmd([==[sleep 0.380; exec "));
            verify(command.includes("'a'\\''b $HOME `id` ]=] é.desktop'"));
            verify(command.endsWith("]==])"));
        }
        function test_removal_updates_open_launcher_and_unchanged_catalog_is_stable() {
            compare(launcher.applicationEntries.length, 0);
            launcher.expanded = true;
            tryVerify(() => launcher.applicationEntries.some(entry => entry.id === "spectrum-launcher-fixture"), 4000);
            const previous = launcher.applicationEntries;
            wait(2300);
            verify(launcher.applicationEntries === previous);
            Quickshell.execDetached(["/usr/bin/rm", "--", Quickshell.env("SPECTRUM_LAUNCHER_TEST_ENTRY")]);
            tryVerify(() => !launcher.applicationEntries.some(entry => entry.id === "spectrum-launcher-fixture"), 4000);
            launcher.expanded = false;
        }
        function test_reopening_launcher_resets_to_all_sources() {
            launcher.expanded = true;
            const scope = findChild(launcher, "unified-search-scope");
            scope.currentIndex = launcher.scopeIds.indexOf("file");
            compare(launcher.searchScope, "file");
            launcher.expanded = false;
            launcher.expanded = true;
            compare(launcher.searchScope, "all");
            launcher.expanded = false;
        }
        function test_unified_apps_stay_first_after_other_sources_arrive() {
            try {
            launcher.expanded = true;
            const query = findChild(launcher, "unified-search-query");
            const results = findChild(launcher, "unified-search-results");
            tryVerify(() => launcher.applicationEntries.some(item => item.id === "telegram-fixture"), 4000);
            query.text = "telegram";
            tryVerify(() => results.count > 0 && results.currentItem !== null);
            compare(results.currentItem.entry.kind, "application");
            compare(results.currentItem.entry.id, "telegram-fixture");
            tryCompare(launcher, "submittedQuery", "telegram", 4000);
            tryVerify(() => launcher.searchResults.length === 2, 4000);
            compare(results.count, 3);
            compare(results.currentItem.entry.kind, "application");
            compare(results.currentItem.entry.id, "telegram-fixture");
            launcher.expanded = false;
            } catch (error) { console.warn("test_unified_apps_stay_first_after_other_sources_arrive", error.message, String(error.stack)); throw error; }
        }
        function test_unified_favorites_keyboard_and_browser_icon_activation() {
            try {
            launcher.expanded = true;
            const query = findChild(launcher, "unified-search-query");
            query.text = "browser-fixture";
            tryVerify(() => launcher.favoriteSelected && launcher.favoriteBrowsers.length === 2, 4000);
            compare(launcher.favoriteBrowserChoices[0].id, "firefox.desktop");
            compare(launcher.selectedBrowserIndex, 0);
            tryCompare(query, "activeFocus", true);
            keyClick(Qt.Key_Right);
            compare(launcher.selectedBrowserIndex, 1);
            keyClick(Qt.Key_Left);
            compare(launcher.selectedBrowserIndex, 0);
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Return);
            compare(launcher.expanded, false);
            wait(250);
            launcher.expanded = true;
            query.text = "browser-fixture";
            tryVerify(() => launcher.favoriteSelected, 4000);
            compare(launcher.selectedBrowserIndex, 0);
            const results = findChild(launcher, "unified-search-results");
            const flow = findChild(results.currentItem, "unified-favorite-browser-choices");
            const firefox = Array.from(flow.children).find(item => item.objectName === "unified-favorite-browser-firefox.desktop");
            verify(firefox !== undefined && firefox.selected);
            verify(Qt.colorEqual(firefox.backgroundColor, theme.colors.accent));
            firefox.clicked();
            compare(launcher.expanded, false);
            wait(250);
            } catch (error) { console.warn("test_unified_favorites_keyboard_and_browser_icon_activation", error.message, String(error.stack)); throw error; }
        }
        function test_unified_search_discards_late_results_and_supports_scope() {
            try {
            launcher.expanded = true;
            const query = findChild(launcher,"unified-search-query");
            const scope = findChild(launcher,"unified-search-scope");
            verify(query !== null && scope !== null);
            query.text="old";
            wait(250);
            query.text="new";
            tryVerify(()=>launcher.searchResults.length===1 && launcher.searchResults[0].name==="new result",5000);
            const tools = Array.from(scope.children).find(item => item.objectName === "unified-search-source-tool");
            const all = Array.from(scope.children).find(item => item.objectName === "unified-search-source-all");
            verify(tools !== undefined && all !== undefined);
            tools.clicked();
            tryCompare(launcher,"submittedScope","tool",5000);
            compare(launcher.searchScope,"tool");
            verify(tools.selected && !all.selected);
            verify(Qt.colorEqual(tools.backgroundColor,theme.colors.accent));
            verify(Qt.colorEqual(all.backgroundColor,theme.colors.surface_alt));
            const previousColors = theme.colors;
            theme.colors = Object.assign({},theme.colors,{accent:"#dd88aa",surface_alt:"#443355"});
            verify(Qt.colorEqual(tools.backgroundColor,"#dd88aa"));
            verify(Qt.colorEqual(all.backgroundColor,"#443355"));
            theme.colors = previousColors;
            all.clicked();
            compare(launcher.searchScope,"all");
            launcher.expanded=false;
            compare(launcher.searchResults.length,0);
            } catch (error) { console.warn("Unified search source controls:",error.message,String(error.stack)); throw error; }
        }
    }
}
