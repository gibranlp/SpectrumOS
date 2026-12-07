import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell
import "../../configs/spectrum-shell/ShellPalette.js" as ShellPalette
Scope {
    QtObject {
        id: theme
        property string barPosition: "top"
        property string barStyle: "full"
        property string barProfile: "standard"
        property var barProfiles: ({})
        property bool gamingActive: false
        property var gamingOptions: ({})
        property bool animationsEnabled: false
        property bool widgetBounceEnabled: true
        property bool igorEnabled: false
        property int panelTopInset: 34
        property int panelLeftInset: 0
        property int fontSize: 13
        property string fontFamily: "sans-serif"
        property string actionError: ""
        property bool actionBusy: false
        property var overview: ({hyprland: {layout: "dwindle", gaps: "balanced"}})
        property var workspaceIcons: ({sets: []})
        property bool desktopLogoEnabled: false
        property string desktopLogoCorner: "top-left"
        property var gamingStatus: ({error: "", active: false})
        property var colors: ({background:"#19191d",surface:"#222222",surface_alt:"#333333",foreground:"#eeeeee",muted:"#aaaaaa",accent:"#66ccee"})
        function barHeightForMonitor(name) { return barProfile === "detailed" ? 60 : 34; }
    }
    QtObject { id: manager; signal favoriteOpened()
        signal installationRequested()
        function persist() {} }
    Shell.ControlCenter { id: control; theme: theme; screen: Quickshell.screens[0] }
    SignalSpy { id: wallpaperRequest; target: control; signalName: "wallpapersRequested" }
    SignalSpy { id: igorVisitsRequest; target: control; signalName: "igorVisitsToggleRequested" }
    SignalSpy { id: wardrobeRequest; target: control; signalName: "igorWardrobeRequested" }
    SignalSpy { id: gamingOptionRequest; target: control; signalName: "gamingOptionSelected" }
    Shell.NotificationCenter { id: notifications; theme: theme; notificationModel: ({values:[]}); doNotDisturb: false; screen: Quickshell.screens[0] }
    Shell.AppStorePanel { id: store; theme: theme; manager: manager; screen: Quickshell.screens[0] }
    Shell.FavoritesPanel { id: favorites; theme: theme; manager: manager; screen: Quickshell.screens[0] }
    Shell.ScreenshotPanel { id: screenshot; theme: theme; targetScreen: Quickshell.screens[0] }
    QtObject {
        id: weatherBar
        property bool widgetOpen: true
        property string widgetPage: "weather"
        property rect weatherPickerAnchor: Qt.rect(360, 34, 440, 500)
    }
    Shell.PickerPanel { id: picker; theme: theme; backendDir: "/nonexistent"; sourceBar: weatherBar; anchorContext: "weather" }
    TestCase {
        name: "CornerWidgets"
        when: true
        onCompletedChanged: if (completed) {console.log("Corner widgets:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit();}
        function test_control_center_game_mode_options() {
            control.expanded = true;
            try {
                tryVerify(() => !!findChild(control, "gaming-option-list")?.itemAt(2));
                const options = findChild(control, "gaming-option-list");
                const blur = options.itemAt(2);
                const summary = findChild(control, "gaming-active-changes");
                verify(blur && summary);
                compare(options.count, 8);
                for (let index = 0; index < options.count; index++) {
                    const button = options.itemAt(index);
                    verify(button.optionEnabled);
                    compare(button.backgroundColor, control.sectionAccents.gameMode);
                }
                verify(!summary.visible);
                gamingOptionRequest.clear();
                blur.activate();
                compare(gamingOptionRequest.count, 1);
                compare(gamingOptionRequest.signalArguments[0][0], "blur");
                compare(gamingOptionRequest.signalArguments[0][1], false);
                theme.gamingOptions = {blur:false, sounds:false};
                theme.gamingActive = true;
                theme.gamingStatus = {active:true, error:"", powerApplied:true, desktopOverrides:{animations:true, transparency:true}};
                verify(!blur.optionEnabled);
                verify(blur.enabled);
                compare(blur.backgroundColor, theme.colors.surface_alt);
                compare(blur.foregroundColor, theme.colors.muted);
                blur.activate();
                compare(gamingOptionRequest.count, 2);
                compare(gamingOptionRequest.signalArguments[1][1], true);
                verify(summary.visible);
                verify(summary.text.includes("Use Performance power profile"));
                verify(!summary.text.includes("Turn off window blur"));
                verify(!summary.text.includes("Mute shell notification sounds"));
            } catch (error) {
                console.warn("Game Mode options", error.message, error.stack);
                throw error;
            } finally {
                theme.gamingOptions = {};
                theme.gamingStatus = {active:false, error:""};
                theme.gamingActive = false;
                control.expanded = false;
            }
        }
        function test_control_center_wallpaper_and_igor_controls() {
            control.expanded = true;
            try {
                const wallpaper = findChild(control, "control-choose-wallpaper");
                const visits = findChild(control, "control-igor-visits");
                const wardrobe = findChild(control, "control-igor-wardrobe");
                verify(wallpaper && visits && wardrobe);
                wallpaper.activate();
                compare(wallpaperRequest.count, 1);
                verify(!visits.enabled && !wardrobe.enabled);
                control.igorAvailable = true;
                verify(visits.label.endsWith("Off"));
                visits.activate();
                compare(igorVisitsRequest.count, 1);
                theme.igorEnabled = true;
                verify(visits.label.endsWith("On"));
                wardrobe.activate();
                compare(wardrobeRequest.count, 1);
            } finally {
                control.expanded = false;
                control.igorAvailable = false;
                theme.igorEnabled = false;
            }
        }
        function test_control_center_section_accents() {
            const original = theme.colors;
            try {
                const palette = Object.assign({}, original, {
                    background: "#19191d", accent: "#7381a9", accent_alt: "#a9887b",
                    success: "#78dba9", warning: "#f2c66d", error: "#ff8c9a"
                });
                theme.colors = ShellPalette.withFeatureAccents(palette);
                control.expanded = true;
                const first = Object.values(control.sectionAccents);
                compare(new Set(first).size, 13);
                const bounce = findChild(control, "widgetBounceToggle");
                const gameMode = findChild(control, "gamemodeToggle");
                verify(bounce && gameMode);
                compare(String(bounce.backgroundColor), control.sectionAccents.widgetBounce);
                compare(String(gameMode.foregroundColor), control.sectionAccents.gameMode);
                theme.colors = ShellPalette.withFeatureAccents(Object.assign({}, palette, {
                    accent: "#995a98", accent_alt: "#6190bb", error: "#ffaba0"
                }));
                verify(Object.values(control.sectionAccents).every((color, index) => color !== first[index]));
                compare(String(bounce.backgroundColor), control.sectionAccents.widgetBounce);
                compare(String(gameMode.foregroundColor), control.sectionAccents.gameMode);
            } finally {
                control.expanded = false;
                theme.colors = original;
            }
        }
        function test_weather_picker_stays_on_narrow_screen() {
            theme.barPosition = "top";
            picker.implicitWidth = 500;
            tryCompare(picker, "width", 500);
            weatherBar.weatherPickerAnchor = Qt.rect(60, 34, 440, 500);
            verify(!picker.besideWeatherFits);
            const rect = picker.panelGeometry;
            verify(rect.x >= 8 && rect.x + rect.width <= picker.width - 8);
            picker.implicitWidth = 800;
        }
        function test_actual_surfaces_data() {
            const rows = [];
            for (const edge of ["top","bottom","left","right"])
                for (const style of ["full","islands"])
                    for (const profile of ["standard","detailed","multimedia","minimal","gaming"])
                        rows.push({tag:[edge,style,profile].join("-"),edge:edge,style:style,profile:profile});
            return rows;
        }
        function test_actual_surfaces(data) {
            theme.barPosition = data.edge; theme.barStyle = data.style; theme.barProfile = data.profile;
            const shown = !["minimal","gaming"].includes(data.profile);
            const top = shown && data.edge === "top" ? theme.barHeightForMonitor("") : 8;
            const right = shown && data.edge === "right" ? 52 : 0;
            const bottom = shown && data.edge === "bottom" ? theme.barHeightForMonitor("") : 8;
            const left = shown && data.edge === "left" ? 52 : 0;
            for (const panel of [control,notifications,store,favorites]) {
                const rect = panel.panelGeometry;
                compare(rect.y, top);
                compare(rect.y + rect.height, panel.height - bottom);
                if (panel === notifications)
                    compare(rect.x + rect.width, panel.width - right);
                else
                    compare(rect.x, left);
            }
            compare(control.motionEdge, "left");

            const atTop = data.edge === "top";
            const atLeft = data.edge === "left";
            const capture = screenshot.panelGeometry;
            if (atLeft)
                compare(capture.x, left);
            else
                compare(capture.x + capture.width, screenshot.width - right);
            if (atTop)
                compare(capture.y, top);
            else
                compare(capture.y + capture.height, screenshot.height - bottom);

            weatherBar.weatherPickerAnchor = Qt.rect(atLeft ? left : 800 - right - 440,
                atTop ? top : 600 - bottom - 500, 440, 500);
            verify(picker.besideWeatherFits);
            const selection = picker.panelGeometry;
            if (atLeft)
                compare(selection.x, left + 440 + 12);
            else
                compare(selection.x + selection.width + 12, weatherBar.weatherPickerAnchor.x);
            verify(selection.x >= 8 && selection.x + selection.width <= picker.width - 8);
            if (atTop)
                compare(selection.y, top);
            else
                compare(selection.y + selection.height, Math.min(600 - bottom, picker.height - 12));
        }
    }
}
