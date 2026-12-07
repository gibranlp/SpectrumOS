import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell

ColumnLayout {
    id: picker
    required property var theme
    property url initialFolder
    property string previewPath: ""
    property url previewUrl
    signal folderOpened(url location)
    signal photoSelected(string path)
    signal cancelled()

    Component.onCompleted: {
        if (initialFolder.toString())
            folder.folder = initialFolder;
        files.forceActiveFocus();
    }

    function openFolder(location): void {
        folder.folder = location;
        folderOpened(location);
        files.forceActiveFocus();
    }

    function usePreview(): void {
        if (preview.status === Image.Ready)
            photoSelected(previewPath);
    }
    Keys.onEscapePressed: picker.cancelled()

    FolderListModel {
        id: folder
        folder: "file://" + Quickshell.env("HOME").split("/").map(encodeURIComponent).join("/")
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp"]
        showDirsFirst: true
        showDotAndDotDot: false
        caseSensitive: false
        sortCaseSensitive: false
        onFolderChanged: {
            files.currentIndex = 0;
            picker.previewPath = "";
            picker.previewUrl = "";
        }
    }

    RowLayout {
        Layout.fillWidth: true
        ShellButton {
            label: qsTranslate("Spectrum", "Up")
            enabled: folder.folder.toString() !== "file:///"
            fontFamily: picker.theme.fontFamily
            fontSize: picker.theme.fontSize
            backgroundColor: picker.theme.colors.surface_alt
            foregroundColor: picker.theme.colors.foreground
            onClicked: picker.openFolder(folder.parentFolder)
        }
        Text {
            Layout.fillWidth: true
            text: decodeURIComponent(folder.folder.toString().replace(/^file:\/\//, ""))
            elide: Text.ElideLeft
            color: picker.theme.colors.foreground
            font { family: picker.theme.fontFamily; pixelSize: picker.theme.fontSize }
        }
        ShellButton {
            label: qsTranslate("Spectrum", "Cancel")
            fontFamily: picker.theme.fontFamily
            fontSize: picker.theme.fontSize
            backgroundColor: picker.theme.colors.surface_alt
            foregroundColor: picker.theme.colors.foreground
            onClicked: picker.cancelled()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: picker.width * 0.55
            color: picker.theme.colors.background
            radius: 10

            ListView {
                id: files
                anchors.fill: parent
                anchors.margins: 5
                clip: true
                model: folder
                activeFocusOnTab: true

                function openEntry(index): void {
                    if (index < 0 || index >= folder.count) return;
                    if (folder.isFolder(index))
                        picker.openFolder(folder.get(index, "fileUrl"));
                    else {
                        currentIndex = index;
                        picker.previewPath = folder.get(index, "filePath");
                        picker.previewUrl = folder.get(index, "fileUrl");
                        forceActiveFocus();
                    }
                }

                Keys.onReturnPressed: openEntry(currentIndex)
                Keys.onEnterPressed: openEntry(currentIndex)

                delegate: ShellButton {
                    required property int index
                    required property string fileName
                    required property bool fileIsDir
                    width: ListView.view.width
                    label: fileName + (fileIsDir ? "/" : "")
                    fontFamily: picker.theme.fontFamily
                    fontSize: picker.theme.fontSize
                    backgroundColor: ListView.isCurrentItem ? picker.theme.colors.surface_alt : picker.theme.colors.background
                    foregroundColor: picker.theme.colors.foreground
                    onClicked: files.openEntry(index)
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 20
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: folder.status === FolderListModel.Ready && !folder.count
                text: qsTranslate("Spectrum", "No photos or folders here.")
                color: picker.theme.colors.muted
                font { family: picker.theme.fontFamily; pixelSize: picker.theme.fontSize }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: picker.width * 0.45
            Layout.minimumWidth: usePhoto.implicitWidth

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: picker.theme.colors.background
                radius: 10

                Image {
                    id: preview
                    anchors.fill: parent
                    anchors.margins: 6
                    source: picker.previewUrl
                    sourceSize: Qt.size(512, 512)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    autoTransform: true
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 12
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: preview.status !== Image.Ready
                    text: preview.status === Image.Error ? qsTranslate("Spectrum", "Preview unavailable")
                        : preview.status === Image.Loading ? qsTranslate("Spectrum", "Opening photo…")
                        : qsTranslate("Spectrum", "Select a photo to preview")
                    color: picker.theme.colors.muted
                    font { family: picker.theme.fontFamily; pixelSize: picker.theme.fontSize }
                }
            }

            ShellButton {
                id: usePhoto
                Layout.fillWidth: true
                label: qsTranslate("Spectrum", "Use photo")
                enabled: preview.status === Image.Ready
                fontFamily: picker.theme.fontFamily
                fontSize: picker.theme.fontSize
                backgroundColor: picker.theme.colors.surface_alt
                foregroundColor: picker.theme.colors.foreground
                onClicked: picker.usePreview()
            }
        }
    }
}
