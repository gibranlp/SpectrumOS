import QtQuick

Item {
    id: lifecycle
    required property var notification
    signal refreshed(var notification)
    signal closed(var notification, int reason)
    Timer {
        id: refreshTimer
        interval: 0
        onTriggered: if (lifecycle.notification && lifecycle.notification.tracked) lifecycle.refreshed(lifecycle.notification)
    }
    Connections {
        target: lifecycle.notification
        function onSummaryChanged() { refreshTimer.restart(); }
        function onBodyChanged() { refreshTimer.restart(); }
        function onAppNameChanged() { refreshTimer.restart(); }
        function onAppIconChanged() { refreshTimer.restart(); }
        function onImageChanged() { refreshTimer.restart(); }
        function onExpireTimeoutChanged() { refreshTimer.restart(); }
        function onActionsChanged() { refreshTimer.restart(); }
        function onUrgencyChanged() { refreshTimer.restart(); }
        function onDesktopEntryChanged() { refreshTimer.restart(); }
        function onHintsChanged() { refreshTimer.restart(); }
        function onClosed(reason) { refreshTimer.stop(); lifecycle.closed(lifecycle.notification, reason); }
    }
}
