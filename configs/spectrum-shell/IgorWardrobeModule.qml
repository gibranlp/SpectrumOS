import QtQuick
import Spectrum.Igor 1.0 as Runtime

Runtime.IgorWardrobe {
    id: wardrobe
    required property var theme
    property bool active: false
    store: theme.igorWardrobe
    colors: theme.colors
    fontFamily: theme.fontFamily
    fontSize: theme.fontSize
    Component.onCompleted: {
        if (typeof wardrobe.accountControlsVisible !== "undefined") {
            wardrobe.accountControlsVisible = false;
        } else {
            for (const child of wardrobe.children) {
                if (typeof child.account !== "undefined") child.visible = false;
            }
        }
    }
    previewActive: active
    animationsEnabled: theme.animationsEnabled !== false
}
