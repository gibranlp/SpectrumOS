import QtQuick

Item {
    id: clock
    visible: false
    property double now: Date.now()
    property int durationSeconds: 300
    property bool countdownRunning: false
    property bool countdownFinished: false
    property double remainingMs: durationSeconds * 1000
    property double deadline: 0
    property bool stopwatchRunning: false
    property double stopwatchSavedMs: 0
    property double stopwatchStartedAt: 0
    property var laps: []
    readonly property double countdownMs: countdownRunning ? Math.max(0, deadline - now) : remainingMs
    readonly property double stopwatchMs: stopwatchSavedMs + (stopwatchRunning ? Math.max(0, now - stopwatchStartedAt) : 0)
    signal finished()

    function format(milliseconds, fractions) {
        const seconds = Math.floor(Math.max(0, milliseconds) / 1000);
        const time = [Math.floor(seconds / 3600), Math.floor(seconds / 60) % 60, seconds % 60]
            .map(value => String(value).padStart(2, "0")).join(":");
        return time + (fractions ? "." + String(Math.floor(Math.max(0, milliseconds) % 1000 / 10)).padStart(2, "0") : "");
    }
    function tick() {
        now = Date.now();
        if (countdownRunning && now >= deadline) {
            countdownRunning = false;
            remainingMs = 0;
            countdownFinished = true;
            finished();
        }
    }
    function setDuration(seconds) {
        if (countdownRunning) return;
        durationSeconds = Math.max(0, Math.min(359999, Math.floor(seconds)));
        resetCountdown();
    }
    function startCountdown() {
        if (countdownRunning) return;
        if (remainingMs <= 0) remainingMs = durationSeconds * 1000;
        if (remainingMs <= 0) return;
        now = Date.now();
        deadline = now + remainingMs;
        countdownFinished = false;
        countdownRunning = true;
    }
    function pauseCountdown() {
        tick();
        if (!countdownRunning) return;
        remainingMs = Math.max(0, deadline - now);
        countdownRunning = false;
    }
    function resetCountdown() {
        countdownRunning = false;
        countdownFinished = false;
        remainingMs = durationSeconds * 1000;
    }
    function startStopwatch() {
        if (stopwatchRunning) return;
        now = Date.now();
        stopwatchStartedAt = now;
        stopwatchRunning = true;
    }
    function pauseStopwatch() {
        now = Date.now();
        stopwatchSavedMs = stopwatchMs;
        stopwatchRunning = false;
    }
    function resetStopwatch() {
        stopwatchRunning = false;
        stopwatchSavedMs = 0;
        laps = [];
    }
    function lap() {
        if (!stopwatchRunning) return;
        now = Date.now();
        const total = stopwatchMs;
        const previous = laps.length ? laps[laps.length - 1].total : 0;
        laps = laps.concat([{number: laps.length + 1, total: total, split: total - previous}]);
    }
    Timer {
        interval: 50
        repeat: true
        running: clock.countdownRunning || clock.stopwatchRunning
        onTriggered: clock.tick()
    }
}
