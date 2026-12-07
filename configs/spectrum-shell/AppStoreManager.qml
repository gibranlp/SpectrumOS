import QtQuick
import Quickshell.Io

Item {
    id: manager
    required property var theme
    visible: false
    property bool viewing: false
    property string query: ""
    property string source: "all"
    property string page: "discover"
    property var results: []
    property var jobs: []
    property var backends: ({})
    property var selected: null
    property string detail: ""
    property string error: ""
    property string warnings: ""
    property int revision: 0
    property int searchingRevision: -1
    property bool searchPending: false
    property bool busy: searchProcess.running
    property bool acting: actionProcess.running
    property var actionPayload: ({})
    property string actionName: ""
    property string searchOutput: ""
    property string actionOutput: ""
    property string detailKey: ""
    property var queryCache: ({})
    property var searchRequest: ({})
    property bool forceRefresh: false
    readonly property var activeJob: jobs.find(job => job.active) || jobs[0] || null
    readonly property bool authenticating: activeJob !== null && activeJob.active && activeJob.phase === "authentication"
    signal installationRequested()

    function cacheKey(): string { return JSON.stringify([page,source,query.trim()]); }
    function search(force = false): void {
        revision++;
        if (page === "activity") { searchPending = false; return; }
        forceRefresh = force;
        const cached = queryCache[cacheKey()];
        if (!force && cached && Date.now()-cached.at < 600000) results = cached.results;
        searchPending = true; delay.restart();
    }
    function pump(): void {
        if (searchProcess.running || !searchPending || page === "activity") return;
        searchPending = false; searchingRevision = revision; searchOutput = "";
        searchRequest = {query:query,source:source,installed:page === "installed",refresh:forceRefresh,key:cacheKey()};
        searchProcess.exec([theme.backend("app-store-adapter"), "search"]);
    }
    function refresh(force = false): void { search(force); refreshJobs(); }
    function refreshJobs(): void {
        if (!jobsProcess.running) jobsProcess.exec([theme.backend("app-store-adapter"), "jobs"]);
    }
    function choose(item): void {
        if (acting) return;
        selected = item; detail = "Loading package details…";
        detailKey = item.key;
        action("details", {target:item});
    }
    function action(name, payload): void {
        if (acting) return;
        error = ""; actionName = name; actionPayload = payload; actionOutput = "";
        actionProcess.exec([theme.backend("app-store-adapter"), name]);
    }
    function install(): void {
        if (!selected || acting) return;
        action("start", {target:selected});
    }
    function remove(): void {
        if (!selected || acting || !selected.installed || selected.removable === false) return;
        action("remove", {target:selected});
    }
    function answer(value): void {
        if (!activeJob || !activeJob.prompt) return;
        action("answer", {id:activeJob.id, token:activeJob.prompt.token, answer:value});
    }
    onQueryChanged: search()
    onSourceChanged: search()
    onPageChanged: { selected = null; if (page === "installed" && source === "aur") source = "all"; if (page === "activity") {searchPending=false;refreshJobs();} else search(); }
    Timer { id: delay; interval:450; onTriggered:manager.pump() }
    Timer { interval:manager.activeJob && manager.activeJob.active ? 900 : 5000; repeat:true; running:manager.viewing; onTriggered:manager.refreshJobs() }
    Process {
        id: searchProcess
        stdinEnabled: true
        onStarted: write(JSON.stringify(manager.searchRequest)+"\n")
        stdout: StdioCollector { onStreamFinished:manager.searchOutput = text }
        onExited: (code,status) => {
            if (manager.searchingRevision === manager.revision) {
                try {
                    const result = JSON.parse(manager.searchOutput);
                    if (!result.ok) manager.error = result.error;
                    else {
                        manager.results = result.results; manager.backends = result.backends; manager.warnings = result.warnings.join("\n");
                        const cache = Object.assign({},manager.queryCache);
                        delete cache[manager.searchRequest.key];
                        if (!result.warnings.length) cache[manager.searchRequest.key] = {at:Date.now(),results:result.results};
                        const keys = Object.keys(cache);
                        for (let index=0; index<keys.length-60; index++) delete cache[keys[index]];
                        manager.queryCache=cache;
                    }
                } catch (error) { manager.error = qsTranslate("Spectrum", "Could not read the application search. Try again."); }
            }
            Qt.callLater(() => manager.pump());
        }
    }
    Process {
        id: actionProcess
        stdinEnabled: true
        onStarted: write(JSON.stringify(manager.actionPayload)+"\n")
        stdout: StdioCollector { onStreamFinished:manager.actionOutput = text }
        onExited: (code,status) => {
            try {
                const result = JSON.parse(manager.actionOutput);
                if (!result.ok) manager.error = result.error || "The action could not be completed.";
                else if (manager.actionName === "details" && manager.selected && manager.selected.key === manager.detailKey) manager.detail = result.detail;
                else if (["start","remove"].includes(manager.actionName)) { manager.queryCache=({}); manager.page = "activity"; manager.installationRequested(); }
            } catch (error) { manager.error = qsTranslate("Spectrum", "Could not read the App Store response."); }
            manager.refreshJobs();
        }
    }
    Process {
        id: jobsProcess
        stdinEnabled: true
        onStarted: write("{}\n")
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(text);
                if (result.ok) {
                    if (manager.jobs.some(old => old.active && result.jobs.some(job => job.id === old.id && !job.active))) manager.queryCache=({});
                    manager.jobs = result.jobs;
                }
            }
            catch(error) { manager.error = qsTranslate("Spectrum", "Could not read installation activity."); }
        } }
    }
}
