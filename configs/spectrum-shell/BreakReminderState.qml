import QtQuick
import Quickshell.Io
import Quickshell.Wayland

Item {
    id: state
    required property string backendDir
    property bool inhibited: false
    property bool focusActive: false
    property var settings: ({enabled:false, eye_minutes:20, movement_minutes:50, pause_focus:true, enforce_breaks:false})
    property bool ready: false
    property string error: ""
    property int eyeElapsed: 0
    property int movementElapsed: 0
    property double snoozedUntil: 0
    property double previousTick: Date.now()
    property double startupUntil: 0
    property double breakUntil: 0
    property double warningUntil: 0
    property bool movementDue: false
    property int snoozeCount: 0
    readonly property bool warningActive: warningUntil > 0
    readonly property bool breakActive: breakUntil > 0
    readonly property bool inputBlocked: ready && settings.enabled && settings.enforce_breaks === true && breakActive
    readonly property int remaining: Math.ceil(Math.max(0, breakUntil - previousTick) / 1000)
    readonly property int warningRemaining: Math.ceil(Math.max(0, warningUntil - previousTick) / 1000)
    property string pendingNotification: ""
    readonly property bool paused: !settings.enforce_breaks && (inhibited || (settings.pause_focus === true && focusActive))
    readonly property bool snoozed: Date.now() < snoozedUntil && snoozedUntil > previousTick
    readonly property bool idle: idleMonitor.isIdle
    readonly property bool busy: configProcess.running
    readonly property string status: !ready ? qsTranslate("Spectrum", "Loading…") : !settings.enabled ? qsTranslate("Spectrum", "Reminders are off") : warningActive ? qsTranslate("Spectrum", "Break starts in ") + warningRemaining + " s" : startupUntil > 0 ? qsTranslate("Spectrum", "Starting in a moment…") : breakUntil > 0 ? qsTranslate("Spectrum", "Break · ") + Math.ceil(Math.max(0, breakUntil - previousTick) / 60000) + qsTranslate("Spectrum", " min remaining") : idle ? qsTranslate("Spectrum", "Taking a break") : paused ? qsTranslate("Spectrum", "Paused for your current activity") : snoozed ? qsTranslate("Spectrum", "Break snoozed") : qsTranslate("Spectrum", "Counting active desk time")

    function configure(change): void {
        if (configProcess.running) return;
        error = "";
        configProcess.exec([backendDir + "/spectrum-breaks", "configure", JSON.stringify(change)]);
    }
    function reset(): void { eyeElapsed = 0; movementElapsed = 0; snoozedUntil = 0; warningUntil = 0; snoozeCount = 0; previousTick = Date.now(); }
    function snooze(minutes = 10, now = Date.now()): bool {
        if (!settings.enabled || breakActive || snoozeCount >= 2 || ![5, 10, 30].includes(minutes)) return false;
        snoozeCount++;
        warningUntil = 0;
        snoozedUntil = now + minutes * 60000;
        previousTick = now;
        return true;
    }
    function beginWarning(now): void {
        movementDue = movementElapsed >= settings.movement_minutes * 60;
        warningUntil = now + 10000;
        notify("warning");
    }
    function beginBreak(now): void {
        warningUntil = 0;
        snoozedUntil = 0;
        breakUntil = now + 180000;
        eyeElapsed = 0;
        if (movementDue) movementElapsed = 0;
        notify(movementDue ? "movement" : "eyes");
    }
    function minutesLeft(elapsed, interval): string {
        const seconds = Math.max(0, interval * 60 - elapsed);
        return Math.ceil(seconds / 60) + " min";
    }
    onPausedChanged: previousTick = Date.now()

    Component.onCompleted: configProcess.exec([backendDir + "/spectrum-breaks", "status"])
    IdleMonitor {
        id: idleMonitor
        enabled: state.ready && state.settings.enabled
        timeout: 120
        respectInhibitors: false
        onIsIdleChanged: { if (isIdle && !state.breakUntil && !state.startupUntil && !state.warningActive && !state.snoozedUntil && !state.snoozeCount) state.reset(); state.previousTick = Date.now(); }
    }
    Process {
        id: configProcess
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (!result.ok) { state.error = result.error || "Could not save reminders."; return; }
                    const firstLoad = !state.ready;
                    const wasEnabled = state.settings.enabled;
                    state.settings = result.settings;
                    state.ready = true;
                    state.reset();
                    if (!state.settings.enabled) {
                        state.startupUntil = 0;
                        state.breakUntil = 0;
                        state.pendingNotification = "";
                    } else if (firstLoad || !wasEnabled) {
                        state.startupUntil = Date.now() + (firstLoad ? 90000 : 0);
                        state.pendingNotification = "started";
                    }
                } catch (error) { state.error = qsTranslate("Spectrum", "Could not read break reminder settings."); }
            }
        }
    }
    Process { id: notificationProcess }
    Process {
        id: warningProcess
        property double deadline: 0
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (state.warningUntil === warningProcess.deadline && state.warningActive && Date.now() < state.warningUntil && result.snooze)
                        state.snooze(result.snooze);
                } catch (error) {}
            }
        }
    }
    function notify(kind): void {
        if (kind === "warning") {
            warningProcess.deadline = warningUntil;
            warningProcess.exec([backendDir + "/spectrum-breaks", "warning", String(snoozeCount)]);
        } else if (!notificationProcess.running) notificationProcess.exec([backendDir + "/spectrum-breaks", "notify", kind]);
    }
    function tick(now): void {
        const elapsed = Math.max(0, (now - previousTick) / 1000);
        previousTick = now;
        if (!ready || !settings.enabled) return;
        // El descanso termina aunque una llamada o un inhibidor cambie durante la pausa.
        if (breakActive) {
            if (now < breakUntil) return;
            breakUntil = 0;
            snoozeCount = 0;
            notify("resumed");
            return;
        }
        if (warningActive) {
            if (now >= warningUntil) beginBreak(now);
            return;
        }
        if (paused || now < snoozedUntil) return;
        if (snoozedUntil > 0) {
            snoozedUntil = 0;
            if (settings.enforce_breaks) { beginWarning(now); return; }
        }
        if (startupUntil > 0 || pendingNotification) {
            if (now < startupUntil) return;
            startupUntil = 0;
            notify(pendingNotification || "started");
            pendingNotification = "";
            return;
        }
        // Un salto largo del reloj indica suspensión; no se acumula como trabajo.
        if (elapsed > 45) { reset(); return; }
        if (idle) return;
        eyeElapsed += Math.round(elapsed);
        movementElapsed += Math.round(elapsed);
        if (movementElapsed >= settings.movement_minutes * 60 || eyeElapsed >= settings.eye_minutes * 60) {
            if (settings.enforce_breaks) beginWarning(now);
            else { movementDue = movementElapsed >= settings.movement_minutes * 60; beginBreak(now); }
        }
    }
    Timer {
        interval: 1000
        running: state.ready && state.settings.enabled
        repeat: true
        onTriggered: state.tick(Date.now())
    }
}
