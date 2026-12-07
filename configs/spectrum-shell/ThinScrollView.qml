import QtQuick
import QtQuick.Controls as Controls

Controls.ScrollView {
    id: view
    required property color thumbColor

    Controls.ScrollBar.vertical: ThinScrollBar {
        parent: view
        x: view.mirrored ? 0 : view.width - width
        y: view.topPadding
        height: view.availableHeight
        thumbColor: view.thumbColor
    }

    Controls.ScrollBar.horizontal: ThinScrollBar {
        parent: view
        x: view.leftPadding
        y: view.height - height
        width: view.availableWidth
        thumbColor: view.thumbColor
    }
}
