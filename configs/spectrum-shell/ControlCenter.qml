import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "ShellPalette.js" as ShellPalette

PanelWindow {
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-controlcenter"
    id: center
    required property var theme
    readonly property var sectionAccents: {
        const colors = theme.colors;
        return {
            themeColors: ShellPalette.blendAccents(colors, "displays", "rose"),
            paletteBackend: ShellPalette.accent(colors, "displays"),
            lightAndDark: ShellPalette.accent(colors, "warning"),
            windowLayout: ShellPalette.accent(colors, "success"),
            barPosition: ShellPalette.accent(colors, "accent_alt"),
            barStyle: ShellPalette.accent(colors, "rose"),
            widgetBounce: ShellPalette.blendAccents(colors, "accent_alt", "rose"),
            gameMode: ShellPalette.blendAccents(colors, "warning", "success"),
            barProfile: ShellPalette.blendAccents(colors, "displays", "success"),
            workspaceIcons: ShellPalette.blendAccents(colors, "displays", "accent_alt"),
            desktopLogo: ShellPalette.blendAccents(colors, "rose", "warning"),
            windowStyle: ShellPalette.blendAccents(colors, "accent_alt", "warning"),
            wallpaperFilters: ShellPalette.blendAccents(colors, "rose", "success")
        };
    }
    readonly property string motionEdge: motion.effectiveEdge
    readonly property rect panelGeometry: Qt.rect(frame.x, frame.y, frame.width, frame.height)
    property var themeState: ({ palette: {}, gowall: {} })
    readonly property string themeVariant: theme.themeVariant || themeState.palette.variant || "dark"
    property string barPosition: "top"
    property string barProfile: theme.barProfile
    property int topInset: theme.panelTopInset
    property int sideInset: theme.panelLeftInset
    property bool expanded: false
    property bool igorAvailable: false
    signal closeRequested()
    signal actionRequested(var command)
    signal widgetBounceSelected(bool enabled)
    signal gamingOptionSelected(string key, bool enabled)
    readonly property var gamingChoices: [
        {key:"power", label:qsTranslate("Spectrum", "Use Performance power profile")},
        {key:"animations", label:qsTranslate("Spectrum", "Pause desktop animations")},
        {key:"blur", label:qsTranslate("Spectrum", "Turn off window blur")},
        {key:"transparency", label:qsTranslate("Spectrum", "Make windows opaque")},
        {key:"desktop", label:qsTranslate("Spectrum", "Hide bars, frame and desktop logo")},
        {key:"sounds", label:qsTranslate("Spectrum", "Mute shell notification sounds")},
        {key:"hydration", label:qsTranslate("Spectrum", "Shrink hydration reminders to an icon")},
        {key:"igor", label:qsTranslate("Spectrum", "Show Gaming Igor")},
    ]
    function gamingOption(key): bool { return theme.gamingOptions?.[key] !== false; }
    function windowOverride(key): bool {
        return theme.gamingActive && ["blur", "transparency"].includes(key) && gamingOption(key);
    }
    readonly property var activeGamingLabels: gamingChoices.filter(choice => {
        if (choice.key === "power")
            return theme.gamingStatus.powerApplied === true;
        if (["animations", "blur", "transparency"].includes(choice.key))
            return theme.gamingStatus.desktopOverrides?.[choice.key] === true;
        return gamingOption(choice.key) && (choice.key !== "igor" || igorAvailable && theme.igorEnabled);
    }).map(choice => choice.label)
    signal barPositionSelected(string position)
    signal barProfileSelected(string profile)
    signal profilePictureRequested()
    signal wallpapersRequested()
    signal igorVisitsToggleRequested()
    signal igorWardrobeRequested()

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: center; enabled: expanded }
    EscapeDismissal { active: center.expanded; onDismissed: center.closeRequested() }
    onExpandedChanged: {
        if (expanded) {
            settingsContent.ensureLoaded();
            settingsContent.item.scroll.contentY = 0;
            Qt.callLater(() => {
                if (center.expanded) {
                    frame.forceActiveFocus();
                    frame.keyboardController.move(true);
                }
            });
        }
    }

    MouseArea {
        anchors.fill: parent
        visible: center.expanded
        onClicked: center.closeRequested()
    }

    DockedSurface {
        fullHeightSide: "left"
        dockTheme: center.theme
        dockMonitor: center.screen ? center.screen.name : ""
        id: frame
        transform: ShellMotion {
            id: motion
            surface: frame
            animationsEnabled: center.theme.animationsEnabled !== false
            bounceEnabled: center.theme.widgetBounceEnabled !== false
            expanded: center.expanded
            edge: "top"
            viewportWidth: center.screen.width
            viewportHeight: center.screen.height
        }
        undockedWidth: 660
        undockedHeight: availableHeight
        focus: center.expanded
        color: center.theme.colors.surface
        radius: 32

        MouseArea { anchors.fill: parent; onClicked: {} }

        CachedContent {
            id: settingsContent
            retain: false
            anchors.fill: parent
            anchors.margins: 22
            requested: center.expanded
            sourceComponent:
            ColumnLayout {
                property alias scroll: settingsScroll
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: qsTranslate("Spectrum", "CONTROL CENTER")
                        color: center.theme.colors.foreground
                        font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize + 8; bold: true }
                    }
                    Item { Layout.fillWidth: true }
                    ShellButton {
                        label: qsTranslate("Spectrum", "Set profile picture")
                        fontFamily: center.theme.fontFamily
                        fontSize: center.theme.fontSize
                        backgroundColor: center.theme.colors.surface_alt
                        foregroundColor: center.theme.colors.foreground
                        onClicked: center.profilePictureRequested()
                    }
                    ShellButton {
                        label: "✕"
                        fontFamily: center.theme.fontFamily
                        fontSize: center.theme.fontSize
                        backgroundColor: center.theme.colors.surface_alt
                        foregroundColor: center.theme.colors.foreground
                        onClicked: center.closeRequested()
                    }
                }
                Text {
                    visible: center.theme.actionError.length > 0
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", center.theme.actionError)
                    color: center.theme.colors.error || center.sectionAccents.paletteBackend
                    wrapMode: Text.WordWrap
                    font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize - 1 }
                }
                Text {
                    visible: center.theme.actionBusy
                    text: qsTranslate("Spectrum", "Applying change…")
                    color: center.theme.colors.muted
                    font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize - 1 }
                }
                Flickable {
                    id: settingsScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: content.implicitHeight + 20
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: content
                        width: parent.width
                        enabled: !center.theme.actionBusy
                        spacing: 13

                        Text {
                            text: qsTranslate("Spectrum", "WORKSPACE ICONS")
                            color: center.sectionAccents.workspaceIcons
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: content.width
                            spacing: 7
                            Repeater {
                                model: center.theme.workspaceIcons.sets || []
                                ShellButton {
                                    required property var modelData
                                    label: qsTranslate("Spectrum", modelData.label) + "  ·  " + modelData.preview.join(" ")
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize - 1
                                    backgroundColor: modelData.current ? center.sectionAccents.workspaceIcons : center.theme.colors.surface_alt
                                    foregroundColor: modelData.current ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.actionRequested([center.theme.backend("waybar-workspace-icons"), "set", modelData.key])
                                }
                            }
                        }

                        Text {
                            text: qsTranslate("Spectrum", "THEME COLORS")
                            color: center.sectionAccents.themeColors
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        ShellButton {
                            objectName: "control-choose-wallpaper"
                            Layout.fillWidth: true
                            label: qsTranslate("Spectrum", "Choose Wallpaper")
                            fontFamily: center.theme.fontFamily
                            fontSize: center.theme.fontSize
                            backgroundColor: center.theme.colors.surface_alt
                            foregroundColor: center.sectionAccents.wallpaperFilters
                            onClicked: center.wallpapersRequested()
                        }
                        Text {
                            text: qsTranslate("Spectrum", "PALETTE BACKEND")
                            color: center.sectionAccents.paletteBackend
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: content.width
                            spacing: 7
                            Repeater {
                                model: [
                                    {key: "spectrum", label: "Spectrum"},
                                    {key: "clustered", label: qsTranslate("Spectrum", "Clustered")},
                                    {key: "median-cut", label: qsTranslate("Spectrum", "Median cut")},
                                    {key: "weighted-regions", label: qsTranslate("Spectrum", "Weighted regions")}
                                ]
                                ShellButton {
                                    required property var modelData
                                    label: qsTranslate("Spectrum", modelData.label)
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize
                                    backgroundColor: center.themeState.palette.mode === modelData.key ? center.sectionAccents.paletteBackend : center.theme.colors.surface_alt
                                    foregroundColor: center.themeState.palette.mode === modelData.key ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.actionRequested([center.theme.backend("theme-adapter"), "mode", modelData.key])
                                }
                            }
                        }
                        Text {
                            text: qsTranslate("Spectrum", "LIGHT AND DARK")
                            color: center.sectionAccents.lightAndDark
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: content.width
                            spacing: 7
                            Repeater {
                                model: ["auto", "dark", "light"]
                                ShellButton {
                                    required property string modelData
                                    label: qsTranslate("Spectrum", modelData.charAt(0).toUpperCase() + modelData.slice(1))
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize
                                    backgroundColor: center.themeVariant === modelData ? center.sectionAccents.lightAndDark : center.theme.colors.surface_alt
                                    foregroundColor: center.themeVariant === modelData ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.actionRequested([center.theme.backend("theme-adapter"), "variant", modelData])
                                }
                            }
                        }

                        Text {
                            text: qsTranslate("Spectrum", "BAR PROFILE · ") + (center.screen ? center.screen.name : qsTranslate("Spectrum", "This monitor"))
                            color: center.sectionAccents.barProfile
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [
                                    {value: "top", label: qsTranslate("Spectrum", "Top bar")},
                                    {value: "bottom", label: qsTranslate("Spectrum", "Bottom bar")},
                                    {value: "left", label: qsTranslate("Spectrum", "Left bar")},
                                    {value: "right", label: qsTranslate("Spectrum", "Right bar")}
                                ]
                                ShellButton {
                                    required property var modelData
                                    objectName: "bar-position-" + modelData.value
                                    label: modelData.label
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize
                                    backgroundColor: center.barPosition === modelData.value ? center.sectionAccents.barPosition : center.theme.colors.surface_alt
                                    foregroundColor: center.barPosition === modelData.value ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.barPositionSelected(modelData.value)
                                }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: content.width
                            spacing: 5
                            Repeater {
                                model: ["standard", "minimal", "detailed", "multimedia"]
                                ShellButton {
                                    required property string modelData
                                    enabled: !center.theme.gamingActive
                                    label: qsTranslate("Spectrum", modelData.charAt(0).toUpperCase() + modelData.slice(1))
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize - 1
                                    backgroundColor: center.barProfile === modelData ? center.sectionAccents.barProfile : center.theme.colors.surface_alt
                                    foregroundColor: center.barProfile === modelData ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.barProfileSelected(modelData)
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Repeater {
                                model: [{ key: "full", label: qsTranslate("Spectrum", "Full") }, { key: "islands", label: qsTranslate("Spectrum", "Islands") }]
                                ShellButton {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    label: qsTranslate("Spectrum", modelData.label)
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize
                                    backgroundColor: center.theme.barStyle === modelData.key ? center.sectionAccents.barStyle : center.theme.colors.surface_alt
                                    foregroundColor: center.theme.barStyle === modelData.key ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.theme.setBarStyle(modelData.key)
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: center.theme.colors.surface_alt }

                        Text {
                            text: qsTranslate("Spectrum", "WINDOW STYLE / LAYOUT")
                            color: center.sectionAccents.windowStyle
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.maximumWidth: content.width
                            spacing: 6
                            Repeater {
                                model: ["dwindle", "master", "scrolling", "monocle"]
                                ShellButton {
                                    required property string modelData
                                    label: qsTranslate("Spectrum", modelData.charAt(0).toUpperCase() + modelData.slice(1))
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize
                                    backgroundColor: center.theme.overview.hyprland && center.theme.overview.hyprland.layout === modelData ? center.sectionAccents.windowLayout : center.theme.colors.surface_alt
                                    foregroundColor: center.theme.overview.hyprland && center.theme.overview.hyprland.layout === modelData ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.actionRequested([center.theme.backend("hyprland-menu"), "--set", "layout", modelData])
                                }
                            }
                        }
                        Repeater {
                            model: [
                                { key: "gaps", accent: "windowLayout", label: qsTranslate("Spectrum", "Gaps"), options: ["none", "compact", "balanced", "spacious"] },
                                { key: "border", accent: "paletteBackend", label: qsTranslate("Spectrum", "Border"), options: ["none", "thin", "spectrum", "thick"] },
                                { key: "rounding", accent: "barStyle", label: qsTranslate("Spectrum", "Corners"), options: ["square", "subtle", "spectrum", "soft"] },
                                { key: "blur", accent: "barPosition", label: qsTranslate("Spectrum", "Blur"), options: ["off", "light", "spectrum", "strong"] },
                                { key: "transparency", accent: "barProfile", label: qsTranslate("Spectrum", "Transparency"), options: ["opaque", "subtle", "balanced", "glass"] },
                                { key: "animations", accent: "lightAndDark", label: qsTranslate("Spectrum", "Animations"), options: ["off", "smooth", "balanced", "heavy"] }
                            ]
                            ColumnLayout {
                                id: windowField
                                required property var modelData
                                readonly property color accent: center.sectionAccents[modelData.accent]
                                Layout.fillWidth: true
                                spacing: 5
                                Text {
                                    text: windowField.modelData.label.toUpperCase()
                                    color: windowField.accent
                                    font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize - 1; bold: true }
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    Layout.maximumWidth: content.width
                                    spacing: 5
                                    Repeater {
                                        model: windowField.modelData.options
                                        ShellButton {
                                            required property string modelData
                                            readonly property string selectedValue: center.windowOverride(windowField.modelData.key)
                                                ? windowField.modelData.key === "blur" ? "off" : "opaque"
                                                : (center.theme.overview.hyprland || {})[windowField.modelData.key] || ""
                                            enabled: !center.windowOverride(windowField.modelData.key)
                                            label: qsTranslate("Spectrum", modelData.charAt(0).toUpperCase() + modelData.slice(1))
                                            fontFamily: center.theme.fontFamily
                                            fontSize: center.theme.fontSize - 1
                                            backgroundColor: selectedValue === modelData ? windowField.accent : center.theme.colors.surface_alt
                                            foregroundColor: selectedValue === modelData ? center.theme.colors.background : center.theme.colors.foreground
                                            onClicked: center.actionRequested([center.theme.backend("hyprland-menu"), "--set", windowField.modelData.key, modelData])
                                        }
                                    }
                                }
                            }
                        }
                        ShellButton {
                            objectName: "widgetBounceToggle"
                            Layout.fillWidth: true
                            label: qsTranslate("Spectrum", "Widget bounce: ") + (center.theme.widgetBounceEnabled !== false ? qsTranslate("Spectrum", "On") : qsTranslate("Spectrum", "Off"))
                            fontFamily: center.theme.fontFamily
                            fontSize: center.theme.fontSize
                            backgroundColor: center.theme.widgetBounceEnabled !== false ? center.sectionAccents.widgetBounce : center.theme.colors.surface_alt
                            foregroundColor: center.theme.widgetBounceEnabled !== false ? center.theme.colors.background : center.sectionAccents.widgetBounce
                            onClicked: center.widgetBounceSelected(center.theme.widgetBounceEnabled === false)
                        }

                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: center.theme.colors.surface_alt }

                        Text {
                            text: qsTranslate("Spectrum", "WALLPAPER FILTERS")
                            color: center.sectionAccents.wallpaperFilters
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Flow {
                            visible: Boolean(center.themeState.gowall && center.themeState.gowall.installed)
                            Layout.fillWidth: true
                            Layout.maximumWidth: content.width
                            spacing: 6
                            Repeater {
                                model: center.themeState.gowall ? center.themeState.gowall.schemes || [] : []
                                ShellButton {
                                    required property var modelData
                                    label: qsTranslate("Spectrum", modelData.label)
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize - 1
                                    backgroundColor: modelData.current ? center.sectionAccents.wallpaperFilters : center.theme.colors.surface_alt
                                    foregroundColor: modelData.current ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.actionRequested([center.theme.backend("theme-adapter"), "scheme", modelData.name])
                                }
                            }
                        }
                        Text {
                            visible: !center.themeState.gowall || !center.themeState.gowall.installed
                            text: qsTranslate("Spectrum", "Wallpaper filters unavailable")
                            color: center.theme.colors.muted
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize - 1 }
                        }

                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: center.theme.colors.surface_alt }

                        Text {
                            text: qsTranslate("Spectrum", "DESKTOP LOGO · ALL MONITORS")
                            color: center.sectionAccents.desktopLogo
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        ShellButton {
                            Layout.fillWidth: true
                            label: qsTranslate("Spectrum", "Desktop logo · ") + (center.theme.desktopLogoEnabled ? qsTranslate("Spectrum", "On") : qsTranslate("Spectrum", "Off"))
                            fontFamily: center.theme.fontFamily
                            fontSize: center.theme.fontSize
                            backgroundColor: center.theme.desktopLogoEnabled ? center.sectionAccents.desktopLogo : center.theme.colors.surface_alt
                            foregroundColor: center.theme.desktopLogoEnabled ? center.theme.colors.background : center.theme.colors.foreground
                            onClicked: center.theme.toggleDesktopLogo()
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 5
                            Repeater {
                                model: [
                                    { corner: "top-left", label: qsTranslate("Spectrum", "Top left") },
                                    { corner: "top-right", label: qsTranslate("Spectrum", "Top right") },
                                    { corner: "bottom-left", label: qsTranslate("Spectrum", "Bottom left") },
                                    { corner: "bottom-right", label: qsTranslate("Spectrum", "Bottom right") }
                                ]
                                ShellButton {
                                    required property var modelData
                                    label: qsTranslate("Spectrum", modelData.label)
                                    fontFamily: center.theme.fontFamily
                                    fontSize: center.theme.fontSize
                                    backgroundColor: center.theme.desktopLogoCorner === modelData.corner ? center.sectionAccents.desktopLogo : center.theme.colors.surface_alt
                                    foregroundColor: center.theme.desktopLogoCorner === modelData.corner ? center.theme.colors.background : center.theme.colors.foreground
                                    onClicked: center.theme.setDesktopLogoCorner(modelData.corner)
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            enabled: center.igorAvailable
                            ShellButton {
                                objectName: "control-igor-visits"
                                Layout.fillWidth: true
                                label: qsTranslate("Spectrum", "Igor Visits") + " · "
                                    + (center.theme.igorEnabled ? qsTranslate("Spectrum", "On") : qsTranslate("Spectrum", "Off"))
                                fontFamily: center.theme.fontFamily
                                fontSize: center.theme.fontSize
                                backgroundColor: center.theme.igorEnabled ? center.sectionAccents.paletteBackend : center.theme.colors.surface_alt
                                foregroundColor: center.theme.igorEnabled ? center.theme.colors.background : center.theme.colors.foreground
                                onClicked: center.igorVisitsToggleRequested()
                            }
                            ShellButton {
                                objectName: "control-igor-wardrobe"
                                Layout.fillWidth: true
                                label: qsTranslate("Spectrum", "Open Wardrobe")
                                fontFamily: center.theme.fontFamily
                                fontSize: center.theme.fontSize
                                backgroundColor: center.theme.colors.surface_alt
                                foregroundColor: center.sectionAccents.paletteBackend
                                onClicked: center.igorWardrobeRequested()
                            }
                        }

                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: center.theme.colors.surface_alt }

                        ShellButton {
                            objectName: "gamemodeToggle"
                            Layout.fillWidth: true
                            implicitHeight: 48
                            label: center.theme.gamingActive ? qsTranslate("Spectrum", "Gamemode: on") : qsTranslate("Spectrum", "Gamemode: off")
                            fontFamily: center.theme.fontFamily
                            fontSize: center.theme.fontSize + 2
                            backgroundColor: center.theme.gamingActive ? center.sectionAccents.gameMode : center.theme.colors.surface_alt
                            foregroundColor: center.theme.gamingActive ? center.theme.colors.background : center.sectionAccents.gameMode
                            onClicked: center.theme.toggleGamemode()
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: center.theme.gamingActive === true && (!!center.theme.gamingStatus.error || !center.theme.gamingStatus.active)
                            text: center.theme.gamingStatus.error ? qsTranslate("Spectrum", center.theme.gamingStatus.error) : qsTranslate("Spectrum", "Activating GameMode…")
                            wrapMode: Text.WordWrap
                            color: center.theme.gamingStatus.error ? center.theme.colors.error : center.theme.colors.muted
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize - 1 }
                        }
                        Text {
                            text: qsTranslate("Spectrum", "GAME MODE OPTIONS")
                            color: center.sectionAccents.gameMode
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Repeater {
                            objectName: "gaming-option-list"
                            model: center.gamingChoices
                            ShellButton {
                                required property var modelData
                                readonly property bool optionEnabled: center.gamingOption(modelData.key)
                                objectName: "gaming-option-" + modelData.key
                                Layout.fillWidth: true
                                label: modelData.label
                                fontFamily: center.theme.fontFamily
                                fontSize: center.theme.fontSize - 1
                                wrapLabel: true
                                enabled: center.theme.gamingOptionsBusy !== true
                                backgroundColor: optionEnabled ? center.sectionAccents.gameMode : center.theme.colors.surface_alt
                                foregroundColor: optionEnabled ? center.theme.colors.background : center.theme.colors.muted
                                Accessible.checkable: true
                                Accessible.checked: optionEnabled
                                onClicked: center.gamingOptionSelected(modelData.key, !optionEnabled)
                            }
                        }
                        Text {
                            visible: center.theme.gamingActive && center.theme.gamingStatus.active
                            text: qsTranslate("Spectrum", "Active changes")
                            color: center.sectionAccents.gameMode
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize; bold: true }
                        }
                        Text {
                            objectName: "gaming-active-changes"
                            Layout.fillWidth: true
                            visible: center.theme.gamingActive && center.theme.gamingStatus.active
                            text: center.activeGamingLabels.concat([
                                qsTranslate("Spectrum", "Screensaver and audio visualizer paused"),
                                qsTranslate("Spectrum", "Optional break reminders paused"),
                            ]).join("\n")
                            wrapMode: Text.WordWrap
                            color: center.theme.colors.muted
                            font { family: center.theme.fontFamily; pixelSize: center.theme.fontSize - 1 }
                        }

                    }
                }
            }
        }
    }
}
