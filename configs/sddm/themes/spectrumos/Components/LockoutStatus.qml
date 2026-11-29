import QtQuick 2.11

QtObject {
    id: status
    property string username: ""
    property string statusFile: "/run/spectrumos-login/lockouts.json"
    property bool polling: true
    property var snapshot: ({})
    property double now: Date.now()
    property bool loading: false
    readonly property bool known: snapshot.schema === 1 && snapshot.policy && snapshot.policy.available === true
        && now - Number(snapshot.generated_at_ms) >= -2000 && now - Number(snapshot.generated_at_ms) < 30000
    readonly property var account: known && snapshot.users ? snapshot.users[username] || ({}) : ({})
    readonly property double unlockAt: Number(account.unlock_at_ms || 0)
    readonly property bool locked: account.locked === true && (unlockAt === 0 || now < unlockAt)
    readonly property int remaining: locked && unlockAt > 0 ? Math.max(0, Math.ceil((unlockAt - now) / 1000)) : -1
    readonly property bool restartClears: known && snapshot.policy.reboot_clears === true
    readonly property string countdown: remaining < 0 ? "" : Math.floor(remaining / 60) + ":" + (remaining % 60 < 10 ? "0" : "") + (remaining % 60)
    readonly property string title: !locked ? "" : qsTr("%1 failed attempts · SpectrumOS locked%2").arg(Number(account.failures || snapshot.policy.deny || 3)).arg(remaining >= 0 ? " · " + countdown : "")
    readonly property string detail: !locked ? "" : remaining >= 0
        ? qsTr("Try again in %1.").arg(countdown) : qsTr("An administrator must unlock this account.")
    readonly property string guidance: !locked ? "" : remaining < 0
        ? qsTr("Contact an administrator to unlock.") : restartClears
        ? qsTr("Wait or restart to try again.")
        : qsTr("Wait to try again.")
    onUsernameChanged: refresh()
    onStatusFileChanged: refresh()
    Component.onCompleted: if (polling) refresh()

    function refresh() {
        if (!polling || loading)
            return
        loading = true
        var request = new XMLHttpRequest()
        request.onreadystatechange = function() {
            if (request.readyState !== XMLHttpRequest.DONE)
                return
            loading = false
            try {
                if (request.status !== 0 && request.status !== 200)
                    throw new Error("Lockout status unavailable")
                snapshot = JSON.parse(request.responseText)
            } catch (error) {
                snapshot = ({})
            }
        }
        request.open("GET", "file://" + statusFile + "?t=" + Date.now())
        request.send()
    }

    property Timer clock: Timer {
        interval: 1000
        running: status.polling
        repeat: true
        onTriggered: {
            status.now = Date.now()
            status.refresh()
        }
    }
}
