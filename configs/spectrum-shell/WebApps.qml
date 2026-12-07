pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "ShellPalette.js" as ShellPalette

ColumnLayout {
    id: widget
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(widget.theme.colors, "webapps")
    required property string backendDir
    property bool active: false
    property var apps: []
    property var preview: null
    property string browserChoice: "brave"
    property string editingId: ""
    property string removeId: ""
    property string iconPath: ""
    property string error: ""
    property string warning: ""
    property string action: ""
    property bool inFlight: false
    property bool responded: false
    readonly property bool busy: inFlight || backend.running
    spacing: 10

    component AppIcon: Image {
        property var bounds
        sourceClipRect: bounds ? Qt.rect(...bounds) : Qt.rect(0, 0, 0, 0)
        fillMode: Image.PreserveAspectFit
        cache: false
        asynchronous: true
    }

    function command(name, request): void {
        if (busy) return;
        error = "";
        warning = "";
        action = name;
        responded = false;
        inFlight = true;
        backend.exec([backendDir + "/webapps-adapter", name, JSON.stringify(request || {})]);
    }
    function clearForm(): void {
        browserChoice = "brave";
        editingId = "";
        preview = null;
        iconPath = "";
        urlField.text = "";
        nameField.text = "";
        domainsField.text = "";
        removeId = "";
    }
    function edit(app): void {
        browserChoice = app.browser === "chrome" ? "chrome" : "brave";
        editingId = app.id;
        preview = {icon: app.icon, icon_bounds: app.icon_bounds, domain: app.domain, url: app.url};
        iconPath = "";
        urlField.text = app.url;
        nameField.text = app.name;
        domainsField.text = app.allowed_domains.filter(d => d !== app.domain).join(", ");
        removeId = "";
        error = "";
    }
    onActiveChanged: if (active) {
        if (!busy) command("list", {});
        Qt.callLater(() => urlField.forceActiveFocus());
    }
    Component.onCompleted: if (active) {
        command("list", {});
        Qt.callLater(() => urlField.forceActiveFocus());
    }
    Process {
        id: backend
        onExited: Qt.callLater(() => {
            widget.inFlight = false;
            if (!widget.responded) widget.error = qsTranslate("Spectrum", "The Web Apps helper did not respond. Try again.");
        })
        stdout: StdioCollector {
            onStreamFinished: {
                widget.responded = true;
                try {
                    const result = JSON.parse(text);
                    if (!result.ok) {
                        widget.error = result.error || qsTranslate("Spectrum", "Could not complete the web app operation.");
                        return;
                    }
                    if (result.apps) widget.apps = result.apps;
                    if (result.warnings && result.warnings.length) widget.warning = result.warnings.join("\n");
                    if (result.preview) {
                        widget.preview = result.preview;
                        urlField.text = result.preview.url;
                        if (!widget.editingId || !nameField.text.trim()) nameField.text = result.preview.name;
                        widget.iconPath = "";
                        widget.warning = result.preview.warning || "";
                    }
                    if (widget.action === "save") widget.clearForm();
                    if (widget.action === "remove") {
                        if (widget.editingId === widget.removeId) widget.clearForm();
                        widget.removeId = "";
                    }
                } catch (error) {
                    widget.error = qsTranslate("Spectrum", "The Web Apps helper returned an invalid response.");
                }
            }
        }
    }
    Timer {
        interval: 1000
        running: widget.inFlight && !backend.running
        onTriggered: {
            widget.inFlight = false;
            if (!widget.responded) widget.error = qsTranslate("Spectrum", "Could not start the Web Apps helper.");
        }
    }
    FileDialog {
        id: iconPicker
        title: qsTranslate("Spectrum", "Choose a web app icon")
        nameFilters: [qsTranslate("Spectrum", "Images (*.png *.jpg *.jpeg *.webp *.ico *.svg)")]
        onAccepted: widget.iconPath = selectedFile.toString()
    }
    ThinScrollView {
        thumbColor: widget.theme.colors.muted
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ColumnLayout {
            width: parent.width
            spacing: 10
            Controls.TextField {
                id: urlField
                objectName: "webapps-url"
                Layout.fillWidth: true
                placeholderText: "youtube.com"
                enabled: !widget.busy
                selectByMouse: true
                color: widget.theme.colors.foreground
                placeholderTextColor: widget.theme.colors.muted
                font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                background: Rectangle { color: widget.theme.colors.surface_alt; radius: 8 }
                onAccepted: if (text.trim() && !widget.busy) widget.command("preview", {url: text})
            }
            RowLayout {
                Layout.fillWidth: true
                ShellButton {
                    objectName: "webapps-preview"
                    Layout.fillWidth: true
                    label: widget.busy && widget.action === "preview" ? qsTranslate("Spectrum", "Inspecting website…") : qsTranslate("Spectrum", "Preview website")
                    enabled: !widget.busy && urlField.text.trim().length > 0
                    fontFamily: widget.theme.fontFamily
                    fontSize: widget.theme.fontSize
                    backgroundColor: widget.theme.colors.surface_alt
                    foregroundColor: widget.theme.colors.foreground
                    onClicked: widget.command("preview", {url: urlField.text})
                }
                ShellButton {
                    label: qsTranslate("Spectrum", "Cancel")
                    enabled: !widget.busy
                    visible: !!widget.preview || widget.editingId.length > 0
                    fontFamily: widget.theme.fontFamily
                    fontSize: widget.theme.fontSize
                    backgroundColor: widget.theme.colors.surface_alt
                    foregroundColor: widget.theme.colors.foreground
                    onClicked: widget.clearForm()
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: !!widget.preview
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    AppIcon {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                        source: widget.iconPath || (widget.preview && widget.preview.icon ? "file://" + widget.preview.icon : "")
                        bounds: !widget.iconPath && widget.preview ? widget.preview.icon_bounds : null
                    }
                    Text {
                        Layout.fillWidth: true
                        text: widget.preview ? widget.preview.domain : ""
                        textFormat: Text.PlainText
                        color: widget.theme.colors.muted
                        elide: Text.ElideRight
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                    }
                    ShellButton {
                        label: qsTranslate("Spectrum", "Change icon")
                        enabled: !widget.busy
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: iconPicker.open()
                    }
                }
                Controls.TextField {
                    id: nameField
                    objectName: "webapps-name"
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Spectrum", "App name")
                    maximumLength: 120
                    enabled: !widget.busy
                    selectByMouse: true
                    color: widget.theme.colors.foreground
                    placeholderTextColor: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                    background: Rectangle { color: widget.theme.colors.surface_alt; radius: 8 }
                }
                Text {
                    text: qsTranslate("Spectrum", "Browser")
                    color: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                }
                RowLayout {
                    spacing: 12
                    Repeater {
                        model: [{choice:"brave", label:"Brave", icon:"brave-desktop"},
                            {choice:"chrome", label:"Google Chrome", icon:"google-chrome"}]
                        Controls.AbstractButton {
                            id: browserButton
                            required property var modelData
                            objectName: "webapps-browser-" + modelData.choice
                            implicitWidth: 132
                            implicitHeight: 88
                            enabled: !widget.busy
                            checkable: true
                            checked: widget.browserChoice === modelData.choice
                            Accessible.name: modelData.label
                            onClicked: widget.browserChoice = modelData.choice
                            background: Rectangle {
                                radius: 10
                                color: widget.theme.colors.surface_alt
                                border.width: browserButton.checked || browserButton.activeFocus ? 2 : 0
                                border.color: widget.featureAccent
                                opacity: browserButton.enabled ? 1 : 0.5
                            }
                            contentItem: Column {
                                spacing: 6
                                topPadding: 10
                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 36; height: 36
                                    source: Quickshell.iconPath(browserButton.modelData.icon)
                                    fillMode: Image.PreserveAspectFit
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: (browserButton.checked ? "✓ " : "") + browserButton.modelData.label
                                    color: browserButton.checked ? widget.featureAccent : widget.theme.colors.foreground
                                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                                }
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", "Each browser keeps its own sign-in data. Changing browsers may require signing in again.")
                    wrapMode: Text.Wrap
                    color: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                }
                Controls.TextField {
                    id: domainsField
                    objectName: "webapps-domains"
                    visible: false
                    Layout.fillWidth: true
                    placeholderText: qsTranslate("Spectrum", "Additional domains for legacy embedded apps")
                    enabled: !widget.busy
                    selectByMouse: true
                    color: widget.theme.colors.foreground
                    placeholderTextColor: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                    background: Rectangle { color: widget.theme.colors.surface_alt; radius: 8 }
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", "Each web app has its own browser profile. Sign-in windows share that app’s session, independently of your normal browser.")
                    wrapMode: Text.Wrap
                    color: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                }
                ShellButton {
                    objectName: "webapps-save"
                    Layout.fillWidth: true
                    label: widget.editingId ? qsTranslate("Spectrum", "Save changes") : qsTranslate("Spectrum", "Create web app")
                    enabled: !widget.busy && nameField.text.trim().length > 0 && urlField.text.trim().length > 0
                    fontFamily: widget.theme.fontFamily
                    fontSize: widget.theme.fontSize
                    backgroundColor: widget.featureAccent
                    foregroundColor: widget.theme.colors.background
                    onClicked: widget.command("save", {browser: widget.browserChoice, id: widget.editingId, name: nameField.text, url: urlField.text,
                        allowed_domains: domainsField.text.split(",").map(d => d.trim()).filter(d => d.length > 0),
                        preview_token: widget.preview ? widget.preview.token || "" : "", icon_path: widget.iconPath})
                }
            }
            Text {
                Layout.fillWidth: true
                text: qsTranslate("Spectrum", "Your web apps")
                color: widget.featureAccent
                font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
            }
            Text {
                Layout.fillWidth: true
                visible: widget.apps.length === 0
                text: qsTranslate("Spectrum", "No web apps yet. Enter a URL to get started.")
                color: widget.theme.colors.muted
                wrapMode: Text.Wrap
                font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
            }
            Repeater {
                model: widget.apps
                delegate: ColumnLayout {
                    id: row
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        Rectangle {
                            Layout.preferredWidth: 52
                            Layout.preferredHeight: 52
                            radius: 10
                            color: widget.theme.colors.surface_alt
                            AppIcon {
                                anchors.fill: parent
                                anchors.margins: 4
                                source: row.modelData.icon ? "file://" + row.modelData.icon : ""
                                bounds: row.modelData.icon_bounds
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: widget.featureAccent
                                font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 2; bold: true }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.domain
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: widget.theme.colors.muted
                                font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                            }
                        }
                        Repeater {
                            model: ["Open", "Edit", "Remove"]
                            ShellButton {
                                required property string modelData
                                label: qsTranslate("Spectrum", modelData)
                                enabled: !widget.busy
                                fontFamily: widget.theme.fontFamily
                                fontSize: widget.theme.fontSize
                                backgroundColor: widget.theme.colors.surface_alt
                                foregroundColor: widget.theme.colors.foreground
                                onClicked: {
                                    if (modelData === "Open") ApplicationLaunch.start(["uwsm", "app", "-t", "scope", "--", widget.backendDir + "/spectrum-webapp", row.modelData.id]);
                                    else if (modelData === "Edit") widget.edit(row.modelData);
                                    else widget.removeId = row.modelData.id;
                                }
                            }
                        }
                    }
                    RowLayout {
                        visible: widget.removeId === row.modelData.id
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: qsTranslate("Spectrum", "Remove this app and its saved sign-in data?")
                            wrapMode: Text.Wrap
                            color: widget.theme.colors.muted
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                        }
                        ShellButton {
                            label: qsTranslate("Spectrum", "Remove")
                            enabled: !widget.busy
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize
                            backgroundColor: widget.theme.colors.error
                            foregroundColor: widget.theme.colors.background
                            onClicked: widget.command("remove", {id: row.modelData.id})
                        }
                        ShellButton {
                            label: qsTranslate("Spectrum", "Cancel")
                            enabled: !widget.busy
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize
                            backgroundColor: widget.theme.colors.surface_alt
                            foregroundColor: widget.theme.colors.foreground
                            onClicked: widget.removeId = ""
                        }
                    }
                }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: widget.error.length > 0 || widget.warning.length > 0
        text: widget.error || widget.warning
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: widget.error ? widget.theme.colors.error : widget.theme.colors.muted
        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
    }
}
