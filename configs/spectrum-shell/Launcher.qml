import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io

PanelWindow {
    id: launcher

    readonly property rect panelGeometry: Qt.rect(frame.x, frame.y, frame.width, frame.height)
    property var theme
    property bool expanded: false
    property var applicationEntries: []
    property string catalogSnapshot: ""
    readonly property string backendDir: Quickshell.env("SPECTRUM_SHELL_BACKEND_DIR") || "/usr/lib/spectrumos"
    property var searchResults: []
    property string searchWarning: ""
    property string searchError: ""
    property var previewData: null
    property var favoriteBrowsers: []
    property string defaultFavoriteBrowser: ""
    property int selectedBrowserIndex: 0
    readonly property var selectedResult: results.currentItem ? results.currentItem.entry : null
    readonly property bool favoriteSelected: selectedResult !== null && selectedResult.kind === "favorite"
    readonly property var favoriteBrowserChoices: {
        const entries = favoriteBrowsers.slice();
        const defaultIndex = entries.findIndex(browser => browser.id === defaultFavoriteBrowser);
        if (defaultIndex >= 0) entries.unshift(entries.splice(defaultIndex, 1)[0]);
        else entries.unshift({id:"", name:qsTranslate("Spectrum", "Default browser"), icon:"web-browser"});
        return entries;
    }
    function moveBrowserSelection(delta): void {
        const count = favoriteBrowserChoices.length;
        selectedBrowserIndex = (selectedBrowserIndex + delta + count) % count;
    }
    function activateSelected(): void {
        const browser = favoriteBrowserChoices[selectedBrowserIndex];
        launch(selectedResult, favoriteSelected && browser && browser.id ? browser.id : undefined);
    }
    readonly property var resultActions: {
        const entry=selectedResult;
        if (!entry) return [];
        if (entry.kind === "file") return [
            {id:"open",label:qsTranslate("Spectrum", "Open")},{id:"preview",label:qsTranslate("Spectrum", "Preview")},
            {id:"reveal",label:qsTranslate("Spectrum", "Reveal")},{id:"copy-path",label:qsTranslate("Spectrum", "Copy path")},
            {id:"create-task",label:qsTranslate("Spectrum", "Create task")}];
        if (entry.kind === "questline") {
            if (entry.section === "Tasks") return [{id:"edit",label:qsTranslate("Spectrum", "Edit")},{id:"focus",label:qsTranslate("Spectrum", "Focus 25 min")},{id:"complete",label:qsTranslate("Spectrum", "Complete")},{id:"campaign",label:qsTranslate("Spectrum", "Campaign")}];
            if (entry.section === "Scrolls") return [{id:"edit",label:qsTranslate("Spectrum", "Edit")}];
            if (entry.section === "Campaigns") return [{id:"new-task",label:qsTranslate("Spectrum", "New task")},{id:"new-scroll",label:qsTranslate("Spectrum", "New note")}];
        }
        return (entry.desktopActions || []).map(action => ({id:"desktop:"+action.id,label:action.name}));
    }
    function runResultAction(action): void {
        if (!selectedResult || activation.busy) return;
        const payload=Object.assign({},selectedResult,{kind:selectedResult.kind || "application",action:action});
        if (action !== "preview" && action !== "copy-path") expanded=false;
        activation.call(action === "preview" ? "preview" : "activate",payload);
    }
    Shortcut { sequence:"Ctrl+P"; enabled:launcher.expanded && launcher.selectedResult !== null && launcher.selectedResult.kind === "file"; onActivated:launcher.runResultAction("preview") }
    Shortcut { sequence:"Ctrl+Shift+C"; enabled:launcher.expanded && launcher.selectedResult !== null && launcher.selectedResult.kind === "file"; onActivated:launcher.runResultAction("copy-path") }
    BackendRequest {
        id: browserCatalog
        executable: launcher.backendDir + "/unified-search-adapter"
        onCompleted: value => {
            launcher.favoriteBrowsers = value.browsers || [];
            launcher.defaultFavoriteBrowser = value.defaultBrowser || "";
            launcher.selectedBrowserIndex = 0;
        }
    }
    readonly property var scopeIds: ["all", "application", "window", "file", "favorite", "questline", "tool", "calculation"]
    readonly property string searchScope: scopeIds[scope.currentIndex] || "all"
    property string submittedQuery: ""
    property string submittedScope: ""
    function refreshSearch(): void {
        searchResults = [];
        searchWarning = "";
        searchError = "";
        searchDelay.restart();
    }
    Timer {
        id: searchDelay
        interval: 200
        onTriggered: {
            if (!launcher.expanded || !search.text.trim()) return;
            if (globalSearch.running) { searchDelay.restart(); return; }
            launcher.submittedQuery = search.text;
            launcher.submittedScope = launcher.searchScope;
            globalSearch.exec([launcher.backendDir + "/unified-search-adapter", "search", JSON.stringify({query:search.text,scope:launcher.searchScope})]);
        }
    }
    Process {
        id: globalSearch
        stdout: StdioCollector {
            onStreamFinished: {
                if (!launcher.expanded) return;
                try {
                    const value = JSON.parse(text);
                    if (value.query !== search.text || value.scope !== launcher.searchScope) return;
                    if (!value.ok) { launcher.searchError = value.error || "Search failed."; return; }
                    launcher.searchResults = value.results || [];
                    launcher.searchWarning = value.warnings && value.warnings.length ? qsTranslate("Spectrum", "Some search sources are unavailable:") + " " + value.warnings.map(source => source === "file" ? qsTranslate("Spectrum", "Files & folders (index is preparing or unavailable)") : source).join(", ") : "";
                } catch (error) { launcher.searchError = qsTranslate("Spectrum", "Could not read search results."); }
            }
        }
    }
    BackendRequest {
        id: activation
        executable: launcher.backendDir + "/unified-search-adapter"
        onErrorChanged: if (error) { launcher.expanded = true; launcher.searchError = error; }
        onCompleted: value => {
            if (value.preview) launcher.previewData=value.preview;
            else if (launcher.expanded) launcher.searchWarning=qsTranslate("Spectrum", "Path copied");
        }
    }

    function refreshApplications(): void {
        if (!catalog.running) catalog.running = true;
    }

    Timer {
        interval: 2000
        running: launcher.expanded
        repeat: true
        onTriggered: launcher.refreshApplications()
    }

    Process {
        id: catalog
        command: [(Quickshell.env("SPECTRUM_SHELL_BACKEND_DIR") || "/usr/lib/spectrumos") + "/application-adapter", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const entries = JSON.parse(text).applications;
                    if (Array.isArray(entries) && text !== launcher.catalogSnapshot) {
                        launcher.applicationEntries = entries;
                        launcher.catalogSnapshot = text;
                    }
                } catch (error) {
                    console.warn("SpectrumShell application catalog:", error);
                }
            }
        }
    }
    property int leftInset: 0

    visible: motion.active
    color: "transparent"
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: launcher; enabled: expanded }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-launcher"
    anchors { top: true; bottom: true; left: true; right: true }

    function toggle(): void {
        expanded = !expanded;
    }

    function launch(entry, browserId): void {
        if (!entry)
            return;
        if (entry.kind && entry.kind !== "application") {
            if (activation.busy) return;
            expanded = false;
            const payload = Object.assign({}, entry);
            if (entry.kind === "favorite" && browserId !== undefined) payload.browser = browserId;
            activation.call("activate", payload);
            return;
        }
        expanded = false;
        ApplicationLaunch.start(["uwsm", "app", "-t", "scope", "--", entry.id + ".desktop"]);
    }

    onExpandedChanged: {
        if (!expanded) previewData=null;
        if (expanded) {
            refreshApplications();
            if (!browserCatalog.busy) browserCatalog.call("browsers", {});
            selectedBrowserIndex = 0;
            search.text = "";
            scope.currentIndex = 0;
            Qt.callLater(() => search.forceActiveFocus());
        } else {
            search.text = "";
            searchResults = [];
            searchWarning = "";
            searchDelay.stop();
            if (globalSearch.running) globalSearch.signal(15);
        }
    }

    ScriptModel {
        id: filteredApps
        values: {
            const query = search.text.trim().toLocaleLowerCase();
            const items = ["all", "application"].includes(launcher.searchScope) ? [...launcher.applicationEntries].filter(entry => entry.name && !entry.noDisplay) : [];
            const matches = query ? items.filter(entry => {
                const fields = [entry.name, entry.genericName, entry.comment, ...(entry.keywords || [])];
                return fields.some(value => (value || "").toLocaleLowerCase().includes(query));
            }) : items;
            matches.sort((left, right) => {
                const leftPrefix = query && left.name.toLocaleLowerCase().startsWith(query);
                const rightPrefix = query && right.name.toLocaleLowerCase().startsWith(query);
                if (leftPrefix !== rightPrefix)
                    return leftPrefix ? -1 : 1;
                return left.name.localeCompare(right.name);
            });
            const applications = matches.slice(0, query ? 24 : 80).map(entry => Object.assign({},entry,{kind:"application",genericName:"Application · " + (entry.genericName || entry.comment || "")}));
            return applications.concat(launcher.searchResults).sort((a,b) => {
                if (a.kind !== b.kind && (a.kind === "application" || b.kind === "application")) return a.kind === "application" ? -1 : 1;
                if (!query) return a.name.localeCompare(b.name);
                const prefixA = a.name.toLocaleLowerCase().startsWith(query);
                const prefixB = b.name.toLocaleLowerCase().startsWith(query);
                return prefixA !== prefixB ? prefixA ? -1 : 1 : a.name.localeCompare(b.name);
            });
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        MouseArea {
            anchors.fill: parent
            onClicked: launcher.expanded = false
        }
    }

    DockedSurface {
        dockTheme: launcher.theme
        bottomCentered: true
        dockMonitor: launcher.screen ? launcher.screen.name : ""
        id: frame
        transform: ShellMotion {
            id: motion
            surface: frame
            animationsEnabled: launcher.theme.animationsEnabled !== false
            bounceEnabled: launcher.theme.widgetBounceEnabled !== false
            expanded: launcher.expanded
            edge: "bottom"
            viewportWidth: launcher.screen.width
            viewportHeight: launcher.screen.height
        }
        undockedAttachBottom: true
        undockedWidth: Math.min(680, launcher.screen.width - 40)
        undockedHeight: Math.min(610, launcher.screen.height - 80)
        undockedX: (launcher.screen.width + launcher.leftInset - width) / 2
        undockedY: launcher.screen.height - height - ((launcher.theme.gamingDesktopHidden ?? launcher.theme.gamingActive) ? 0 : 8)

        radius: 32
        color: launcher.theme.colors.surface

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: qsTranslate("Spectrum", "Search")
                    color: launcher.theme.colors.foreground
                    font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize + 5; bold: true }
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: qsTranslate("Spectrum", "Esc to close")
                    color: launcher.theme.colors.muted
                    font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize - 2 }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 10
                color: launcher.theme.colors.background

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    verticalAlignment: Text.AlignVCenter
                    visible: search.text.length === 0
                    text: qsTranslate("Spectrum", "Search apps, windows, files, tasks…")
                    color: launcher.theme.colors.muted
                    font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize }
                }
                TextInput {
                    activeFocusOnTab: true
                    id: search
                    anchors.fill: parent
                    anchors.margins: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: launcher.theme.colors.foreground
                    selectionColor: launcher.theme.colors.accent
                    font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize }
                    objectName: "unified-search-query"
                    onTextChanged: { launcher.previewData=null; launcher.selectedBrowserIndex = 0; results.currentIndex = results.count > 0 ? 0 : -1; launcher.refreshSearch(); }
                    Keys.onEscapePressed: { if (launcher.previewData) launcher.previewData=null; else launcher.expanded=false; }
                    Keys.onDownPressed: results.currentIndex = Math.min(results.count - 1, results.currentIndex + 1)
                    Keys.onUpPressed: results.currentIndex = Math.max(0, results.currentIndex - 1)
                    Keys.onLeftPressed: event => {
                        if (launcher.favoriteSelected && event.modifiers === Qt.NoModifier) launcher.moveBrowserSelection(-1);
                        else event.accepted = false;
                    }
                    Keys.onRightPressed: event => {
                        if (launcher.favoriteSelected && event.modifiers === Qt.NoModifier) launcher.moveBrowserSelection(1);
                        else event.accepted = false;
                    }
                    Keys.onReturnPressed: event => { if ((event.modifiers & Qt.ControlModifier) && launcher.selectedResult && launcher.selectedResult.kind === "file") launcher.runResultAction("open"); else launcher.activateSelected(); }
                    Keys.onEnterPressed: event => { if ((event.modifiers & Qt.ControlModifier) && launcher.selectedResult && launcher.selectedResult.kind === "file") launcher.runResultAction("open"); else launcher.activateSelected(); }
                }
            }

            Flow {
                id: scope
                objectName: "unified-search-scope"
                Layout.fillWidth: true
                property int currentIndex: 0
                readonly property var labels: [qsTranslate("Spectrum", "All sources"), qsTranslate("Spectrum", "Applications"), qsTranslate("Spectrum", "Open windows"), qsTranslate("Spectrum", "Files & folders"), qsTranslate("Spectrum", "Favorites"), "Questline", qsTranslate("Spectrum", "Desktop tools"), qsTranslate("Spectrum", "Calculator")]
                spacing: 6
                onCurrentIndexChanged: launcher.refreshSearch()
                Repeater {
                    model: scope.labels
                    ShellButton {
                        required property int index
                        required property string modelData
                        readonly property bool selected: scope.currentIndex === index
                        objectName: "unified-search-source-" + launcher.scopeIds[index]
                        label: modelData
                        width: Math.min(implicitWidth, scope.width)
                        fontFamily: launcher.theme.fontFamily
                        fontSize: launcher.theme.fontSize
                        backgroundColor: selected ? launcher.theme.colors.accent : launcher.theme.colors.surface_alt
                        foregroundColor: selected ? launcher.theme.colors.background : launcher.theme.colors.foreground
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: selected
                        onClicked: {
                            scope.currentIndex = index;
                            search.forceActiveFocus();
                        }
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: launcher.searchError || launcher.searchWarning || (globalSearch.running ? qsTranslate("Spectrum", "Searching…") : (launcher.favoriteSelected ? qsTranslate("Spectrum", "← / → choose a browser · Enter opens the favorite") : qsTranslate("Spectrum", "Files and folders across your computer · = for calculations · Enter to open or copy")))
                color: launcher.theme.colors.muted
                font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize - 2 }
            }
            Text {
                text: results.count + qsTranslate("Spectrum", " results")
                color: launcher.theme.colors.muted
                font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize - 2 }
            }
            Flow {
                objectName:"unified-result-actions"
                Layout.fillWidth:true
                spacing:6
                Repeater {
                    objectName:"unified-action-buttons"
                    model:launcher.resultActions
                    ShellButton {
                        required property var modelData
                        objectName:"unified-action-"+modelData.id
                        label:modelData.label
                        fontFamily:launcher.theme.fontFamily; fontSize:launcher.theme.fontSize-1
                        backgroundColor:launcher.theme.colors.surface_alt; foregroundColor:launcher.theme.colors.foreground
                        enabled:!activation.busy
                        onClicked:launcher.runResultAction(modelData.id)
                    }
                }
            }
            ColumnLayout {
                visible:launcher.previewData !== null
                Layout.fillWidth:true; Layout.fillHeight:true
                RowLayout {
                    Layout.fillWidth:true
                    Text { Layout.fillWidth:true; text:launcher.previewData ? launcher.previewData.name : ""; textFormat:Text.PlainText; elide:Text.ElideMiddle; color:launcher.theme.colors.accent; font.bold:true; font.pixelSize:launcher.theme.fontSize }
                    ShellButton { label:qsTranslate("Spectrum", "Back"); fontFamily:launcher.theme.fontFamily; fontSize:launcher.theme.fontSize; backgroundColor:launcher.theme.colors.surface_alt; foregroundColor:launcher.theme.colors.foreground; onClicked:launcher.previewData=null }
                }
                Image {
                    visible:launcher.previewData !== null && launcher.previewData.kind === "image"
                    Layout.fillWidth:true; Layout.fillHeight:true
                    source:visible ? launcher.previewData.url : ""
                    sourceSize:Qt.size(1200,900)
                    fillMode:Image.PreserveAspectFit; asynchronous:true
                }
                Flickable {
                    visible:launcher.previewData !== null && launcher.previewData.kind === "text"
                    Layout.fillWidth:true; Layout.fillHeight:true
                    clip:true; contentHeight:previewText.implicitHeight
                    TextEdit {
                        id:previewText
                        width:parent.width
                        text:launcher.previewData ? launcher.previewData.text || "" : ""
                        textFormat:TextEdit.PlainText; wrapMode:TextEdit.Wrap
                        readOnly:true; selectByMouse:true
                        color:launcher.theme.colors.foreground
                        font.family:launcher.theme.fontFamily; font.pixelSize:launcher.theme.fontSize
                    }
                }
            }

            ListView {
                id: results
                visible:launcher.previewData === null
                objectName: "unified-search-results"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: filteredApps
                onCountChanged: currentIndex = count > 0 ? 0 : -1
                onCurrentIndexChanged: { launcher.selectedBrowserIndex = 0; launcher.previewData=null; }

                delegate: Rectangle {
                    id: searchResultRow
                    required property var modelData
                    required property int index
                    readonly property var entry: modelData
                    width: ListView.view.width
                    height: Math.max(54, launcher.theme.fontSize * 3 + 12) + (entry.kind === "favorite" ? browserFooter.implicitHeight + 8 : 0)
                    radius: 9
                    color: ListView.isCurrentItem ? launcher.theme.colors.surface_alt : launcher.theme.colors.surface

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.bottomMargin: searchResultRow.entry.kind === "favorite" ? browserFooter.implicitHeight + 8 : 0
                        spacing: 12

                        IconImage {
                            source: Quickshell.iconPath(modelData.icon || "application-x-executable", true)
                            implicitWidth: 30
                            implicitHeight: 30
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: launcher.theme.colors.foreground
                                font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize; bold: true }
                            }
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: [modelData.source || "", modelData.genericName || modelData.comment || qsTranslate("Spectrum", "Application")].filter(value => value).join(" · ")
                                elide: Text.ElideRight
                                color: launcher.theme.colors.muted
                                font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize - 2 }
                            }
                        }
                    }

                    RowLayout {
                        id: browserFooter
                        objectName: "unified-favorite-browsers"
                        visible: searchResultRow.entry.kind === "favorite"
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 52; rightMargin: 10; bottomMargin: 6 }
                        height: implicitHeight
                        spacing: 8
                        Text {
                            text: qsTranslate("Spectrum", "Open in ")
                            color: launcher.theme.colors.muted
                            font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize - 2 }
                        }
                        Flow {
                            id: browserChoices
                            objectName: "unified-favorite-browser-choices"
                            Layout.fillWidth: true
                            spacing: 5
                            Repeater {
                                model: searchResultRow.entry.kind === "favorite" ? launcher.favoriteBrowserChoices : []
                                ShellButton {
                                    id: browserButton
                                    required property var modelData
                                    required property int index
                                    readonly property bool selected: searchResultRow.ListView.isCurrentItem && launcher.selectedBrowserIndex === index
                                    objectName: "unified-favorite-browser-" + (modelData.id || "default")
                                    implicitWidth: 34
                                    implicitHeight: 34
                                    label: browserIcon.status === Image.Ready ? "" : modelData.name.slice(0,1)
                                    fontFamily: launcher.theme.fontFamily
                                    fontSize: launcher.theme.fontSize
                                    backgroundColor: selected ? launcher.theme.colors.accent : launcher.theme.colors.surface_alt
                                    foregroundColor: selected ? launcher.theme.colors.background : launcher.theme.colors.foreground
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.checked: selected
                                    Accessible.name: qsTranslate("Spectrum", "Open in ") + modelData.name
                                    Image {
                                        id: browserIcon
                                        anchors.centerIn: parent
                                        width: 20; height: 20
                                        fillMode: Image.PreserveAspectFit
                                        source: Quickshell.iconPath(browserButton.modelData.icon || "web-browser", true)
                                        visible: status === Image.Ready
                                    }
                                    ShellToolTip {
                                        parent: browserButton
                                        theme: launcher.theme
                                        visible: browserHover.hovered
                                        text: qsTranslate("Spectrum", "Open in ") + browserButton.modelData.name
                                    }
                                    HoverHandler {
                                        id: browserHover
                                        onHoveredChanged: if (hovered) {
                                            results.currentIndex = searchResultRow.index;
                                            launcher.selectedBrowserIndex = browserButton.index;
                                        }
                                    }
                                    onClicked: launcher.launch(searchResultRow.entry, modelData.id || undefined)
                                }
                            }
                        }
                        Text {
                            Layout.maximumWidth: 130
                            text: launcher.favoriteBrowserChoices[searchResultRow.ListView.isCurrentItem ? launcher.selectedBrowserIndex : 0] ? launcher.favoriteBrowserChoices[searchResultRow.ListView.isCurrentItem ? launcher.selectedBrowserIndex : 0].name : ""
                            elide: Text.ElideRight
                            color: launcher.theme.colors.foreground
                            font { family: launcher.theme.fontFamily; pixelSize: launcher.theme.fontSize - 2 }
                        }
                    }

                    KeyboardAction {
                        anchors.fill: parent
                        anchors.bottomMargin: searchResultRow.entry.kind === "favorite" ? browserFooter.implicitHeight + 8 : 0
                        onActivated: launcher.launch(modelData)
                    }
                }
            }
        }
    }

}
