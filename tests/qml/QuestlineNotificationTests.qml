import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../../configs/spectrum-shell" as Shell
import "../../configs/spectrum-shell/NotificationStyle.js" as NotificationStyle
import "../../configs/spectrum-shell/NotificationSound.js" as NotificationAudioPolicy

Scope {
    id:shell
    property var colors:({background:"#111111",surface:"#222222",surface_alt:"#333333",foreground:"#eeeeee",muted:"#aaaaaa",accent:"#ffbb00"})
    property var notificationHistory:[]
    property int nextToastId:0
    property alias toastNotifications:toastModel
    property string backendDir:Quickshell.env("SPECTRUM_NOTIFICATION_TEST_DIR")
    property var fixtures:[]
    property var updatesRequests:[]
    QtObject {
        id: notificationSounds
        property bool enabled: true
        property var events: []
        function toggle() { enabled = !enabled; }
        function play(event) { events = events.concat([event]); }
    }
    QtObject {
        id: questlineSounds
        property var events: []
        function play(event) { events = events.concat([event]); }
    }
    Component {
        id: persistedSounds
        Shell.NotificationSound {
            backendDir: shell.backendDir
            settingsPath: shell.backendDir + "/sound-toggle-test.ini"
        }
    }
    function openOnFocused(method){updatesRequests=updatesRequests.concat([method]);}
    ListModel {id:toastModel}
    property bool gamingActive:false
    readonly property bool gamingSoundsMuted: gamingActive
    property bool doNotDisturb:false
    QtObject { id: bar; property bool expanded:false }
    QtObject { id: breakReminders; property bool inputBlocked:false }
    Shell.GamingHydration {
        id: gamingHydration
        toastModel: shell.toastNotifications
        gaming: shell.gamingActive
        paused: shell.doNotDisturb || breakReminders.inputBlocked
        collapseDelay: 100
    }
    function focusedBar() { return bar; }
    property bool nativeMode:false
    property var notificationServer:nativeMode ? liveNotificationServer : fakeNotificationServer
    QtObject {id:fakeNotificationServer;property var trackedNotifications:({values:[]})}
    NotificationServer {
        id:liveNotificationServer
        actionsSupported:true
        persistenceSupported:true
        onNotification:notification=>shell.acceptNotification(notification)
    }
    QtObject {
        id:testTheme
        property var colors:shell.colors
        property string fontFamily:"sans-serif"
        property int fontSize:14
        property string barStyle:"full"
        property string barPosition:"top"
        property bool animationsEnabled:false
        property bool widgetBounceEnabled:false
    }
    Component {
        id:fakeNotification
        QtObject {
            property int id:0
            property bool tracked:false
            property string appName:"Questline"
            property string summary:"Hydration reminder"
            property string body:"3/12 today"
            property string image:""
            property string desktopEntry:""
            property int urgency:1
            property string appIcon:""
            property var hints:({"x-questline-kind":"hydration","x-questline-reminder-token":"reminder"})
            property var actions:[]
            property int expireTimeout:10
            signal closed(int reason)
            function dismiss(){closed(NotificationCloseReason.Dismissed);notificationServer.trackedNotifications={values:notificationServer.trackedNotifications.values.filter(item=>item.id!==id)};}
            function expire(){closed(NotificationCloseReason.Expired);notificationServer.trackedNotifications={values:notificationServer.trackedNotifications.values.filter(item=>item.id!==id)};}
        }
    }
    function notificationIcon(notification){return notification.appIcon;}
    function makeNotification(id,patch) {
        const item=fakeNotification.createObject(shell,Object.assign({id:id},patch || {}));
        fixtures=fixtures.concat([item]);notificationServer.trackedNotifications={values:notificationServer.trackedNotifications.values.concat([item])};acceptNotification(item);return item;
    }
    // SHELL_NOTIFICATION_METHODS
    FloatingWindow {
        id:window
        implicitWidth:420;implicitHeight:1000
        visible:true
        Column {
            id:stack;width:400
            Repeater {
                id:cards
                model:toastModel
                Shell.NotificationToast {
                    id:card
                    visible: !gamingHydration.compact || model.notificationId !== gamingHydration.compactId
                    required property var model
                    theme:testTheme
                    notification:model
                    presented:true
                    width:stack.width
                    // TOAST_DISMISS_HANDLER
                    onDismissed:shell.removeToast(model.toastId)
                    onActionInvoked:identifier=>shell.invokeNotificationAction(model.notificationId,identifier)
                    Timer {
                        interval:Math.max(1,card.model.expiresAt-Date.now())
                        running:card.revealed && card.model.expiresAt>0
                        onTriggered:shell.expireNotification(card.model.notificationId)
                    }
                }
            }
        }
        Shell.HydrationStatus {
            id: waterIcon
            anchors { top: parent.top; right: parent.right }
            width: implicitWidth
            height: implicitHeight
            visible: gamingHydration.compact && !gamingHydration.paused
            busy: gamingHydration.busy
            onDrinkRequested: shell.invokeNotificationAction(gamingHydration.reminderId, "questline-drink")
        }
    }
    Shell.NotificationCenter {
        id:center
        theme:testTheme
        notificationModel:notificationServer.trackedNotifications
        history:shell.notificationHistory
        doNotDisturb:false
        soundsEnabled: notificationSounds.enabled
        onToggleSounds: notificationSounds.toggle()
        expanded:false
        topInset:8
        onDismissHistory:item=>shell.notificationHistory=shell.notificationHistory.filter(row=>row.notificationId!==item.notificationId)
        onActionRequested:(id,action)=>shell.invokeNotificationAction(id,action)
        onQuestlineDrinkRequested:item=>shell.invokeNotificationAction(item.notificationId,"questline-drink")
        onUpdatesRequested:item=> {
                    shell.openOnFocused("openUpdates");
                    center.dismissItem(item.notificationId);
                }
    }
    TestCase {
        name:"QuestlineNotifications"
        when:true
        onCompletedChanged:if(completed){console.log("Questline notifications:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit();}
        function settle(){tryVerify(()=>questlineNotificationActions.job===null && questlineNotificationActions.queue.length===0,5000);wait(30);}
        function init(){shell.gamingActive=false;shell.doNotDisturb=false;bar.expanded=false;breakReminders.inputBlocked=false;shell.updatesRequests=[];settle();toastModel.clear();shell.nativeMode=qtest_results.functionName.startsWith("test_native_");if(!shell.nativeMode)fakeNotificationServer.trackedNotifications={values:[]};shell.notificationHistory=[];shell.colors={background:"#111111",surface:"#222222",surface_alt:"#333333",foreground:"#eeeeee",muted:"#aaaaaa",accent:"#ffbb00"};}
        function cleanup(){center.expanded=false;if(shell.nativeMode)for(const item of Array.from(liveNotificationServer.trackedNotifications.values))item.dismiss();settle();toastModel.clear();if(!shell.nativeMode)fakeNotificationServer.trackedNotifications={values:[]};for(const item of shell.fixtures)item.destroy();shell.fixtures=[];}
        function test_swarm_sound_plays_once_for_new_notification(){
            questlineSounds.events = [];
            const item = makeNotification(901, {hints:{"x-questline-kind":"swarm"}});
            compare(questlineSounds.events.length, 1);
            compare(questlineSounds.events[0], "swarm");
            acceptNotification(item);
            compare(questlineSounds.events.length, 1);
            makeNotification(902, {appName:"Other app"});
            compare(questlineSounds.events.length, 1);
        }
        function test_fallback_notification_sound_plays_once(){
            notificationSounds.events = [];
            const item = makeNotification(910, {appName:"Test app", hints:{}});
            compare(notificationSounds.events.join(","), "notification");
            acceptNotification(item);
            item.body = "Updated";
            wait(30);
            compare(notificationSounds.events.length, 1);
        }
        function test_timer_uses_its_own_sound(){
            notificationSounds.events = [];
            makeNotification(911, {appName:"SpectrumOS", hints:{"x-spectrum-sound":"timer"}});
            compare(notificationSounds.events.join(","), "timer");
        }
        function test_sound_toggle_mutes_notifications_and_timer(){
            notificationSounds.events = [];
            questlineSounds.events = [];
            notificationSounds.enabled = true;
            const button = findChild(center, "notification-center-sounds");
            verify(button);
            button.activate();
            verify(!notificationSounds.enabled);
            compare(button.label, "Sounds: off");
            makeNotification(920, {appName:"Test app", hints:{}});
            makeNotification(921, {appName:"SpectrumOS", hints:{"x-spectrum-sound":"timer"}});
            makeNotification(922);
            compare(notificationSounds.events.length, 0);
            compare(questlineSounds.events.length, 0);
            button.activate();
            verify(notificationSounds.enabled);
            compare(button.label, "Sounds: on");
            makeNotification(923, {appName:"Test app", hints:{}});
            compare(notificationSounds.events.join(","), "notification");
        }
        function test_sound_preference_survives_component_recreation(){
            let sounds = persistedSounds.createObject(shell);
            verify(sounds.enabled);
            sounds.toggle();
            verify(!sounds.enabled);
            sounds.play("notification");
            verify(!sounds.notificationSound.running);
            sounds.destroy();
            wait(50);
            sounds = persistedSounds.createObject(shell);
            verify(!sounds.enabled);
            sounds.toggle();
            verify(sounds.enabled);
            sounds.destroy();
            wait(30);
        }
        function test_native_widget_timer_completion_sound(){
            notificationSounds.events = [];
            simpleTimer.setDuration(1);
            simpleTimer.startCountdown();
            tryVerify(()=>notificationSounds.events.length === 1, 4000);
            compare(notificationSounds.events[0], "timer");
            verify(simpleTimer.countdownFinished);
            wait(150);
            compare(notificationSounds.events.length, 1);
        }
        function test_sound_policy_preserves_app_sounds_and_silence(){
            const cases = [
                {appName:"Telegram Desktop"}, {desktopEntry:"org.telegram.desktop"},
                {appName:"WhatsApp"}, {appName:"Whatsie"}, {appName:"Questline"},
                {hints:{"suppress-sound":true}}, {hints:{"sound-file":"/tmp/custom.wav"}},
                {hints:{"sound-name":"message-new-instant"}}, {hints:{value:50}}
            ];
            for (const value of cases)
                compare(NotificationAudioPolicy.eventFor(value, false), "");
            compare(NotificationAudioPolicy.eventFor({appName:"Test app"}, true), "");
        }
        function test_muted_notifications_are_silent(){
            notificationSounds.events = [];
            shell.doNotDisturb = true;
            makeNotification(912, {appName:"Test app", hints:{}});
            shell.doNotDisturb = false;
            shell.gamingActive = true;
            makeNotification(913, {appName:"SpectrumOS", hints:{"x-spectrum-sound":"timer"}});
            compare(notificationSounds.events.length, 0);
        }
        function test_hydration_reminder_sound_excludes_progress_and_replacements(){
            questlineSounds.events = [];
            const item = makeNotification(903);
            compare(questlineSounds.events.join(","), "hydration");
            acceptNotification(item);
            compare(questlineSounds.events.length, 1);
            makeNotification(904, {hints:{"x-questline-kind":"hydration-progress"}});
            compare(questlineSounds.events.length, 1);
        }
        function test_purple_and_blue_remain_fixed_after_palette_changes(){
            try {
            makeNotification(1,{summary:"The Swarm",hints:{"x-questline-kind":"swarm"},expireTimeout:10000});makeNotification(2);
            wait(50);compare(cards.itemAt(0).color,"#180a26");compare(cards.itemAt(1).color,"#071930");
            shell.colors={surface:"#ff0000",surface_alt:"#00ff00",foreground:"#111111",muted:"#222222",accent:"#ff00ff"};wait(30);
            compare(cards.itemAt(0).palette.accent,"#a855f7");compare(cards.itemAt(1).palette.accent,"#38bdf8");compare(cards.itemAt(1).color,"#071930");
            }catch(e){console.warn("fixed_colors",e.message,String(e.stack));throw e;}
        }
        function test_notification_center_keeps_blue_and_can_record_a_drink(){
            try {
            makeNotification(55,{hints:{"x-questline-kind":"hydration","x-questline-reminder-token":"center-reminder"}});center.expanded=true;wait(100);
            const list=findChild(center,"notification-center-items");list.forceLayout();wait(40);
            const entry=list.itemAtIndex(0);verify(entry!==null);compare(entry.color,"#071930");
            mouseClick(findChild(entry,"notification-center-drink"));settle();compare(toastModel.count,0);compare(notificationServer.trackedNotifications.values.length,0);
            }catch(e){console.warn("notification_center",e.message,String(e.stack));throw e;}
        }
        function test_legacy_icons_and_ordinary_notifications_are_classified_correctly(){
            compare(NotificationStyle.kind({appName:"Questline",appIcon:"/icons/notification_swarm.png"}),"swarm");
            compare(NotificationStyle.kind({appName:"Questline",appIcon:"/icons/hydration.png",summary:"Hydration Reminder"}),"hydration");
            compare(NotificationStyle.kind({appName:"Other",hints:{"x-questline-kind":"hydration"}}),"");
            compare(NotificationStyle.palette({appName:"Other"},shell.colors).accent,shell.colors.accent);
        }
        function test_water_remains_visible_past_five_seconds_and_has_drink_button(){
            try {
            makeNotification(3);wait(50);compare(toastModel.get(0).expiresAt,0);
            const button=findChild(cards.itemAt(0),"notification-actions").itemAt(0);compare(button.label,"Drink");
            wait(5200);compare(toastModel.count,1);verify(cards.itemAt(0).revealed);
            }catch(e){console.warn("water_persistent",e.message,String(e.stack));throw e;}
        }
        function test_drink_button_records_once_and_closes_only_its_reminder(){
            try {
            makeNotification(4);wait(50);const button=findChild(cards.itemAt(0),"notification-actions").itemAt(0);
            mouseClick(button);mouseClick(button);settle();compare(toastModel.count,0);compare(notificationServer.trackedNotifications.values.length,0);
            }catch(e){console.warn("drink_button",e.message,String(e.stack));throw e;}
        }
        function test_drink_errors_keep_the_reminder_open_for_retry(){
            makeNotification(5,{hints:{"x-questline-kind":"hydration","x-questline-reminder-token":"force-error"}});invokeNotificationAction(5,"questline-drink");settle();compare(toastModel.count,1);verify(toastModel.get(0).body.includes("Try again"));compare(toastModel.get(0).actionBusy,false);
        }
        function test_ctrl_space_dismisses_without_drinking(){makeNotification(6);dismissLatestNotification();settle();compare(toastModel.count,0);compare(notificationServer.trackedNotifications.values.length,0);}
        function test_replacement_expires_old_reminder_without_acknowledging_it(){
            const old=makeNotification(7);makeNotification(8,{body:"4/12 today"});settle();compare(toastModel.count,1);compare(toastModel.get(0).notificationId,8);
        }
        function test_many_other_notifications_do_not_evict_water(){
            makeNotification(9);for(let i=20;i<34;i++)makeNotification(i,{appName:"Other",summary:"A message",hints:{},expireTimeout:10000});compare(toastModel.count,10);verify(Array.from({length:toastModel.count},(_,i)=>toastModel.get(i)).some(item=>item.notificationId===9));
        }
        function nativeNotification(kind,token,body) {
            Quickshell.execDetached(["notify-send","--app-name=Questline","--expire-time=0","--hint=string:x-questline-kind:"+kind,"--hint=string:x-questline-reminder-token:"+token,kind==="swarm"?"Notification Swarm":"Hydration reminder",body]);
        }
        function test_native_history_survives_destroyed_notifications_and_reopening() {
            for (let index = 0; index < 6; index++) {
                Quickshell.execDetached(["notify-send", "--app-name=History lifetime fixture", "--expire-time=0",
                    "--hint=string:fixture-data:native-hint", "Archived " + index, "Preserved body " + index]);
                tryCompare(toastModel, "count", 1, 3000);
                const id = toastModel.get(0).notificationId;
                expireNotification(id);
                tryCompare(toastModel, "count", 0, 3000);
                wait(20);
            }
            compare(shell.notificationHistory.length, 6);
            for (const row of shell.notificationHistory) {
                verify(row.notification === undefined);
                verify(row.hints === undefined);
                for (const value of Object.values(row))
                    verify(["string", "number", "boolean"].includes(typeof value));
            }
            gc();
            for (let index = 0; index < 25; index++) {
                center.expanded = true;
                const list = findChild(center, "notification-center-items");
                list.forceLayout();
                wait(5);
                compare(center.visibleItems.length, 6);
                verify(list.itemAtIndex(0) !== null);
                center.expanded = false;
            }
            center.dismissItem(shell.notificationHistory[0].notificationId);
            compare(shell.notificationHistory.length, 5);
        }
        function test_native_dbus_drink_action_closes_the_real_notification(){
            try {
            nativeNotification("hydration","native-drink","3/12 today");tryCompare(toastModel,"count",1,3000);wait(50);
            compare(toastModel.get(0).expiresAt,0);compare(cards.itemAt(0).palette.accent,"#38bdf8");
            mouseClick(findChild(cards.itemAt(0),"notification-actions").itemAt(0));settle();tryCompare(toastModel,"count",0,3000);compare(Array.from(liveNotificationServer.trackedNotifications.values).length,0);
            }catch(e){console.warn("native_drink",e.message,String(e.stack));throw e;}
        }
        function test_native_dbus_ctrl_space_dismisses_without_drinking(){
            nativeNotification("hydration","native-dismiss","3/12 today");tryCompare(toastModel,"count",1,3000);dismissLatestNotification();settle();compare(toastModel.count,0);compare(Array.from(liveNotificationServer.trackedNotifications.values).length,0);
        }
        function test_native_mouse_close_dismisses_persistent_notification(){
            Quickshell.execDetached(["notify-send","--app-name=Mouse close test","--expire-time=0","Persistent notification","Close using the mouse."]);
            tryCompare(toastModel,"count",1,3000);
            compare(toastModel.get(0).expiresAt,0);
            const button=findChild(cards.itemAt(0),"notification-dismiss");
            verify(button);
            mouseClick(button);
            tryCompare(toastModel,"count",0,3000);
            compare(Array.from(liveNotificationServer.trackedNotifications.values).length,0);
        }
        function test_native_dbus_refresh_replaces_the_existing_card(){
            nativeNotification("hydration","native-refresh","3/12 today");tryCompare(toastModel,"count",1,3000);
            nativeNotification("hydration","native-refresh","4/12 today");tryVerify(()=>toastModel.count===1 && toastModel.get(0).body==="4/12 today",3000);compare(Array.from(liveNotificationServer.trackedNotifications.values).length,1);
        }
        function test_toasts_during_gaming_and_widgets_only_dnd_suppresses() {
            makeNotification(990, {appName:"Other", hints:{}, expireTimeout:0});
            for (const gaming of [false, true]) {
                shell.gamingActive = gaming;
                for (const widget of [false, true]) {
                    bar.expanded = widget;
                    shell.doNotDisturb = false;
                    verify(toastPolicy.shown);
                    compare(toastPolicy.layer, gaming ? WlrLayer.Overlay : WlrLayer.Top);
                    shell.doNotDisturb = true;
                    verify(!toastPolicy.shown);
                }
            }
            shell.doNotDisturb = false;
            breakReminders.inputBlocked = true;
            compare(toastPolicy.layer, WlrLayer.Top);
        }
        function test_gaming_water_icon_records_one_drink() {
            shell.gamingActive = true;
            makeNotification(950, { hints: {"x-questline-kind":"hydration", "x-questline-reminder-token":"compact-drink"} });
            compare(cards.count, 1);
            verify(!waterIcon.visible);
            tryCompare(waterIcon, "visible", true);
            verify(!cards.itemAt(0).visible);
            verify(!toastPolicy.shown);
            compare(toastModel.count, 1);
            mouseClick(waterIcon);
            settle();
            tryCompare(waterIcon, "visible", false);
            compare(toastModel.count, 0);
        }
        function test_only_hydration_reminders_compact_and_leave_game_restores_toast() {
            makeNotification(951);
            makeNotification(952, { appName: "Other", hints: {}, expireTimeout: 0 });
            wait(150);
            compare(cards.count, 2);
            verify(!waterIcon.visible);
            shell.gamingActive = true;
            tryCompare(cards.itemAt(0), "visible", false);
            verify(cards.itemAt(1).visible);
            verify(waterIcon.visible);
            shell.doNotDisturb = true;
            verify(!waterIcon.visible);
            shell.doNotDisturb = false;
            verify(waterIcon.visible);
            shell.gamingActive = false;
            tryCompare(cards.itemAt(0), "visible", true);
            verify(!waterIcon.visible);
        }
        function test_native_thunar_replacement_updates_and_expires() {
            Quickshell.execDetached(["notify-send", "--app-name=Thunar", "--expire-time=0", "Writing data to device", "Please wait before removing the drive."]);
            tryCompare(toastModel, "count", 1, 3000);
            const id = toastModel.get(0).notificationId;
            compare(toastModel.get(0).expiresAt, 0);
            Quickshell.execDetached(["notify-send", "--app-name=Thunar", "--replace-id=" + id, "--expire-time=100", "Device can be removed", "Unmount completed."]);
            tryVerify(() => toastModel.count === 1 && toastModel.get(0).summary === "Device can be removed", 3000);
            verify(toastModel.get(0).expiresAt > 0);
            tryCompare(toastModel, "count", 0, 3000);
        }
        function test_native_thunar_finish_changes_only_timeout() {
            Quickshell.execDetached(["notify-send", "--app-name=Thunar", "--expire-time=0", "Writing data to device", "Please wait before removing the drive."]);
            tryCompare(toastModel, "count", 1, 3000);
            const id = toastModel.get(0).notificationId;
            const cardId = toastModel.get(0).toastId;
            Quickshell.execDetached(["notify-send", "--app-name=Thunar", "--replace-id=" + id, "--expire-time=200", "Writing data to device", "Please wait before removing the drive."]);
            tryVerify(() => toastModel.count === 1 && toastModel.get(0).expiresAt > 0, 3000);
            compare(toastModel.get(0).toastId, cardId);
            tryCompare(toastModel, "count", 0, 3000);
            compare(Array.from(liveNotificationServer.trackedNotifications.values).length, 0);
        }
        function test_native_thunar_close_removes_persistent_toast() {
            Quickshell.execDetached(["notify-send", "--app-name=Thunar", "--expire-time=0", "Writing data to device", "Please wait before removing the drive."]);
            tryCompare(toastModel, "count", 1, 3000);
            const id = toastModel.get(0).notificationId;
            Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.CloseNotification", String(id)]);
            tryCompare(toastModel, "count", 0, 3000);
        }
        function test_native_stable_update_button_opens_widget_once(){
            Quickshell.execDetached(["notify-send","--app-name=SpectrumOS Updates","--expire-time=0","--hint=string:x-spectrumos-kind:stable-updates","Fresh loot on Stable","1 SpectrumOS package update is ready."]);
            tryCompare(toastModel,"count",1,3000);wait(50);
            compare(toastModel.get(0).expiresAt,0);
            const button=findChild(cards.itemAt(0),"notification-actions").itemAt(0);compare(button.label,"Open Updates");
            mouseClick(button);wait(30);compare(shell.updatesRequests.length,1);compare(shell.updatesRequests[0],"openUpdates");compare(toastModel.count,0);
        }
        function test_stable_update_center_button_opens_widget(){
            makeNotification(80,{appName:"SpectrumOS Updates",summary:"Fresh loot on Stable",hints:{"x-spectrumos-kind":"stable-updates"},expireTimeout:15000});
            center.expanded=true;wait(100);const list=findChild(center,"notification-center-items");list.forceLayout();wait(40);
            const entry=list.itemAtIndex(0);verify(entry!==null);const button=findChild(entry,"notification-center-open-updates");verify(button.visible);
            mouseClick(button);wait(30);compare(shell.updatesRequests.length,1);compare(shell.updatesRequests[0],"openUpdates");compare(toastModel.count,0);
        }
        function test_stable_update_survives_hidden_toast_and_retains_history_action(){
            try {
            window.visible=false;
            const notice=makeNotification(81,{appName:"SpectrumOS Updates",appIcon:"/usr/share/spectrumos/branding/logo.svg",summary:"Fresh loot on Stable",hints:{"x-spectrumos-kind":"stable-updates"},expireTimeout:0});
            wait(100);
            compare(toastModel.count,1);compare(toastModel.get(0).expiresAt,0);
            window.visible=true;
            notice.expire();settle();
            verify(NotificationStyle.isStableUpdate(shell.notificationHistory[0]));
            compare(shell.notificationHistory[0].iconSource,"/usr/share/spectrumos/branding/logo.svg");
            center.expanded=true;wait(100);
            const list=findChild(center,"notification-center-items");list.forceLayout();wait(40);
            const entry=list.itemAtIndex(0);verify(entry!==null);
            const icon=findChild(entry,"notification-center-spectrum-icon");verify(icon.visible);
            tryCompare(icon,"status",Image.Ready);
            mouseClick(findChild(entry,"notification-center-open-updates"));
            compare(shell.updatesRequests.length,1);
            }catch(e){console.warn("stable_history",e.message,String(e.stack));throw e;}
        }
        function test_hydration_clear_withdraws_reminder_without_recording_drink(){
            makeNotification(82);
            makeNotification(83,{appName:"Other",hints:{},expireTimeout:0});
            const clear=fakeNotification.createObject(shell,{id:84,appName:"Questline",hints:{"x-questline-kind":"hydration-clear"}});
            fixtures=fixtures.concat([clear]);
            acceptNotification(clear);settle();
            compare(toastModel.count,1);compare(toastModel.get(0).appName,"Other");
            compare(shell.notificationHistory.length,1);compare(shell.notificationHistory[0].appName,"Other");
            verify(!clear.tracked);
        }
        function test_z_preview(){
            const file=Quickshell.env("SPECTRUM_NOTIFICATION_SCREENSHOT");if(!file)return;
            makeNotification(70,{summary:"Notification Swarm",body:"Your backlog called. It would like a word.",hints:{"x-questline-kind":"swarm"},expireTimeout:10000});makeNotification(71);wait(150);
            let done=false;stack.grabToImage(result=>{result.saveToFile(file);done=true;});tryVerify(()=>done,5000);
        }
        function test_hydration_progress_is_blue_and_expires(){
            makeNotification(40);makeNotification(41,{summary:"Drink recorded",hints:{"x-questline-kind":"hydration-progress"},expireTimeout:40});wait(150);compare(toastModel.count,0);
        }
    }
}
