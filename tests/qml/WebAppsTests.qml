import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell

Scope {
TestCase {
    name: "WebApps"
    visible: true
    width: 640
    height: 600
    when: true
    onCompletedChanged: if (completed) { console.log("Web Apps UI:",qtest_results.passCount,"passed",qtest_results.failCount,"failed"); Qt.quit(); }
    Shell.WebApps {
        id: editor
        anchors.fill: parent
        backendDir: Quickshell.env("SPECTRUM_WEBAPPS_FIXTURE")
        theme: ({fontFamily:"monospace",fontSize:12,colors:{background:"#111111",surface:"#222222",surface_alt:"#333333",foreground:"#eeeeee",muted:"#aaaaaa",accent:"#66ccee",error:"#ff6666"}})
    }
    function init() {
        tryCompare(editor,"busy",false,5000);
        editor.clearForm();
        editor.error="";
    }
    function test_01_preview_then_create() {
        editor.command("list",{});
        tryCompare(editor,"busy",false,5000);
        compare(editor.apps.length,0);
        findChild(editor,"webapps-url").text="example.com";
        findChild(editor,"webapps-preview").clicked();
        tryVerify(()=>editor.preview && !editor.busy,5000);
        compare(findChild(editor,"webapps-name").text,"Example");
        compare(findChild(editor,"webapps-url").text,"https://example.com/");
        const brave = findChild(editor,"webapps-browser-brave");
        const chrome = findChild(editor,"webapps-browser-chrome");
        verify(brave !== null && chrome !== null);
        verify(brave.checked);
        chrome.clicked();
        verify(chrome.checked);
        verify(!brave.checked);
        compare(editor.browserChoice, "chrome");
        findChild(editor,"webapps-name").text="Personal";
        findChild(editor,"webapps-save").clicked();
        tryVerify(()=>editor.apps.length===1 && !editor.busy,5000);
        compare(editor.apps[0].name,"Personal");
        compare(editor.apps[0].browser,"chrome");
        compare(editor.preview,null);
        compare(editor.browserChoice,"brave");
    }
    function test_02_edit_preserves_form_on_error() {
        editor.edit(editor.apps[0]);
        compare(editor.editingId,"a");
        compare(editor.browserChoice,"chrome");
        findChild(editor,"webapps-name").text="Unsaved draft";
        editor.command("save",{fail:true});
        tryCompare(editor,"error","Fixture failure",5000);
        tryCompare(editor,"busy",false,5000);
        compare(findChild(editor,"webapps-name").text,"Unsaved draft");
        compare(editor.editingId,"a");
    }
    function test_03_busy_request_does_not_overlap() {
        editor.command("preview",{url:"example.com"});
        verify(editor.busy);
        editor.command("remove",{id:"a"});
        compare(editor.action,"preview");
        tryCompare(editor,"busy",false,5000);
        compare(editor.apps.length,1);
    }
    function test_04_remove_and_empty_state() {
        editor.removeId="a";
        editor.command("remove",{id:"a"});
        tryVerify(()=>!editor.busy && editor.apps.length===0,5000);
        compare(editor.removeId,"");
    }
}
}
