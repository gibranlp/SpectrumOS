import QtQuick

Item {
    id: hydration
    required property var toastModel
    property bool gaming: false
    property bool paused: false
    property int collapseDelay: 10000
    readonly property var reminder: {
        for (let index = 0; index < toastModel.count; index++) {
            const toast = toastModel.get(index);
            if (toast.questlineKind === "hydration" && !toast.closing)
                return toast;
        }
        return null;
    }
    readonly property int reminderId: reminder ? reminder.notificationId : -1
    property int compactId: -1
    readonly property bool compact: gaming && compactId >= 0 && compactId === reminderId
    readonly property bool busy: reminder ? reminder.actionBusy : false
    readonly property int toastCount: toastModel.count - (compact ? 1 : 0)
    visible: false

    onGamingChanged: if (!gaming) compactId = -1
    onReminderIdChanged: {
        compactId = -1;
        if (collapse.running)
            collapse.restart();
    }

    function showError(notificationId): void {
        if (compactId === notificationId)
            compactId = -1;
    }

    Timer {
        id: collapse
        interval: hydration.collapseDelay
        running: hydration.gaming && !hydration.paused && hydration.reminderId >= 0 && !hydration.compact
        onTriggered: hydration.compactId = hydration.reminderId
    }

}
