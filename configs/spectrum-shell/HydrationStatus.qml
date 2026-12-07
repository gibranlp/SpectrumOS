import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Shapes

Item {
    id: status
    property bool busy: false
    signal drinkRequested()
    implicitWidth: 34
    implicitHeight: 34
    enabled: !busy
    Accessible.role: Accessible.Button
    Accessible.name: qsTranslate("Spectrum", "Drink")
    Accessible.onPressAction: if (enabled) drinkRequested()
    Controls.ToolTip.visible: action.containsMouse && enabled
    Controls.ToolTip.delay: 350
    Controls.ToolTip.text: Accessible.name

    Shape {
        anchors.centerIn: parent
        width: 22
        height: 22
        opacity: status.busy ? 0.45 : 1
        ShapePath {
            fillColor: "#38bdf8"
            strokeColor: "transparent"
            PathSvg { path: "M5 10 Q8 8.5 11 10 T17 10 L15.7 18 H6.3 Z" }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: "#7dd3fc"
            strokeWidth: 1.7
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M4 3 H18 L16 18 Q15.8 20 14 20 H8 Q6.2 20 6 18 Z" }
        }
    }

    KeyboardAction {
        id: action
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onActivated: status.drinkRequested()
    }
}
