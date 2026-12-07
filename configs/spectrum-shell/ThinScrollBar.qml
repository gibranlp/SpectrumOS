import QtQuick
import QtQuick.Templates as Templates

Templates.ScrollBar {
    id: bar
    required property color thumbColor
    implicitWidth: 8
    implicitHeight: 8
    minimumSize: 0.06
    padding: 0
    visible: policy === Templates.ScrollBar.AlwaysOn
        || (policy === Templates.ScrollBar.AsNeeded && size < 1)
    hoverEnabled: true

    contentItem: Item {
        opacity: bar.size < 1 && (bar.active || bar.policy === Templates.ScrollBar.AlwaysOn)
            ? (bar.pressed ? 1 : 0.65) : 0

        Rectangle {
            anchors.bottom: parent.bottom
            width: bar.vertical ? 2 : parent.width
            height: bar.vertical ? parent.height : 2
            x: bar.mirrored ? 0 : parent.width - width
            radius: 1
            color: bar.thumbColor
        }
    }
}
