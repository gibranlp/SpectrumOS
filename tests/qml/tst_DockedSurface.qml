import QtQuick
import QtTest
import "../../configs/spectrum-shell" as Shell

TestCase {
    id: tests
    name: "DockedSurface"
    width: 1000
    height: 700
    visible: true
    when: windowShown
    QtObject {
        id: theme
        property string barPosition: "left"
        property string barStyle: "full"
        property bool barVisible: true
        property bool gamingActive: false
        property var barProfiles: null
        property string barProfile: "standard"
    }
    Shell.DockedSurface {
        id: card
        dockTheme: theme
        undockedX: 52
        undockedY: 8
        undockedWidth: 440
        undockedHeight: 480
        undockedAttachLeft: true
        undockedAttachBottom: true
        radius: 26
        color: "#abcdef"
    }
    Shell.ShellMotion {
        id: motion
        surface: card
        expanded: false
        edge: "left"
        viewportWidth: tests.width
        viewportHeight: tests.height
        animationsEnabled: false
    }
    function init() {
        tests.width = 1000; tests.height = 700;
        card.barHeight = 34;
        card.fullHeightSide = "";
        card.dockEnabled = true;
        card.bottomCentered = false;
        card.bottomFullWidth = false;
        card.rightCentered = false;
        theme.barPosition = "left";
        theme.barProfiles = null;
        card.dockMonitor = "";
        theme.barStyle = "full";
        theme.barVisible = true;
        theme.gamingActive = false;
        card.undockedHeight = 480;
        card.undockedWidth = 440;
    }

    function test_gaming_corners_do_not_reserve_hidden_frame() {
        theme.gamingActive = true;
        compare(card.rightFrameThickness, 0);
        compare(card.leftFrameThickness, 0);
        verify(card.attachLeft && card.attachBottom);
        compare(card.x, 0);
        compare(card.y + card.height, height);
        theme.gamingActive = false;
        compare(card.rightFrameThickness, 8);
        compare(card.leftFrameThickness, 8);
    }

    function test_bottom_center_in_every_bar_position_data() {
        return ["top", "bottom", "left", "right"].map(edge => ({tag:edge, edge:edge}));
    }
    function test_bottom_center_in_every_bar_position(data) {
        theme.barPosition = data.edge;
        card.bottomCentered = true;
        compare(card.x, (width + (data.edge === "left" ? 52 : 0) - (data.edge === "right" ? 52 : 0) - card.width) / 2);
        compare(card.y + card.height, height - (data.edge === "bottom" ? 34 : 8));
        compare(motion.effectiveEdge, "bottom");
        verify(card.attachBottom); verify(!card.attachLeft); verify(!card.attachRight); verify(!card.attachTop);
        theme.barStyle = "islands";
        compare(card.bottomAttachmentHeight, data.edge === "bottom" ? 26 : 0);
    }
    function test_right_center_profiles_and_styles() {
        card.rightCentered = true;
        card.dockMonitor = "DP-1";
        for (const edge of ["top", "bottom", "left", "right"]) {
            theme.barPosition = edge;
            for (const style of ["full", "islands"]) {
                theme.barStyle = style;
                for (const profile of ["standard", "detailed", "multimedia", "minimal", "gaming"]) {
                    theme.barProfiles = {"DP-1":profile};
                    const inset = edge === "right" && !["minimal", "gaming"].includes(profile) ? 52 : 0;
                    compare(card.x + card.width, width - inset);
                    compare(card.y + card.height / 2, height / 2);
                    compare(card.rightAttachmentWidth, style === "islands" && inset > 0 ? inset - 8 : 0);
                    verify(card.attachRight);
                    verify(!card.attachBottom && !card.attachTop && !card.attachLeft);
                    compare(motion.effectiveEdge, "right");
                    verify(card.x + motion.x >= width);
                }
            }
        }
        theme.gamingActive = true;
        compare(card.x + card.width, width);
    }
    function test_paired_panel_keeps_its_explicit_geometry() {
        card.dockEnabled = false;
        card.bottomCentered = false;
        theme.barPosition = "right";
        compare(card.x, card.undockedX); compare(card.y, card.undockedY);
        compare(card.width, card.undockedWidth); compare(card.height, card.undockedHeight);
    }
    function test_top_center_panels_can_keep_their_attachment() {
        card.dockEnabled = false;
        card.undockedAttachTop = true;
        card.undockedAttachLeft = false;
        card.undockedAttachBottom = false;
        card.undockedX = (tests.width - card.width) / 2;
        for (const position of ["top", "bottom", "left", "right"]) {
            theme.barPosition = position;
            compare(card.x, (tests.width - card.width) / 2);
            compare(card.y, 8);
            verify(card.attachTop); verify(!card.attachBottom); verify(!card.attachRight);
            compare(card.motionEdge, "");
        }
        card.undockedX = 52;
        card.undockedAttachTop = false;
        card.undockedAttachLeft = true;
        card.undockedAttachBottom = true;
    }


    function test_full_height_panels_fit_available_space() {
        card.undockedWidth = 2000;
        card.undockedHeight = 2000;
        for (const position of ["bottom", "right"]) {
            theme.barPosition = position;
            verify(card.x >= (position === "right" ? 16 : 0)); verify(card.y >= 8);
            verify(card.x + card.width <= width);
            verify(card.y + card.height <= height);
        }
    }


    function test_per_monitor_profiles_override_global_profile() {
        theme.barPosition = "right";
        theme.barProfiles = {"DP-1":"standard", "HDMI-A-1":"minimal"};
        card.dockMonitor = "HDMI-A-1";
        compare(card.rightInset, 0);
        card.dockMonitor = "DP-1";
        compare(card.rightInset, 52);
        theme.barVisible = false;
        compare(card.rightInset, 52);
    }


    function test_corner_matrix_data() {
        const rows = [];
        for (const edge of ["top", "bottom", "left", "right"])
            for (const style of ["full", "islands"])
                for (const profile of ["standard", "detailed", "multimedia", "minimal", "gaming"])
                    for (const size of [[800, 600], [1920, 1080], [600, 1000], [3840, 2160]])
                        for (const tall of [false, true])
                            rows.push({tag:[edge,style,profile,size.join("x"),tall].join("-"), edge:edge, style:style, profile:profile, size:size, tall:tall});
        return rows;
    }
    function test_corner_matrix(data) {
        tests.width = data.size[0]; tests.height = data.size[1];
        theme.barPosition = data.edge; theme.barStyle = data.style;
        theme.barProfiles = {"DP-1":data.profile,"HDMI-A-1":"minimal"};
        theme.barProfile = "minimal";
        card.dockMonitor = "DP-1";
        card.barHeight = data.profile === "detailed" ? 62 : 34;
        card.undockedWidth = 1040;
        card.undockedHeight = data.tall ? 3000 : 340;
        const shown = !["minimal", "gaming"].includes(data.profile);
        const top = shown && data.edge === "top" ? card.barHeight : 8;
        const bottom = shown && data.edge === "bottom" ? card.barHeight : 8;
        const right = shown && data.edge === "right" ? 52 : 0;
        const left = shown && data.edge === "left" ? 52 : 0;
        const atTop = data.edge === "top";
        const atLeft = data.edge === "left";
        const islands = data.style === "islands";
        if (atLeft)
            compare(card.x, left);
        else
            compare(card.x + card.width, tests.width - right);
        const widthBonus = shown && atTop && islands ? 32 : 0;
        compare(card.width, Math.min(card.undockedWidth + widthBonus, tests.width - left - right - 16));
        compare(card.height, Math.min(data.tall ? 3000 : 340, tests.height - top - bottom));
        compare(card.y, atTop ? top : tests.height - bottom - card.height);
        compare(card.attachTop, atTop || data.tall);
        compare(card.attachBottom, !atTop || data.tall);
        compare(card.attachLeft, atLeft);
        compare(card.attachRight, !atLeft);
        compare(card.topAttachmentHeight, islands ? top - 8 : 0);
        compare(card.bottomAttachmentHeight, islands ? bottom - 8 : 0);
        compare(card.leftAttachmentWidth, islands && left > 0 ? left - 8 : 0);
        compare(card.rightAttachmentWidth, islands && right > 0 ? right - 8 : 0);
        compare(motion.effectiveEdge, data.edge);
        motion.progress = 0;
        switch (data.edge) {
        case "left": verify(card.x + card.width + motion.x <= 0); break;
        case "right": verify(card.x + motion.x >= tests.width); break;
        case "bottom": verify(card.y + motion.y >= tests.height); break;
        case "top": verify(card.y + card.height + motion.y <= 0); break;
        }
        motion.progress = 1 + 5 / motion.travelDistance;
        const inward = atTop ? motion.y : atLeft ? motion.x : data.edge === "right" ? -motion.x : -motion.y;
        verify(inward > 0 && inward <= 5.001);
        motion.progress = 0;
    }

    function test_hidden_bars_release_corner_space() {
        theme.barVisible = false;
        for (const edge of ["top", "bottom", "left", "right"]) {
            theme.barPosition = edge;
            compare(card.x, edge === "left" ? 0 : width - card.width);
            compare(card.y, edge === "top" ? 8 : height - card.height - 8);
        }
        theme.gamingActive = true;
        compare(card.y + card.height, height);
        compare(card.rightInset, 0);
    }

    function test_full_height_side_matrix_data() {
        const rows = [];
        for (const side of ["left", "right"])
            for (const edge of ["top", "bottom", "left", "right"])
                for (const style of ["full", "islands"])
                    for (const profile of ["standard", "detailed", "multimedia", "minimal", "gaming"])
                        for (const size of [[800, 600], [3840, 2160]])
                            rows.push({tag:[side,edge,style,profile,size.join("x")].join("-"),side:side,edge:edge,style:style,profile:profile,size:size});
        return rows;
    }
    function test_full_height_side_matrix(data) {
        tests.width = data.size[0]; tests.height = data.size[1];
        theme.barPosition = data.edge; theme.barStyle = data.style;
        theme.barProfiles = {"DP-1":data.profile}; card.dockMonitor = "DP-1";
        card.barHeight = data.profile === "detailed" ? 60 : 34;
        card.fullHeightSide = data.side; card.undockedHeight = 100;
        const shown = !["minimal", "gaming"].includes(data.profile);
        const top = shown && data.edge === "top" ? card.barHeight : 8;
        const bottom = shown && data.edge === "bottom" ? card.barHeight : 8;
        const left = shown && data.edge === "left" ? 52 : 0;
        const right = shown && data.edge === "right" ? 52 : 0;
        compare(card.y, top); compare(card.y + card.height, tests.height - bottom);
        compare(card.x, data.side === "left" ? left : tests.width - right - card.width);
        verify(card.attachTop && card.attachBottom);
        compare(card.attachLeft, data.side === "left"); compare(card.attachRight, data.side === "right");
        compare(card.topAttachmentHeight, data.style === "islands" && top > 8 ? top - 8 : 0);
        compare(card.bottomAttachmentHeight, data.style === "islands" && bottom > 8 ? bottom - 8 : 0);
        compare(card.leftAttachmentWidth, data.side === "left" && data.style === "islands" && left > 0 ? left - 8 : 0);
        compare(card.rightAttachmentWidth, data.side === "right" && data.style === "islands" && right > 0 ? right - 8 : 0);
        compare(motion.effectiveEdge, data.side);
        motion.progress = 0;
        verify(data.side === "left" ? card.x + card.width + motion.x <= 0 : card.x + motion.x >= tests.width);
        motion.progress = 1;
        compare(motion.x, 0); compare(motion.y, 0);
        motion.progress = 0;
    }

    function test_leaving_full_height_restores_compact_corner() {
        card.undockedHeight = 180;
        card.fullHeightSide = "right";
        compare(card.height, card.availableHeight);
        compare(motion.effectiveEdge, "right");
        card.fullHeightSide = "";
        compare(card.height, 180);
        compare(card.x, card.leftInset);
        compare(card.y + card.height, tests.height - card.bottomInset);
        compare(motion.effectiveEdge, "left");
    }

}
