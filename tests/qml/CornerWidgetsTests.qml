import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell
Scope {
    QtObject {
        id: theme
        property string barPosition: "top"
        property string barStyle: "full"
        property string barProfile: "standard"
        property var barProfiles: ({})
        property bool gamingActive: false
        property bool animationsEnabled: false
        property bool widgetBounceEnabled: true
        property int panelTopInset: 34
        property int panelLeftInset: 0
        property int fontSize: 13
        property string fontFamily: "sans-serif"
        property string actionError: ""
        property var colors: ({surface:"#222222",surface_alt:"#333333",foreground:"#eeeeee",muted:"#aaaaaa",accent:"#66ccee"})
        function barHeightForMonitor(name) { return barProfile === "detailed" ? 60 : 34; }
    }
    QtObject { id: manager; signal favoriteOpened()
        signal installationRequested()
        function persist() {} }
    Shell.ControlCenter { id: control; theme: theme; screen: Quickshell.screens[0] }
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
        function test_weather_picker_stays_on_narrow_screen() {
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
            for (const panel of [control,notifications,store,favorites,screenshot]) {
                const rect = panel.panelGeometry;
                compare(rect.y, top);
                if ([control,store,favorites].includes(panel))
                    compare(rect.x, shown && data.edge === "left" ? 52 : 0);
                else compare(rect.x + rect.width, panel.width - right);
                if (panel !== screenshot) compare(rect.y + rect.height, panel.height - bottom);
                verify(rect.y + rect.height <= panel.height - bottom);
            }
            compare(control.motionEdge, "left");
            weatherBar.weatherPickerAnchor = Qt.rect(800 - right - 440, top, 440, 500);
            verify(picker.besideWeatherFits);
            const selection = picker.panelGeometry;
            verify(selection.x >= 8);
            compare(selection.x + selection.width + 12, weatherBar.weatherPickerAnchor.x);
            compare(selection.y, top);
            verify(selection.y + selection.height <= picker.height - 12);
        }
    }
}
