import QtQuick
import QtTest
import "../../configs/spectrum-shell" as Shell

TestCase {
    id: tests
    name: "BarExtras"
    visible: true
    width: 440; height: 1400
    when: windowShown
    QtObject {
        id: theme
        property var colors: ({foreground:"#eeeeee",background:"#111111",surface:"#222222",surface_alt:"#333333",accent:"#66ccee",muted:"#aaaaaa"})
        property string fontFamily: "monospace"
        property int fontSize: 12
    }
    Shell.BarExtras { id: extras; width: parent.width; height: parent.height; theme: theme; window: null }
    SignalSpy { id: chosen; target: extras; signalName: "chosen" }
    SignalSpy { id: closed; target: extras; signalName: "closeRequested" }
    function init() { extras.multimedia = false; extras.detailed = false; chosen.clear(); closed.clear(); extras.activate(); }
    function actionButton(action) {
        const list = findChild(extras, "bar-extras-results");
        const index = extras.filteredActions.findIndex(item => item.action === action);
        verify(index >= 0);
        list.currentIndex = index;
        list.positionViewAtIndex(index, ListView.Contain);
        tryVerify(() => list.itemAtIndex(index) !== null);
        return list.itemAtIndex(index);
    }
    function test_every_row_displays_shortcut_or_unassigned() {
        for (const entry of extras.actions) {
            const row = actionButton(entry.action);
            const label = findChild(row, "bar-extra-shortcut-" + entry.action);
            verify(label !== null && label.visible);
            compare(label.text, entry.shortcut || "Not assigned");
            verify(label.text.length > 0);
        }
    }
    function test_search_keyboard_navigation_and_escape() {
        const query = findChild(extras, "bar-extras-search");
        const list = findChild(extras, "bar-extras-results");
        tryCompare(query, "activeFocus", true);
        query.text = "ScReEn";
        tryCompare(list, "count", 2);
        compare(extras.filteredActions.map(item => item.label).join("|"), extras.filteredActions.map(item => item.label).sort((a,b) => a.localeCompare(b)).join("|"));
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 1);
        keyClick(Qt.Key_Return);
        compare(chosen.signalArguments[0][0], extras.filteredActions[1].action);
        query.text = "no_such_widget";
        tryCompare(list, "count", 0);
        chosen.clear();
        keyClick(Qt.Key_Return);
        compare(chosen.count, 0);
        keyClick(Qt.Key_Escape);
        compare(query.text, "");
        compare(list.count, extras.actions.length);
        compare(closed.count, 0);
        keyClick(Qt.Key_Escape);
        compare(closed.count, 1);
    }
    function test_detailed_menu_preserves_secondary_widgets() {
        extras.detailed = true;
        const actions = extras.actions.map(item => item.action);
        for (const action of ["questline", "updates", "time", "screenshot", "recorder", "audio-recorder", "ukvm"])
            verify(actions.includes(action), action + " must remain available in More");
        for (const action of ["favorites", "breaks", "brightness", "weather", "keep-awake", "audio", "battery", "displays", "typography", "network", "bluetooth", "notifications"])
            verify(!actions.includes(action), action + " stays on the bar");
        compare(new Set(actions).size, actions.length);
        waitForRendering(extras);
        const button = actionButton("dashboard");
        mouseClick(button, button.width / 2, button.height / 2);
        compare(chosen.signalArguments[0][0], "dashboard");
    }
    function test_timer_and_screenshot_in_every_menu_data() {
        return ["standard", "minimal", "detailed", "multimedia", "gaming"].map(profile => ({tag: profile, profile: profile}));
    }
    function test_timer_and_screenshot_in_every_menu(data) {
        extras.detailed = data.profile === "detailed";
        extras.multimedia = data.profile === "multimedia";
        const entries = extras.actions.filter(item => item.action === "timer");
        compare(entries.length, 1);
        compare(entries[0].shortcut, "Super+Ctrl+T");
        waitForRendering(extras);
        const button = actionButton("timer");
        verify(button && button.visible && button.enabled);
        mouseClick(button, button.width / 2, button.height / 2);
        compare(chosen.signalArguments[0][0], "timer");
        const screenshot = actionButton("screenshot");
        verify(screenshot && screenshot.visible && screenshot.enabled);
        compare(extras.filteredActions.map(item => item.label).join("|"), extras.filteredActions.map(item => item.label).sort((a,b) => a.localeCompare(b)).join("|"));
        chosen.clear();
        mouseClick(screenshot, screenshot.width / 2, screenshot.height / 2);
        compare(chosen.count, 1);
        compare(chosen.signalArguments[0][0], "screenshot");
    }
    function test_actions_data() {
        return ["spectrumdrop", "appimages", "time", "brightness", "displays", "mouse", "typography", "control", "session"].map(action => ({tag:action, action:action}));
    }
    function test_actions(data) {
        const button = actionButton(data.action);
        verify(button !== null);
        verify(button.visible && button.enabled);
        verify(button.x >= 0 && button.x + button.width <= extras.width);
        mouseClick(button, button.width / 2, button.height / 2);
        compare(chosen.count, 1);
        compare(chosen.signalArguments[0][0], data.action);
    }
}
