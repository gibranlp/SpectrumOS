import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io

Item {
    id: editor
    required property var theme
    required property string backendDir
    property url photoFolder
    signal photoFolderChangedByUser(url location)
    property bool saved: false
    property bool choosing: false
    property bool editing: false
    readonly property string currentPicture: Quickshell.env("HOME") + "/" + Quickshell.env("USER") + ".png"
    property string picturePath: currentPicture
    property string errorText: ""
    readonly property bool ready: photo.status === Image.Ready
    readonly property real cropSize: Math.min(photo.sourceSize.width, photo.sourceSize.height) / zoom.value

    function save(): void {
        const size = Math.max(1, Math.round(cropSize));
        const left = Math.min(photo.sourceSize.width - size, Math.round((photo.sourceSize.width - cropSize) * panX.value));
        const top = Math.min(photo.sourceSize.height - size, Math.round((photo.sourceSize.height - cropSize) * panY.value));
        errorText = "";
        saveProcess.exec([backendDir + "/spectrum-user-avatar", "--crop",
            picturePath,
            String(left), String(top), String(size)]);
    }

    function selectPicture(path): void {
        choosing = false;
        editing = true;
        saved = false;
        errorText = "";
        zoom.value = 1;
        panX.value = 0.5;
        panY.value = 0.5;
        picturePath = path;
    }

    Loader {
        anchors.fill: parent
        active: editor.choosing
        sourceComponent: ProfilePhotoPicker {
            theme: editor.theme
            initialFolder: editor.photoFolder
            onFolderOpened: location => editor.photoFolderChangedByUser(location)
            onPhotoSelected: path => editor.selectPicture(path)
            onCancelled: editor.choosing = false
        }
    }

    Process {
        id: saveProcess
        onExited: code => {
            editor.saved = code === 0;
            editor.errorText = code === 0 ? ""
                : code === 3 ? qsTranslate("Spectrum", "Photo saved, but the lock and sign-in screens could not be updated.")
                : qsTranslate("Spectrum", "Could not save the profile picture.");
        }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: !editor.choosing

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 80

            Rectangle {
                id: preview
                anchors.centerIn: parent
                width: Math.min(244, parent.width, parent.height)
                height: width
                radius: width / 2
                color: editor.theme.colors.surface_alt

                Rectangle {
                    id: circleMask
                    anchors.fill: parent
                    radius: width / 2
                    antialiasing: true
                    visible: false
                    layer.enabled: true
                }

                Item {
                    anchors.fill: parent
                    clip: true
                    layer.enabled: editor.ready && width > 0
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: circleMask
                    }

                    Image {
                        id: photo
                        asynchronous: true
                        autoTransform: true
                        source: "file://" + editor.picturePath.split("/").map(encodeURIComponent).join("/")
                        cache: false
                        visible: editor.ready
                        width: editor.ready ? sourceSize.width * preview.width / editor.cropSize : 0
                        height: editor.ready ? sourceSize.height * preview.height / editor.cropSize : 0
                        x: (preview.width - width) * panX.value
                        y: (preview.height - height) * panY.value
                        mipmap: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: editor.editing && editor.ready && !saveProcess.running
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point previous
                    onPressed: mouse => { previous = Qt.point(mouse.x, mouse.y); }
                    onPositionChanged: mouse => {
                        if (photo.width > width)
                            panX.value -= (mouse.x - previous.x) / (photo.width - width);
                        if (photo.height > height)
                            panY.value -= (mouse.y - previous.y) / (photo.height - height);
                        previous = Qt.point(mouse.x, mouse.y);
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            enabled: editor.editing && editor.ready && !saveProcess.running

            component CropLabel: Text {
                color: editor.theme.colors.foreground
                font { family: editor.theme.fontFamily; pixelSize: editor.theme.fontSize }
            }
            component CropSlider: Controls.Slider {
                Layout.fillWidth: true
                implicitHeight: 24
            }

            CropLabel { text: qsTranslate("Spectrum", "Zoom") }
            CropSlider {
                id: zoom
                Accessible.name: qsTranslate("Spectrum", "Zoom")
                from: 1
                to: 5
                value: 1
                onValueChanged: editor.saved = false
            }
            CropLabel { text: qsTranslate("Spectrum", "Horizontal") }
            CropSlider {
                id: panX
                Accessible.name: qsTranslate("Spectrum", "Horizontal")
                value: 0.5
                onValueChanged: editor.saved = false
                enabled: photo.width > preview.width
            }
            CropLabel { text: qsTranslate("Spectrum", "Vertical") }
            CropSlider {
                id: panY
                Accessible.name: qsTranslate("Spectrum", "Vertical")
                value: 0.5
                onValueChanged: editor.saved = false
                enabled: photo.height > preview.height
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: editor.errorText || (editor.editing && photo.status === Image.Error ? qsTranslate("Spectrum", "Could not open this photo.")
                : editor.saved ? qsTranslate("Spectrum", "Profile picture saved.")
                : photo.status === Image.Loading ? qsTranslate("Spectrum", "Opening photo…") : "")
            visible: text.length > 0
            color: editor.theme.colors.foreground
            font { family: editor.theme.fontFamily; pixelSize: editor.theme.fontSize }
        }

        RowLayout {
            Layout.fillWidth: true

            component EditorButton: ShellButton {
                fontFamily: editor.theme.fontFamily
                fontSize: editor.theme.fontSize
                backgroundColor: editor.theme.colors.surface_alt
                foregroundColor: editor.theme.colors.foreground
            }

            EditorButton {
                label: qsTranslate("Spectrum", "Choose photo")
                enabled: !saveProcess.running
                onClicked: editor.choosing = true
            }
            Item { Layout.fillWidth: true }
            EditorButton {
                label: qsTranslate("Spectrum", "Save picture")
                enabled: editor.editing && editor.ready && !saveProcess.running
                onClicked: editor.save()
            }
        }
    }
}
