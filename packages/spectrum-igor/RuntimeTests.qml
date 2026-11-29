import QtQuick
import QtTest
import Spectrum.Igor 1.0 as Igor

Item {
    id: fixture
    width: 800
    height: 600
    Igor.IgorIllustration { id: illustration }
    Igor.IgorRoutine { id: routine; available: true; monitorNames: ["DP-1"] }
    Igor.IgorStage { id: stage; width: 800; height: 600; animationsEnabled: false }
    Igor.IgorNapStage { id: nap; width: 800; height: 600; animationsEnabled: false }
    Item {
        id: testRig
        property real unit: 1
        property real outfitSwing: 0
        property real outfitBounce: 0
        property bool active: true
    }
    TestCase {
        name: "IgorRuntimeContract"
        when: windowShown
        function cleanup() { routine.visitsEnabled = false; routine.retreat(); }
        function test_hidden_outfit_animation_pauses_and_resumes_data() {
            return [{tag:"pulse",type:"pulse",field:"cycle"},{tag:"spin",type:"spin",field:"spinPhase"},{tag:"particles",type:"particles",field:"clock"}];
        }
        function test_hidden_outfit_animation_pauses_and_resumes(data) {
            const component = Qt.createComponent(String(Igor.RuntimeInfo.faceAsset).replace("/igor/face.svg", "/IgorOutfitLayer.qml"));
            compare(component.status, Component.Ready);
            const animatedLayer = component.createObject(fixture, {rig:testRig, spec:{frame:[0,0,100,100],motion:{type:data.type,period:0.2}}});
            verify(animatedLayer !== null);
            animatedLayer.visible = true;
            testRig.active = true;
            wait(60);
            const before = animatedLayer[data.field];
            animatedLayer.visible = false;
            wait(30);
            const paused = animatedLayer[data.field];
            wait(60);
            compare(animatedLayer[data.field], paused);
            animatedLayer.visible = true;
            wait(60);
            verify(animatedLayer[data.field] !== paused);
            testRig.active = false;
            wait(30);
            const inactive = animatedLayer[data.field];
            wait(60);
            compare(animatedLayer[data.field], inactive);
            testRig.active = true;
            animatedLayer.destroy();
        }
        function test_supported_api_and_free_baseline() {
            compare(Igor.RuntimeInfo.apiVersion, 1);
            compare(Igor.RuntimeInfo.version, "0.3.7");
            compare(Igor.RuntimeInfo.freeOutfitIds, ["day-of-the-dead", "christmas", "christmas-lights", "winter", "detective", "star-trooper", "pirate"]);
            verify(String(Igor.RuntimeInfo.faceAsset).endsWith("/igor/face.svg"));
        }
        function test_star_trooper_assets_load() {
            const outfit = findChild(illustration, "igorSeasonalOutfit");
            findChild(illustration, "igorOutfitClock").running = false;
            outfit.outfitSelection = {mode: "manual", outfitId: "star-trooper"};
            compare(outfit.outfitId, "star-trooper");
            compare(outfit.layers.length, 5);
            tryCompare(outfit, "status", Image.Ready);
            outfit.outfitSelection = {mode: "auto", outfitId: "none"};
        }
        function test_pirate_asset_loads_for_visits_and_naps() {
            const visit = findChild(illustration, "igorSeasonalOutfit");
            const sleeping = findChild(nap, "igorSeasonalOutfit");
            findChild(illustration, "igorOutfitClock").running = false;
            visit.outfitSelection = {mode: "manual", outfitId: "pirate"};
            nap.outfitSelection = {mode: "manual", outfitId: "pirate"};
            compare(visit.outfitId, "pirate");
            compare(sleeping.outfitId, "pirate");
            tryCompare(visit, "status", Image.Ready);
            tryCompare(sleeping, "status", Image.Ready);
            verify(String(visit.source).endsWith("/igor/pirate-base.png"));
            visit.outfitSelection = {mode: "auto", outfitId: "none"};
            nap.outfitSelection = {mode: "auto", outfitId: "none"};
        }
        function test_manual_visit_works_without_accounts_or_network() {
            routine.visitsEnabled = true;
            verify(routine.greet());
            verify(routine.visiting);
            compare(routine.selectedMonitor, "DP-1");
            routine.retreat();
            verify(!routine.visiting);
        }
        function test_media_and_meeting_inputs() {
            routine.playing = true;
            routine.mediaKind = "music";
            verify(routine.musicPlaying);
            routine.meeting = true;
            verify(!routine.musicPlaying);
            routine.meeting = false;
            routine.mediaKind = "video";
            verify(routine.watching);
            routine.playing = false;
        }
        function test_shared_shell_motion_can_be_injected() {
            verify(stage.motionSurface !== null);
            verify(stage.motionViewportWidth > 0);
            stage.motionProgress = 0.5;
            compare(stage.motionProgress, 0.5);
        }
        function test_free_assets_load() {
            const outfit = findChild(illustration, "igorSeasonalOutfit");
            findChild(illustration, "igorOutfitClock").running = false;
            outfit.currentDate = new Date(2026, 10, 1);
            compare(outfit.outfitId, "day-of-the-dead");
            tryCompare(outfit, "status", Image.Ready);
        }
    }
}
