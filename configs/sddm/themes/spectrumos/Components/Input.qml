//
// This file is part of Sugar Dark, a theme for the Simple Display Desktop Manager.
//
// Copyright 2018 Marian Arlt
//
// Sugar Dark is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Sugar Dark is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Sugar Dark. If not, see <https://www.gnu.org/licenses/>.
//

import QtQuick 2.11
import QtQuick.Layouts 1.11
import QtQuick.Controls 2.4
import QtGraphicalEffects 1.0

Column {
    id: inputContainer
    Layout.fillWidth: true

    property alias exposeLogin: loginButton
    property alias username: username.text
    readonly property real usernameHeight: usernameField.height
    property bool authenticationBusy: false
    property string authenticationMessage: ""
    readonly property bool locked: lockout.locked
    property bool failed
    onUsernameChanged: {
        failed = false
        authenticationMessage = ""
        if (password) password.clear()
    }

    LockoutStatus {
        id: lockout
        objectName: "login-lockout"
        username: inputContainer.username
        statusFile: config.LockoutStatusFile || "/run/spectrumos-login/lockouts.json"
        onLockedChanged: {
            if (locked) password.clear()
            else {
                inputContainer.failed = false
                inputContainer.authenticationMessage = ""
            }
        }
    }

    function submit() {
        if (!loginButton.enabled)
            return
        failed = false
        authenticationMessage = ""
        authenticationBusy = true
        sddm.login(username.text, password.text, sessionSelect.selectedSession)
    }


    // USERNAME INPUT
    Item {
        id: usernameField

        height: Math.max(46, username.implicitHeight)
        width: parent.width
        anchors.horizontalCenter: parent.horizontalCenter

        ComboBox {

            id: selectUser
            enabled: !inputContainer.authenticationBusy

            width: parent.height
            height: parent.height
            anchors.left: parent.left
            z: 2

            model: userModel
            currentIndex: model.lastIndex
            textRole: "name"
            hoverEnabled: true
            contentItem: Item {}
            onActivated: {
                username.text = currentText
            }

            delegate: ItemDelegate {
                width: parent.width
                anchors.horizontalCenter: parent.horizontalCenter
                contentItem: Text {
                    text: model.realName != "" ? model.realName : model.name
                    font.pointSize: root.font.pointSize * 0.8
                    font.capitalization: Font.Capitalize
                    color: selectUser.highlightedIndex === index ? colors.color0 : root.palette.highlight
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                }
                highlighted: parent.highlightedIndex === index
                background: Rectangle {
                    color: selectUser.highlightedIndex === index ? root.palette.highlight : "transparent"
                }
            }

            indicator: Button {
                    id: usernameIcon
                    width: selectUser.height * 0.8
                    height: parent.height
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: selectUser.height * 0.125
                    icon.height: parent.height * 0.25
                    icon.width: parent.height * 0.25
                    enabled: false
                    icon.color: colors.color1
                    icon.source: Qt.resolvedUrl("../Assets/User.svgz")
            }

            background: Rectangle {
                color: "transparent"
                border.color: "transparent"
            }

            popup: Popup {
                y: parent.height - username.height / 3
                rightMargin: config.ForceRightToLeft == "true" ? root.padding + usernameField.width / 2 : undefined
                width: usernameField.width
                implicitHeight: contentItem.implicitHeight
                padding: 10

                contentItem: ListView {
                    clip: true
                    implicitHeight: contentHeight + 20
                    model: selectUser.popup.visible ? selectUser.delegateModel : null
                    currentIndex: selectUser.highlightedIndex
                    ScrollIndicator.vertical: ScrollIndicator { }
                }

                background: Rectangle {
                    radius: config.RoundCorners / 2
                    color: colors.color0
                    layer.enabled: true
                    layer.effect: DropShadow {
                        transparentBorder: true
                        horizontalOffset: 0
                        verticalOffset: 0
                        radius: 100
                        samples: 201
                        cached: true
                        color: "#88000000"
                    }
                }

                enter: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1 }
                }
            }

            states: [
                State {
                    name: "pressed"
                    when: selectUser.down
                    PropertyChanges {
                        target: usernameIcon
                        icon.color: Qt.lighter(root.palette.highlight, 1.1)
                    }
                },
                State {
                    name: "hovered"
                    when: selectUser.hovered
                    PropertyChanges {
                        target: usernameIcon
                        icon.color: Qt.lighter(root.palette.highlight, 1.2)
                    }
                },
                State {
                    name: "focused"
                    when: selectUser.visualFocus
                    PropertyChanges {
                        target: usernameIcon
                        icon.color: root.palette.highlight
                    }
                }
            ]

            transitions: [
                Transition {
                    PropertyAnimation {
                        properties: "color, border.color, icon.color"
                        duration: 150
                    }
                }
            ]

        }

        TextField {
            id: username
            objectName: "login-username"
            enabled: !inputContainer.authenticationBusy
            text: config.ForceLastUser == "true" ? selectUser.currentText : null
            font.pixelSize: Math.max(28, Math.min(40, Math.round(root.font.pointSize * 4 / 3 * 2.2)))
            font.bold: true
            color: root.palette.highlight
            anchors.centerIn: parent
            height: parent.height
            width: parent.width
            leftPadding: selectUser.width
            rightPadding: selectUser.width
            topPadding: 0
            bottomPadding: 0
            placeholderText: config.TranslateUsernamePlaceholder || textConstants.userName
            selectByMouse: true
            horizontalAlignment: TextInput.AlignHCenter
            renderType: Text.QtRendering
            background: Rectangle {
                color: "transparent"
                border.color: root.palette.highlight
                border.width: parent.activeFocus ? 1 : 0
                radius: config.RoundCorners || 0
            }
            Keys.onReturnPressed: inputContainer.submit()
            KeyNavigation.down: password
            z: 1

            states: [
                State {
                    name: "focused"
                    when: username.activeFocus
                    PropertyChanges {
                        target: username.background
                        border.color: root.palette.highlight
                    }
                    PropertyChanges {
                        target: username
                        color: root.palette.highlight
                    }
                }
            ]
        }

    }

    Item {
        width: 1
        height: 8
    }

    // PASSWORD INPUT
    Item {
        id: passwordField
        height: 60
        width: parent.width
        anchors.horizontalCenter: parent.horizontalCenter

        TextField {
            id: password
            objectName: "login-password"
            enabled: !inputContainer.authenticationBusy && !inputContainer.locked
            anchors.centerIn: parent
            height: parent.height
            width: parent.width
            focus: config.ForcePasswordFocus == "true" ? true : false
            selectByMouse: true
            echoMode: TextInput.Password
            placeholderText: config.TranslatePasswordPlaceholder || qsTr("Enter your password")
            placeholderTextColor: root.palette.text
            font.pixelSize: length > 0 || inputMethodComposing ? 32 : Math.round(root.font.pointSize * 4 / 3)
            font.bold: length > 0 || inputMethodComposing
            color: root.palette.highlight
            horizontalAlignment: TextInput.AlignHCenter
            passwordCharacter: "•"
            passwordMaskDelay: 0
            renderType: Text.QtRendering
            background: Rectangle {
                color: colors.surface || root.palette.window
                border.color: root.palette.highlight
                border.width: 2
                radius: 16
            }
            Keys.onReturnPressed: inputContainer.submit()
            KeyNavigation.down: loginButton
        }

    }

    Item {
        id: feedback
        height: Math.max(root.font.pointSize * 1.4, feedbackText.implicitHeight + root.font.pointSize * 0.4)
        width: parent.width
        anchors.horizontalCenter: parent.horizontalCenter
        Label {
            id: feedbackText
            objectName: "login-feedback"
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: lockout.locked ? Text.NoWrap : Text.WordWrap
            fontSizeMode: lockout.locked ? Text.HorizontalFit : Text.FixedSize
            minimumPointSize: 6
            text: lockout.locked ? lockout.title + "\n" + lockout.guidance
                : inputContainer.authenticationMessage || (inputContainer.failed
                    ? qsTr("Sign-in failed. Check your password and try again.")
                    : keyboard.capsLock ? textConstants.capslockWarning : "")
            horizontalAlignment: Text.AlignHCenter
            font.pointSize: lockout.locked ? Math.max(7, Math.min(10, root.font.pointSize * 0.7)) : root.font.pointSize * 0.8
            color: root.palette.text
            Accessible.name: text
        }
    }

    // LOGIN BUTTON
    Item {
        id: login
        height: root.font.pointSize * 3
        width: parent.width
        anchors.horizontalCenter: parent.horizontalCenter

        Button {
            id: loginButton
            objectName: "login-submit"
            anchors.horizontalCenter: parent.horizontalCenter
            text: config.TranslateLogin || textConstants.login
            height: root.font.pointSize * 3
            implicitWidth: parent.width
            enabled: username.text !== "" && password.text !== "" && !inputContainer.authenticationBusy && !inputContainer.locked
            hoverEnabled: true

            contentItem: Text {
                text: parent.text
                color: colors.color0
                font.pointSize: root.font.pointSize
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                opacity: 0.5
            }

            background: Rectangle {
                id: buttonBackground
                color: colors.color3
                opacity: 0.2
                radius: config.RoundCorners || 0
            }

            states: [
                State {
                    name: "pressed"
                    when: loginButton.down
                    PropertyChanges {
                        target: buttonBackground
                        color: colors.color1
                        opacity: 5
                    }
                    PropertyChanges {
                        target: loginButton.contentItem
                        opacity: 1
                        color: colors.color0
                    }
                },
                State {
                    name: "hovered"
                    when: loginButton.hovered
                    PropertyChanges {
                        target: buttonBackground
                        color: colors.color5
                        opacity: 1
                    }
                    PropertyChanges {
                        target: loginButton.contentItem
                        opacity: 1
                        color: colors.color0
                    }
                },
                State {
                    name: "focused"
                    when: loginButton.visualFocus
                    PropertyChanges {
                        target: buttonBackground
                        color: root.palette.highlight
                        opacity: 1
                    }
                    PropertyChanges {
                        target: loginButton.contentItem
                        opacity: 1
                        color: colors.color0
                    }
                },
                State {
                    name: "enabled"
                    when: loginButton.enabled
                    PropertyChanges {
                        target: buttonBackground;
                        color: colors.color1
                        opacity: 1
                    }
                    PropertyChanges {
                        target: loginButton.contentItem;
                        opacity: 1
                    }
                }
            ]

            transitions: [
                Transition {
                    from: ""; to: "enabled"
                    PropertyAnimation {
                        properties: "opacity, color";
                        duration: 500
                    }
                },
                Transition {
                    from: "enabled"; to: ""
                    PropertyAnimation {
                        properties: "opacity, color";
                        duration: 300
                    }
                }
            ]

            Keys.onReturnPressed: inputContainer.submit()
            onClicked: inputContainer.submit()
        }
    }

    // SESSION SELECT
    SessionButton {
        id: sessionSelect
        textConstantSession: textConstants.session
    }

    Connections {
        target: sddm
        function onLoginSucceeded() {
            inputContainer.authenticationBusy = false
            inputContainer.failed = false
            inputContainer.authenticationMessage = ""
        }
        function onLoginFailed() {
            inputContainer.authenticationBusy = false
            inputContainer.failed = true
            password.clear()
            lockout.refresh()
        }
        function onInformationMessage(message) { inputContainer.authenticationMessage = message }
    }
}
