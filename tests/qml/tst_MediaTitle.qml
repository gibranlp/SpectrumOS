import QtQuick
import QtTest
import "../../configs/spectrum-shell" as Shell

Item {
    width: 600
    height: 100
    Shell.ScrollingTitle {
        id: title
        width: 220
        height: 28
        centered: true
        autoScroll: true
        bold: true
    }
    TestCase {
        name: "MediaTitle"
        when: windowShown
        function init() {
            title.width = 220;
            title.title = "Artist - Song";
        }
        function test_shortTrackRemainsCentered() {
            wait(120);
            compare(title.scrollOffset, 0);
            const label = title.children[0].children[0];
            compare(label.horizontalAlignment, Text.AlignHCenter);
            compare(label.width, title.width);
        }
        function test_longTrackScrollsWithoutHoverAndResetsOnChange() {
            title.title = "Artist with a long name - A song title that exceeds the available space";
            tryVerify(() => title.scrollOffset > 0, 2500);
            title.title = "New artist - New song";
            compare(title.scrollOffset, 0);
            wait(120);
            compare(title.scrollOffset, 0);
        }
        function test_slight_overflow_pauses_and_scrolls_back() {
            title.width = title.measuredTextWidth - 6.5;
            compare(title.scrollDistance, 6.5);
            wait(300);
            compare(title.scrollOffset, 0);
            tryCompare(title, "scrollOffset", title.scrollDistance, 2500);
            wait(1100);
            compare(title.scrollOffset, title.scrollDistance);
            tryVerify(() => title.scrollOffset > 0 && title.scrollOffset < title.scrollDistance, 1000);
            tryCompare(title, "scrollOffset", 0, 1000);
            wait(300);
            compare(title.scrollOffset, 0);
        }
    }
}
