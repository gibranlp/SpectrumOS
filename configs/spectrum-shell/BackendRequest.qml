import QtQuick
import Quickshell.Io

QtObject {
    id: request
    required property string executable
    property bool busy: false
    property string error: ""
    property string action: ""
    property bool responded: false
    signal completed(var result)
    function call(action, payload): void {
        if (busy) return;
        request.action = action;
        busy = true;
        responded = false;
        error = "";
        worker.exec([executable, action, JSON.stringify(payload || {})]);
    }
    property Process worker: Process {
        onExited: Qt.callLater(() => {
            request.busy = false;
            if (!request.responded) request.error = qsTranslate("Spectrum", "The helper did not respond. Try again.");
        })
        stdout: StdioCollector {
            onStreamFinished: {
                request.responded = true;
                try {
                    const result = JSON.parse(text);
                    if (result.ok) request.completed(result);
                    else request.error = result.error || qsTranslate("Spectrum", "The operation failed.");
                } catch (error) { request.error = qsTranslate("Spectrum", "Could not read the helper response."); }
            }
        }
    }
}
