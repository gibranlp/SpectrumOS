import QtQuick

Loader {
    id: content
    property bool requested: false
    property bool retain: true
    property int releaseDelay: 60000
    active: false
    asynchronous: false

    // Los editores conservan sus borradores; las vistas sin estado pueden liberar su árbol visual.
    function ensureLoaded(): void { release.stop(); active = true; }
    onRequestedChanged: {
        if (requested) ensureLoaded();
        else if (!retain) release.restart();
    }
    onRetainChanged: if (!retain && active && !requested) release.restart()
    Component.onCompleted: if (requested) ensureLoaded()
    Timer {
        id: release
        interval: content.releaseDelay
        onTriggered: if (!content.requested && !content.retain) content.active = false
    }
}
