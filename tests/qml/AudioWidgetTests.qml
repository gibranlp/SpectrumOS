import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell
Scope {
 QtObject { id: audio; property real volume:0.42; property bool muted:false }
 QtObject { id: node; property string name:"test-output"; property bool isSink:true;property bool isStream:false;property bool ready:true;property var audio:audio }
 QtObject {
  id:theme
  property var colors:({foreground:"#eeeeee",background:"#111111",surface:"#222222",surface_alt:"#333333",accent:"#66ccee",muted:"#aaaaaa",accent_alt:"#eeccee",error:"#ff0000"})
  property string fontFamily:"sans-serif"
  property int fontSize:14
  property bool actionBusy:false
  property string actionError:""
  property bool animationsEnabled:false
  property bool widgetBounceEnabled:false
  property bool gamingActive:false
  property string barPosition:"left"
  property string barStyle:"full"
  property int panelLeftInset:52
  property int panelTopInset:0
  property bool volumeAvailable:false
  property bool volumeMuted:false
  property var volumeNode:node
  property var audioNodes:[]
  property int volumePercent:Math.round(audio.volume*100)
  property var audioDevices:({available:true,volume:"42%",sinks:[{id:"1",name:"test-output",label:"Test output",default:true,balance_supported:true,balance_percent:0,volume_percent:42,volume:"42%",muted:false},{id:"2",name:"test-2",label:"Second output",volume_percent:42},{id:"3",name:"test-3",label:"Third output",volume_percent:42},{id:"4",name:"test-4",label:"Fourth output",volume_percent:42}],sources:[{id:"5",name:"test-input",label:"Test input",volume_percent:50,balance_supported:true,balance_percent:0},{id:"6",name:"mono-input",label:"Mono input",volume_percent:50,balance_supported:false,balance_percent:0}]})
  property var media:({available:false,playing:false,title:"",artist:"",canSeek:false})
  property var mediaPlayers:[]
  property bool mediaChoiceRequired:false
  property string mediaPendingAction:""
  property string selectedMediaId:""
  function selectMediaPlayer(id) {
   selectedMediaId = id;
   mediaPendingAction = "";
  }
  property var waveSamples:[]
  property var overview:({font_families:[]})
  property var keyboardLayout:({layouts:[],label:"Test"})
  property var network:({available:false,profiles:[],wifi:{},ethernet:{},networks:[]})
  property var performance:({available:false,modes:[]})
  property var displays:({monitors:[],arrangement:"right"})
  property var workspaceAssignments:({workspace_monitors:{}})
  property var brightness:({devices:[],error:""})
  property string brightnessActionError:""
  property var screensaverSettings:({enabled:false,timeout:300,effect:"matrix"})
  property bool screensaverBusy:false
  property string screensaverError:""
  property bool performancePending:false
  function backend(name) { return "/usr/bin/true"; }
  property var balanceChanges: []
  function setAudioBalance(kind,target,percent) { balanceChanges=balanceChanges.concat([[kind,target,percent]]); }
  property var volumeChanges: []
  property bool audioVolumeBusy: false
  function setAudioVolume(kind,target,percent) { volumeChanges=volumeChanges.concat([[kind,target,percent]]); }
  function refreshControls() {}
  function dismissMediaChoice() {}
  function runAction(command) {}
 }
 Shell.BarWidget { id:panel;targetScreen:Quickshell.screens[0];theme:theme;expanded:true }
 TestCase {
  name:"FullAudio"
  when:true
  onCompletedChanged:if(completed){console.log("Full audio:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit();}
  function test_balance_on_outputs_and_inputs() {
   const scroll=findChild(panel,"audio-scroll");
   for(const [name,kind,target] of [["audio-output-devices","sink","test-output"],["audio-input-devices","source","test-input"]]) {
    const repeater=findChild(panel,name);
    tryVerify(()=>!!repeater.itemAt(0),3000);
    const item=repeater.itemAt(0);
    const slider=findChild(item,"device-balance");
    scroll.contentY=Math.max(0,item.mapToItem(scroll.contentItem,0,0).y-40);
    wait(120);
    verify(slider.visible);
    mousePress(slider,slider.width*0.5,slider.height/2);
    mouseMove(slider,slider.width*0.85,slider.height/2,40);
    verify(slider.pressed);
    verify(!scroll.interactive);
    const change=theme.balanceChanges[theme.balanceChanges.length-1];
    compare(change[0],kind);compare(change[1],target);verify(change[2]>40);
    mouseRelease(slider,slider.width*0.85,slider.height/2);
    verify(scroll.interactive);
    const center=findChild(item,"device-balance-center");
    mouseClick(center,center.width/2,center.height/2);
    compare(theme.balanceChanges[theme.balanceChanges.length-1],[kind,target,0]);
   }
   const inputs=findChild(panel,"audio-input-devices");
   verify(!findChild(inputs.itemAt(1),"device-balance").visible);
   scroll.contentY=0;
  }
  function test_device_drag_in_scroll_panel() {
   const repeater=findChild(panel,"audio-output-devices");
   tryVerify(() => !!repeater.itemAt(0),3000);
   const slider=findChild(repeater.itemAt(0),"device-volume");
   wait(150);
   console.log("Slider geometry",slider.objectName,slider.width,slider.height,JSON.stringify(slider.mapToItem(null,0,0)));
   mousePress(slider,slider.width*0.3,slider.height/2);
   mouseMove(slider,slider.width*0.75,slider.height/2+20,40);
   console.log("Press state",slider.objectName,slider.pressed,findChild(panel,"audio-scroll").interactive,JSON.stringify(theme.volumeChanges));
   verify(slider.pressed);
   verify(!findChild(panel,"audio-scroll").interactive);
   verify(theme.volumeChanges[theme.volumeChanges.length-1][2]>60);
   mouseRelease(slider,slider.width*0.75,slider.height/2+20);
   verify(findChild(panel,"audio-scroll").interactive);
  }
  function test_master_drag_in_scroll_panel() {
   const slider=findChild(panel,"master-volume");
   wait(150);
   console.log("Master state",slider.enabled,slider.width,slider.height,slider.value);
   console.log("Slider geometry",slider.objectName,slider.width,slider.height,JSON.stringify(slider.mapToItem(null,0,0)));
   mousePress(slider,slider.width*0.3,slider.height/2);
   mouseMove(slider,slider.width*0.75,slider.height/2+20,40);
   console.log("Master dragged",slider.pressed,slider.value,audio.volume);
   console.log("Press state",slider.objectName,slider.pressed,findChild(panel,"audio-scroll").interactive,JSON.stringify(theme.volumeChanges));
   verify(slider.pressed);
   verify(theme.volumeChanges[theme.volumeChanges.length-1][2]>60);
   verify(!findChild(panel,"audio-scroll").interactive);
   mouseRelease(slider,slider.width*0.75,slider.height/2+20);
   verify(findChild(panel,"audio-scroll").interactive);
  }
  function test_media_choices_pulse_until_player_is_selected() {
   const choices = findChild(panel, "media-player-choices");
   const scroll = findChild(panel, "audio-scroll");
   try {
    theme.mediaPlayers = [
     {id:"first", name:"First", status:"Playing", title:"Track one", selected:false},
     {id:"second", name:"Second", status:"Paused", title:"Track two", selected:false},
    ];
    tryCompare(choices, "count", 2);
    const first = choices.itemAt(0);
    const second = choices.itemAt(1);
    const firstCue = findChild(first, "media-player-cue");
    const secondCue = findChild(second, "media-player-cue");
    compare(first.border.width, 0);
    scroll.contentY = scroll.contentHeight - scroll.height;

    theme.animationsEnabled = true;
    theme.mediaPendingAction = "next";
    const pending = firstCue.opacity;
    panel.highlightMediaChoices();
    tryVerify(() => first.mapToItem(scroll, 0, 0).y >= 0);
    tryVerify(() => firstCue.opacity > pending);
    compare(firstCue.opacity, secondCue.opacity);
    tryCompare(firstCue, "opacity", pending);
    compare(first.border.width, 1);
    compare(second.border.width, 1);

    theme.animationsEnabled = false;
    theme.mediaPendingAction = "previous";
    panel.highlightMediaChoices();
    wait(250);
    compare(secondCue.opacity, pending);
    mouseClick(second, second.width / 2, second.height / 2);
    compare(theme.selectedMediaId, "second");
    compare(theme.mediaPendingAction, "");
    compare(firstCue.opacity, 0);
    compare(second.border.width, 0);
   } catch (error) {
    console.warn("media_choices", error.message, String(error.stack));
    throw error;
   } finally {
    theme.animationsEnabled = false;
    theme.mediaPendingAction = "";
    theme.mediaPlayers = [];
    scroll.contentY = 0;
   }
  }
  function test_more_panel_fills_right_edge_in_all_bar_positions() {
   const previous = theme.barPosition;
   const surface = findChild(panel, "bar-widget-surface");
   for (const position of ["top", "bottom", "left", "right"]) {
    theme.barPosition = position;
    panel.open("extras");
    wait(40);
    const geometry = panel.panelGeometry;
    const top = position === "top" ? 34 : 8;
    const bottom = position === "bottom" ? 34 : 8;
    const right = position === "right" ? 52 : 0;
    compare(surface.motionEdge, "right");
    compare(geometry.x + geometry.width, panel.width - right);
    compare(geometry.y, top);
    compare(geometry.height, panel.height - top - bottom);
    const outer = findChild(panel, "audio-scroll");
    verify(!outer.interactive);
    compare(outer.contentY, 0);
    const query = findChild(panel, "bar-extras-search");
    const list = findChild(panel, "bar-extras-results");
    verify(list.height > 100);
    tryCompare(query, "activeFocus", true);
    query.text = "no_such_widget";
    tryCompare(list, "count", 0);
    panel.expanded = false;
    wait(20);
    compare(surface.transform[0].effectiveEdge, "right");
    verify(surface.transform[0].x > 0);
    compare(surface.transform[0].y, 0);
   }
   theme.barPosition = previous;
   panel.open("audio");
  }
  function test_settings_grow_to_content_then_scroll_at_shell_bottom() {
   const previous=theme.barPosition;
   const surface=findChild(panel,"bar-widget-surface");
   const scroll=findChild(panel,"audio-scroll");
   try {
    surface.viewportHeight=1400;
    for(const page of ["displays","wifi"]) {
     panel.open(page);wait(80);
     const compact=surface.height;
     if(page==="displays") theme.displays={arrangement:"right",monitors:Array.from({length:8},(_,i)=>({name:"Display-"+i,resolution:"1920x1080",refresh:"60Hz",scale:"1",transform:0,primary:i===0,mode_choices:[],scale_choices:[1]}))};
     else theme.network={available:true,profiles:[],wifi:{},ethernet:{},networks:Array.from({length:40},(_,i)=>({ssid:"Network "+i,signal:80,security:"Open",active:false,saved:false}))};
     tryVerify(()=>surface.height>820 && surface.height>=compact,3000);
     for(const edge of ["top","bottom","left","right"]) {
      theme.barPosition=edge;wait(40);
      compare(surface.height,surface.availableHeight);
      verify(surface.attachBottom);
      compare(surface.attachLeft, edge === "left");
      compare(surface.attachRight, edge !== "left");
      verify(scroll.contentHeight>scroll.height);
      scroll.contentY=scroll.contentHeight-scroll.height;verify(scroll.contentY>0);
     }
     if(page==="displays") theme.displays={monitors:[],arrangement:"right"};
     else theme.network={available:false,profiles:[],wifi:{},ethernet:{},networks:[]};
     tryVerify(()=>surface.height<surface.availableHeight,3000);
     verify(!surface.attachTop);
    }
   } catch(error) {console.warn("settings_growth",error.message,String(error.stack));throw error;}
   finally {theme.barPosition=previous;surface.viewportHeight=Qt.binding(()=>panel.height);panel.open("audio");}
  }

 }
}
