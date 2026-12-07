import QtQuick 2.11
import QtQuick.Layouts 1.11
import SddmComponents 2.0 as SDDM

ColumnLayout {
    id: formContainer
    spacing: 8

    SDDM.TextConstants { id: textConstants }

    property alias systemButtonVisibility: systemButtons.visible
    property alias clockVisibility: systemButtons.visible
    property bool virtualKeyboardActive: false
    property alias username: input.username
    readonly property real usernameHeight: input.usernameHeight

    Input {
        id: input
        Layout.fillWidth: true
        Layout.preferredHeight: input.implicitHeight
    }

    SystemButtons {
        id: systemButtons
        Layout.alignment: Qt.AlignHCenter
        exposedLogin: input.exposeLogin
    }
}
