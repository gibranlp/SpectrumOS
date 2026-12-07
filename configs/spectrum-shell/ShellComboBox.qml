import QtQml
import QtQuick.Controls

ComboBox {
    id: choice

    Binding {
        target: choice.popup.contentItem?.ScrollIndicator.vertical
        property: "policy"
        value: ScrollIndicator.AlwaysOff
        when: !!target
    }

    Binding {
        target: choice.popup.contentItem?.ScrollBar.vertical
        property: "policy"
        value: ScrollBar.AlwaysOff
        when: !!target
    }
}
