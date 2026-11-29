import QtQuick
import QtTest
import "../../configs/spectrum-shell" as Shell

TestCase {
    name: "CachedContentLifetime"
    Component { id: editor; Item { property string draft: "" } }
    Shell.CachedContent { id: cache; sourceComponent: editor; releaseDelay: 20 }
    function init() { cache.requested = false; cache.active = false; cache.retain = true; }
    function test_default_retains_draft() {
        cache.requested = true;
        cache.item.draft = "Work in progress";
        cache.requested = false;
        wait(50);
        verify(cache.active);
        compare(cache.item.draft, "Work in progress");
    }
    function test_opt_in_releases_and_recreates_visuals() {
        cache.retain = false;
        cache.requested = true;
        verify(cache.item !== null);
        cache.requested = false;
        tryCompare(cache, "active", false);
        verify(cache.item === null);
        cache.requested = true;
        verify(cache.item !== null);
    }
    function test_reopen_cancels_pending_release() {
        cache.retain = false;
        cache.requested = true;
        cache.requested = false;
        cache.requested = true;
        wait(50);
        verify(cache.active);
    }
}
