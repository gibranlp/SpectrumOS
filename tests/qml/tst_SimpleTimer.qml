import QtQuick
import QtTest
import "../../configs/spectrum-shell" as Shell

TestCase {
    name: "SimpleTimer"
    when: windowShown
    width: 680; height: 600
    visible: true
    Shell.SimpleTimerState { id: clock }
    QtObject {
        id: theme
        property string fontFamily: "monospace"
        property int fontSize: 13
        property var colors: ({surface:"#222222",surface_alt:"#333333",foreground:"#ffffff",muted:"#aaaaaa",accent:"#aa88ff",background:"#111111"})
    }
    Shell.TimerControls { id: controls; theme: theme; controller: clock; width: 640 }
    Shell.TimerStatus { id: barStatus; theme: theme; controller: clock; y: 500 }
    Shell.TimerStatus { id: cornerStatus; theme: theme; controller: clock; corner: true; y: 540 }
    SignalSpy { id: opened; target: barStatus; signalName: "openRequested" }
    SignalSpy { id: finished; target: clock; signalName: "finished" }
    function init() {
        clock.resetStopwatch(); clock.setDuration(2); controls.stopwatch = false; finished.clear(); opened.clear();
        for (const status of [barStatus, cornerStatus]) {
            status.profile = "standard"; status.barPosition = "top"; status.gaming = false; status.widgetOpen = false;
        }
    }
    function test_bar_placement_data() {
        const rows=[];
        for (const profile of ["standard","detailed","minimal","multimedia","gaming"])
            for (const position of ["top","bottom","left","right"])
                for (const gaming of [false,true])
                    rows.push({tag:profile+"-"+position+"-"+gaming,profile:profile,position:position,gaming:gaming});
        return rows;
    }
    function test_bar_placement(data) {
        clock.startCountdown();
        for (const status of [barStatus,cornerStatus]) {
            status.profile=data.profile; status.barPosition=data.position; status.gaming=data.gaming;
        }
        const corner=data.gaming || ["minimal","multimedia","gaming"].includes(data.profile) || ["left","right"].includes(data.position);
        compare(barStatus.visible,!corner);
        compare(cornerStatus.visible,corner);
        barStatus.widgetOpen=true;cornerStatus.widgetOpen=true;
        verify(!barStatus.visible && !cornerStatus.visible);
        barStatus.widgetOpen=false;cornerStatus.widgetOpen=false;
        verify(barStatus.visible || cornerStatus.visible);
    }
    function test_bar_both_clocks_click_pause_reset_and_completion() {
        verify(!barStatus.active);
        clock.startCountdown();clock.startStopwatch();
        verify(barStatus.visible);
        const countdown=findChild(barStatus,"timer-countdown-status");
        const stopwatch=findChild(barStatus,"timer-stopwatch-status");
        verify(countdown.visible && stopwatch.visible);
        barStatus.forceLayout();wait(20);
        mouseClick(countdown);tryCompare(opened,"count",1);compare(opened.signalArguments[0][0],false);
        mouseClick(stopwatch);tryCompare(opened,"count",2);compare(opened.signalArguments[1][0],true);
        wait(80);clock.pauseCountdown();clock.pauseStopwatch();
        verify(barStatus.countdownActive && barStatus.stopwatchActive);
        clock.resetCountdown();verify(!barStatus.countdownActive && barStatus.stopwatchActive);
        clock.resetStopwatch();verify(!barStatus.active);
        clock.startCountdown();clock.deadline=Date.now()-1;clock.tick();
        verify(!barStatus.active);
        compare(barStatus.timeText(3661000),"01:01:01");
        compare(barStatus.timeText(61000),"01:01");
    }
    function test_countdown_pause_resume_and_reset() {
        clock.startCountdown();
        wait(100);
        clock.pauseCountdown();
        verify(clock.countdownMs < 2000 && clock.countdownMs > 1000);
        const paused = clock.countdownMs;
        wait(100);
        compare(clock.countdownMs, paused);
        clock.startCountdown();
        verify(clock.countdownRunning);
        clock.resetCountdown();
        compare(clock.countdownMs, 2000);
        verify(!clock.countdownRunning);
    }
    function test_completion_once_and_restart() {
        clock.startCountdown();
        clock.deadline = Date.now() - 1;
        clock.tick();
        compare(finished.count, 1);
        compare(clock.countdownMs, 0);
        verify(clock.countdownFinished);
        clock.tick();
        compare(finished.count, 1);
        clock.startCountdown();
        verify(clock.countdownRunning);
        verify(!clock.countdownFinished);
    }
    function test_stopwatch_laps_pause_reset() {
        clock.startStopwatch();
        wait(80);
        clock.lap();
        wait(80);
        clock.lap();
        compare(clock.laps.length, 2);
        verify(clock.laps[1].total > clock.laps[0].total);
        verify(clock.laps[1].split > 0);
        clock.pauseStopwatch();
        const paused = clock.stopwatchMs;
        wait(80);
        compare(clock.stopwatchMs, paused);
        clock.startStopwatch();
        wait(80);
        clock.pauseStopwatch();
        verify(clock.stopwatchMs > paused);
        clock.resetStopwatch();
        compare(clock.stopwatchMs, 0);
        compare(clock.laps.length, 0);
    }
    function test_hidden_view_keeps_both_clocks_running() {
        clock.startCountdown(); clock.startStopwatch();
        controls.visible = false;
        wait(100);
        verify(clock.countdownMs < 2000);
        verify(clock.stopwatchMs >= 50);
        controls.stopwatch = true;
        verify(clock.countdownRunning && clock.stopwatchRunning);
        controls.visible = true;
    }
    function test_duration_zero_and_format() {
        clock.setDuration(0); clock.startCountdown();
        verify(!clock.countdownRunning);
        compare(clock.format(3661230, true), "01:01:01.23");
        compare(clock.format(59999, false), "00:00:59");
    }
}
