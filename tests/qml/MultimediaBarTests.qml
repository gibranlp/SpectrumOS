import QtQuick
import QtTest
import Quickshell
import "../../configs/spectrum-shell" as Shell
import "../../configs/spectrum-shell/ShellPalette.js" as ShellPalette
Scope {
    QtObject {
        id: theme
        property bool animationsEnabled: false
        property string barStyle: "islands"
        property string barPosition: "top"
        property int fontSize: 13
        property string fontFamily: "monospace"
        property bool volumeMuted: false
        property var media: ({available:true,playing:false,title:"Test song",artUrl:""})
        property var mediaPlayer: null
        property var waveSamples: Array(40).fill(50)
        property var idle: ({active:false})
        property var weather: ({icon:"W"})
        property var network: ({connection_type:"wifi"})
        property var colors: ({surface:"#232029",surface_alt:"#2e2c34",foreground:"#eff3fa",muted:"#a6afbe",accent:"#b293e6"})
        function workspacesForMonitor(name) {return [1,2,3,4,5];}
        function workspaceOccupied(id) {return false;}
        function workspaceGlyph(id,state) {return String(id);}
    }
    FloatingWindow { implicitWidth: 1920; implicitHeight: 1080; visible: true; Shell.MultimediaBar { id: bar; theme: theme; monitor: null; width: 1920; height: 40 } }
    Shell.BarExtras {id: extras;theme:theme;window:null;multimedia:true}
    TestCase {
        name: "Multimedia"
        function cleanup() {if(qtest_results.failed) console.warn("FAILED",qtest_results.functionName,JSON.stringify(bar.groups),bar.maskRect(3),bar.maskRect(4));}
        when: true
        onCompletedChanged: if(completed) {console.log("Multimedia:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit();}
        function test_geometry_data() {return [{tag:"top1080",position:"top",extent:1920},{tag:"bottom4k",position:"bottom",extent:3840},{tag:"left1080",position:"left",extent:1080},{tag:"right768",position:"right",extent:768}];}
        function test_geometry(data) {
            theme.barPosition=data.position;
            bar.vertical=["left","right"].includes(data.position);
            bar.width=bar.vertical?52:data.extent;bar.height=bar.vertical?data.extent:40;
            wait(40);
            compare(bar.groups.length,5);
            compare(bar.groups[2].start+bar.groups[2].length/2,data.extent/2);
            if (bar.vertical) {
                const clock = findChild(bar, "multimedia-clock");
                const title = findChild(bar, "multimedia-title");
                const previousExtent = Math.max(140, Math.min(290, data.extent * 0.28) - 2 * Math.max(0, clock.height - 26));
                verify(bar.groups[2].length >= previousExtent + 22);
                fuzzyCompare(title.verticalExtent, bar.groups[2].length - 135, 1);
            }
            compare(bar.groups[0].start,0);
            compare(bar.groups[4].start+bar.groups[4].length,data.extent);
            verify(bar.edgeExtent >= (bar.vertical ? 64 : 80));
            if(data.extent>=1920) compare(bar.edgeExtent,360);
            compare(bar.segments[0].start,0);
            compare(bar.segments[bar.segments.length-1].end,data.extent);
            for(const group of bar.groups) {
                verify(bar.segments.some(segment=>segment.start<=group.start && segment.end>=group.start+group.length));
            }
            if(data.extent>=1080) compare(bar.segments.length,5);
            const first=bar.maskRect(0);
            compare(bar.vertical?first.y:first.x,0);
            verify(first.width>0 && first.height>0);
        }
        function test_status_corner_clears_waveform() {
            bar.vertical=false;bar.width=1920;bar.height=40;bar.trailingStatusInset=140;
            wait(20);
            const waveform=findChild(bar,"multimedia-end-waveform");
            compare(waveform.x+waveform.width,bar.width-140);
            compare(bar.groups[4].start+bar.groups[4].length,bar.width);
            bar.vertical=true;bar.width=52;bar.height=1080;
            wait(20);
            compare(waveform.width,bar.width);
            bar.trailingStatusInset=0;
        }
        function test_wallpaper_palette_recolors_both_waveforms_and_title() {
            const original = theme.colors;
            const start = findChild(bar, "multimedia-start-waveform");
            const end = findChild(bar, "multimedia-end-waveform");
            const title = findChild(bar, "multimedia-title");
            const palette = Object.assign({}, original, {
                background: "#19191d", accent: "#7381a9", accent_alt: "#a9887b",
                success: "#78dba9", warning: "#f2c66d", error: "#ff8c9a"
            });
            theme.colors = ShellPalette.withFeatureAccents(palette);
            const colors = () => [start.edgeColor, start.centerColor, end.edgeColor, end.centerColor, title.textColor].map(String);
            const first = colors();
            compare(new Set(first).size, first.length, JSON.stringify(first));
            theme.colors = ShellPalette.withFeatureAccents(Object.assign({}, palette, {
                accent: "#995a98", accent_alt: "#6190bb", error: "#ffaba0"
            }));
            const second = colors();
            verify(second.every((color, index) => color !== first[index]), JSON.stringify([first, second]));
            theme.colors = original;
        }
        function test_artist_song_scroll_and_stash_disc() {
            bar.vertical=false;bar.width=1920;bar.height=40;
            theme.animationsEnabled=true;
            theme.mediaPlayer={identity:"Stash",desktopEntry:"stash",dbusName:"org.mpris.MediaPlayer2.stash"};
            theme.media={available:true,playing:true,artist:"Test artist",title:"A long song title that should overflow the center island and scroll automatically",artUrl:""};
            wait(30);
            const title=findChild(bar,"multimedia-title");
            const art=findChild(bar,"multimedia-artwork");
            compare(title.title,"Test artist - A long song title that should overflow the center island and scroll automatically");
            verify(title.measuredTextWidth>title.width);
            tryVerify(()=>title.scrollOffset>0);
            compare(art.width,art.height);
            verify(art.spinning);
            verify(art.rasterScale>=2);
            theme.media={available:true,playing:false,artist:"",title:"Short song",artUrl:""};
            wait(20);
            compare(title.title,"Short song");
            compare(title.scrollOffset,0);
            verify(!art.spinning);
            theme.animationsEnabled=false;theme.mediaPlayer=null;
        }
        function test_overflow() {
            for(const action of ["battery","bluetooth","notifications","time","control","igor"]) verify(extras.actions.some(item=>item.action===action),action);
            for(const action of ["keep-awake","weather","network","audio"]) verify(!extras.actions.some(item=>item.action===action),action);
        }
    }
}
