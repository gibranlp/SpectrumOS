import QtQuick 2.11
import QtTest 1.2
import "../../configs/sddm/themes/spectrumos/Components" as Theme

TestCase {
    id: root
    name: "SddmLockout"
    width: 800
    height: 800
    visible: true
    when: windowShown
    property font font: Qt.font({family:"sans-serif",pointSize:14})
    property var palette: ({text:"white",highlight:"cyan"})
    property var config: ({ForceLastUser:"true", ForcePasswordFocus:"true", ForceHideCompletePassword:"false",
        ForceRightToLeft:"false", RoundCorners:18, LockoutStatusFile:"/tmp/spectrum-test-no-lockout-status.json",
        TranslateUsernamePlaceholder:"User", TranslatePasswordPlaceholder:"Password", TranslateShowPassword:"Show password", TranslateLogin:"Sign in"})
    QtObject {
        id: colors
        property color background: "#111827"
        property color foreground: "white"
        property color accent: "cyan"
        property color color0: "#111827"
        property color color1: "cyan"
        property color color3: "cyan"
        property color color5: "cyan"
    }
    QtObject { id: keyboard; property bool capsLock: false }
    QtObject {
        id: textConstants
        property string userName: "User"
        property string password: "Password"
        property string login: "Sign in"
        property string capslockWarning: "Caps Lock is on"
        property string session: "Session"
    }
    ListModel { id: userModel; property int lastIndex: 0; ListElement { name:"fixture"; realName:"Fixture" } }
    ListModel { id: sessionModel; property int lastIndex: 0; ListElement { name:"Test session" } }
    QtObject {
        id: sddm
        property int calls: 0
        signal loginFailed()
        signal loginSucceeded()
        signal informationMessage(string message)
        function login(user, password, session) { calls++; }
    }
    Theme.LockoutStatus { id: status; polling: false; username: "fixture" }
    Theme.Input { id: input; width: 600 }
    function accountState(controller, seconds, rebootClears) {
        const entry = {locked:true,unlock_at_ms:seconds < 0 ? 0 : controller.now + seconds * 1000};
        controller.snapshot = {schema:1,generated_at_ms:controller.now,policy:{available:true,reboot_clears:rebootClears},users:{fixture:entry}};
    }
    function init() {
        status.username = "fixture";
        status.now = 1794960000000;
        status.snapshot = {};
        const state = findChild(input, "login-lockout");
        state.polling = false;
        wait(20);
        state.now = status.now;
        state.snapshot = {};
        input.authenticationBusy = false;
        input.failed = false;
        input.authenticationMessage = "";
        input.username = "fixture";
        findChild(input,"login-password").text = "";
        sddm.calls = 0;
    }
    function test_compact_message_fits_narrow_panels() {
        const state = findChild(input, "login-lockout");
        const label = findChild(input, "login-feedback");
        accountState(state, 600, true);
        for (const panelWidth of [220, 320, 600]) {
            input.width = panelWidth;
            wait(20);
            compare(label.text.split("\n").length, 2);
            compare(label.lineCount, 2);
            verify(label.contentWidth <= label.width + 1);
            verify(label.font.pointSize <= 10);
            verify(label.text.indexOf("10:00") >= 0);
            verify(label.text.indexOf("Wait or restart to try again.") >= 0);
        }
        input.width = 600;
    }
    function test_real_deadline_formats_and_expires() {
        accountState(status,65,true);
        verify(status.locked);
        compare(status.countdown,"1:05");
        verify(status.guidance.indexOf("restart")>=0);
        status.now += 1000;
        compare(status.countdown,"1:04");
        accountState(status,2,true);
        status.now += 2000;
        verify(!status.locked);
    }
    function test_permanent_lock_and_persistent_storage_guidance() {
        accountState(status,-1,true);
        compare(status.remaining,-1);
        verify(status.detail.indexOf("administrator")>=0);
        verify(status.guidance.indexOf("restart")<0);
        accountState(status,60,false);
        verify(status.guidance.indexOf("restart")<0);
    }
    function test_stale_status_and_other_users_do_not_block_login() {
        accountState(status,600,true);
        status.username = "other-user";
        verify(!status.locked);
        status.username = "fixture";
        verify(status.locked);
        status.now += 31000;
        verify(!status.known); verify(!status.locked);
    }
    function test_lockout_blocks_button_and_enter_submission() {
        const state = findChild(input,"login-lockout");
        const password = findChild(input,"login-password");
        password.text = "test-only";
        accountState(state,60,true);
        verify(input.locked);
        compare(password.text,"");
        verify(!password.enabled);
        const button = findChild(input,"login-submit");
        verify(!button.enabled);
        input.submit(); button.clicked();
        compare(sddm.calls,0);
        verify(findChild(input,"login-feedback").text.indexOf("1:00")>=0);
    }
    function test_expiry_restores_input_and_clears_old_failure() {
        const state = findChild(input,"login-lockout");
        input.failed = true;
        accountState(state,2,true);
        state.now += 2000;
        verify(!input.locked);
        verify(!input.failed);
        verify(findChild(input,"login-password").enabled);
    }
    function test_repeated_submission_is_guarded_and_failures_do_not_guess_a_lock() {
        const password = findChild(input,"login-password");
        for (let i=0; i<3; i++) {
            password.text = "test-only";
            input.submit(); input.submit();
            compare(sddm.calls,i+1);
            sddm.loginFailed();
            verify(!input.authenticationBusy);
            compare(password.text,"");
        }
        verify(!input.locked);
        verify(findChild(input,"login-feedback").text.indexOf("Sign-in failed")>=0);
    }
    function test_switching_user_clears_password_and_previous_feedback() {
        const state = findChild(input,"login-lockout");
        accountState(state,60,true);
        input.username = "other-user";
        verify(!input.locked);
        compare(findChild(input,"login-password").text,"");
        sddm.informationMessage("Test-only PAM message");
        compare(findChild(input,"login-feedback").text,"Test-only PAM message");
        input.username = "fixture";
        verify(input.locked);
        compare(input.authenticationMessage,"");
    }
}
