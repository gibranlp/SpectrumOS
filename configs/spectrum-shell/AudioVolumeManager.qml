import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: manager
    property string program: "/usr/lib/spectrumos/control-adapter"
    property var pending: []
    property bool launching: false
    property string error: ""
    readonly property bool busy: launching || writer.running || pending.length > 0 || settle.running
    signal failed(string message)

    function setVolume(kind, target, percent): void {
        const level = Math.round(percent);
        if (!["sink", "source"].includes(kind) || typeof target !== "string" || !target.length || !Number.isFinite(level) || level < 0 || level > 100) return;
        enqueue(kind, target, "volume", level);
    }
    function setBalance(kind, target, percent): void {
        const level = Math.round(percent);
        if (!["sink", "source"].includes(kind) || typeof target !== "string" || !target.length || !Number.isFinite(level) || level < -100 || level > 100) return;
        enqueue(kind, target, "balance", level);
    }
    function enqueue(kind, target, operation, level): void {
        // Conserva el último valor por control sin perder los cambios de volumen o balance pendientes.
        pending = pending.filter(item => item.kind !== kind || item.target !== target || item.operation !== operation).concat([{kind:kind,target:target,operation:operation,level:level}]);
        if (!writer.running && !launching && !dispatch.running) dispatch.start();
    }
    Timer {
        id: dispatch
        interval: 25
        onTriggered: {
            if (writer.running || manager.launching || !manager.pending.length) return;
            const next = manager.pending[0];
            manager.pending = manager.pending.slice(1);
            manager.error = "";
            manager.launching = true;
            writer.exec([manager.program, "audio-level", next.kind, next.target, next.operation, String(next.level)]);
        }
    }
    Timer { id: settle; interval: 40 }
    Process {
        id: writer
        onStarted: manager.launching = false
        stderr: StdioCollector { onStreamFinished: manager.error = text.trim() }
        onExited: code => {
            manager.launching = false;
            if (code !== 0) manager.failed(manager.error || "Could not change audio volume");
            if (manager.pending.length) dispatch.restart();
            else settle.restart();
        }
    }
}
