import QtQuick
import QtTest
import "../../configs/spectrum-shell/NotificationPlacement.js" as Placement

TestCase {
    name: "NotificationPlacement"
    function place(rects, width = 1920, height = 1080, top = 40, bottom = 8) {
        return Placement.place(width, height, 448, top, bottom, rects, 44, 212);
    }
    function test_clear_corner_and_unrelated_left_widget() {
        compare(place([]).top, 40);
        compare(place([{x: 8, y: 40, width: 440, height: 1000}]).top, 40);
    }
    function test_widget_pushes_existing_notification_below() {
        const audio = {x: 1472, y: 40, width: 440, height: 600};
        const result = place([audio]);
        compare(result.right, 0);
        compare(result.top, 684);
        verify(result.top + result.height <= 1072);
        compare(place([]).top, 40);
    }
    function test_volume_and_widget_both_reserve_space() {
        const result = place([{x: 1472, y: 40, width: 440, height: 150},
                              {x: 1472, y: 200, width: 440, height: 300}]);
        compare(result.top, 544);
    }
    function test_full_height_widget_moves_notifications_beside_it() {
        const rect = {x: 1472, y: 40, width: 440, height: 1032};
        const result = place([rect]);
        verify(result.right > 0);
        verify(1920 - result.right <= rect.x - 44);
        compare(result.top, 40);
    }
    function test_bottom_widget_leaves_notifications_above() {
        const result = place([{x: 1472, y: 600, width: 440, height: 440}], 1920, 1080, 8, 40);
        compare(result.top, 8);
        verify(result.top + result.height <= 556);
    }
    function test_no_space_never_overlaps_full_screen_panel() {
        compare(place([{x: 0, y: 0, width: 1920, height: 1080}]).height, 0);
    }
}
