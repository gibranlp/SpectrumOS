import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell

Scope {
    Shell.EvolutionCalendarState {
        id: state
        month: "2026-11"
        backendDir: Quickshell.env("SPECTRUM_CALENDAR_FIXTURE")
    }
    SignalSpy { id: launched; target:state; signalName:"launchRequested" }
    TestCase {
        name:"EvolutionCalendarState"
        when:true
        onCompletedChanged: if (completed) { console.log("Calendar integration UI:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit(); }
        function init() { tryCompare(state,"busy",false,5000); }
        function test_01_load_sources_and_events() {
            state.active=true;
            tryVerify(()=>state.loaded && state.available && !state.busy,5000);
            compare(state.calendars.length,1);
            compare(state.events[0].date,"2026-11-24");
        }
        function test_02_source_selection_and_open_route() {
            state.select("work",false);
            tryVerify(()=>!state.busy && !state.calendars[0].selected,5000);
            compare(state.events.length,0);
            state.select("work",true);
            tryVerify(()=>!state.busy && state.events.length===1,5000);
            state.openEvent(state.events[0]);
            tryCompare(launched,"count",1,5000);
            verify(launched.signalArguments[0][0].startsWith("calendar:?"));
            tryCompare(state,"busy",false,5000);
        }
        function test_03_late_month_result_is_discarded() {
            state.month="2026-10";
            tryCompare(state,"busy",true,5000);
            state.month="2026-11";
            tryVerify(()=>!state.busy && state.events.length===1 && state.events[0].date==="2026-11-24",5000);
        }
        function test_04_closed_dashboard_drops_event_data() {
            state.active=false;
            compare(state.events.length,0);
            compare(state.poll.running,false);
        }
    }
}
