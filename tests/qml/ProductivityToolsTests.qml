import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell

Scope {
    TestCase {
        id: tests
        name: "ProductivityTools"
        visible: true
        width: 396
        height: 344
        when: true
        property var theme: ({fontFamily:"sans-serif",fontSize:14,colors:{background:"#111111",surface:"#222222",surface_alt:"#333333",foreground:"#eeeeee",muted:"#aaaaaa",accent:"#66ccee",error:"#ff6666"}})
        onCompletedChanged: if (completed) { console.log("Productivity UI:",qtest_results.passCount,"passed",qtest_results.failCount,"failed"); Qt.quit(); }
        Shell.NightColor {
            id: night
            anchors.fill: parent
            backendDir: Quickshell.env("SPECTRUM_PRODUCTIVITY_FIXTURE")
            theme: tests.theme
        }
        Shell.ClipboardHistory {
            id: clipboard
            anchors.fill: parent
            visible: false
            backendDir: Quickshell.env("SPECTRUM_PRODUCTIVITY_FIXTURE")
            theme: tests.theme
        }
        function test_00_compact_night_controls_fit_and_times_remain_editable() {
            night.active=true;
            tryVerify(()=>night.loaded && !night.busy,5000);
            const enabled=findChild(night,"night-color-enabled");
            const scheduled=findChild(night,"night-color-scheduled");
            compare(enabled.mapToItem(night,0,0).y,scheduled.mapToItem(night,0,0).y);
            const start=findChild(night,"night-color-start");
            const end=findChild(night,"night-color-end");
            verify(start.enabled && end.enabled);
            verify(start.font.pixelSize>=32 && end.font.pixelSize>=32);
            const apply=findChild(night,"night-color-apply");
            verify(apply.mapToItem(night,0,apply.height).y<=night.height+1);
            scheduled.clicked();
            verify(!start.enabled && !end.enabled);
            scheduled.clicked();
            verify(start.enabled && end.enabled);
            night.active=false;
        }
        function test_01_night_load_edit_apply_and_error() {
            night.active=true;
            tryVerify(()=>night.loaded && !night.busy,5000);
            compare(findChild(night,"night-color-start").text,"20:00");
            findChild(night,"night-color-start").text="21:30";
            const enabled = findChild(night,"night-color-enabled");
            enabled.clicked();
            verify(enabled.value && enabled.checked);
            findChild(night,"night-color-temperature").value=3800;
            findChild(night,"night-color-apply").clicked();
            tryVerify(()=>!night.busy && night.state.settings.start==="21:30",5000);
            compare(night.state.settings.temperature,3800);
            verify(night.state.settings.enabled);
            findChild(night,"night-color-start").text="wrong";
            findChild(night,"night-color-apply").clicked();
            tryCompare(night,"error","Invalid time",5000);
            compare(findChild(night,"night-color-start").text,"wrong");
            night.active=false;
        }
        function test_02_clipboard_controls_and_close_privacy() {
            night.visible=false;
            clipboard.visible=true;
            clipboard.active=true;
            tryVerify(()=>clipboard.items.length===1 && !clipboard.busy,5000);
            findChild(clipboard,"clipboard-pause").clicked();
            tryVerify(()=>!clipboard.busy && !clipboard.preferences.enabled,5000);
            const persistence = findChild(clipboard,"clipboard-persistence");
            persistence.clicked();
            verify(clipboard.confirmPersistence);
            compare(clipboard.preferences.persistent,false);
            verify(!persistence.checked);
            clipboard.preferences = Object.assign({},clipboard.preferences,{persistent:true});
            verify(persistence.checked);
            clipboard.preferences = Object.assign({},clipboard.preferences,{persistent:false});
            verify(!persistence.checked);
            clipboard.confirmPersistence=false;
            clipboard.operation("copy",{id:"a"});
            tryVerify(()=>!clipboard.busy && clipboard.message.length>0,5000);
            clipboard.operation("clear",{});
            tryVerify(()=>!clipboard.busy && clipboard.items.length===0,5000);
            clipboard.active=false;
            compare(clipboard.items.length,0);
            compare(findChild(clipboard,"clipboard-search").text,"");
        }
        function test_03_narrow_layout_and_reload() {
            tests.width=430;
            clipboard.active=true;
            clipboard.refresh();
            tryCompare(clipboard,"busy",false,5000);
            verify(clipboard.width===430);
            clipboard.active=false;
        }
        function test_04_screenshot_thumbnail_renders() {
            clipboard.items = [{
                id: "capture",
                mime: "image/png",
                preview: "Screenshot",
                pinned: false,
                screenshot: true,
                thumbnail: "iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAFElEQVR4nGNkYPjPAANMDEgAhQMAJHgBBSuUekUAAAAASUVORK5CYII="
            }];
            const results = findChild(clipboard, "clipboard-results");
            tryVerify(() => results.itemAtIndex(0) !== null);
            const thumbnail = results.itemAtIndex(0).children[0].children.find(item => item.objectName === "clipboard-thumbnail");
            verify(thumbnail !== undefined);
            tryCompare(thumbnail, "status", Image.Ready);
        }
    }
}
