pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import "ShellPalette.js" as ShellPalette

PanelWindow {
    id: widget
    required property var targetScreen
    required property var theme
    readonly property color featureAccent: ShellPalette.accent(widget.theme.colors, widget.page)
    readonly property rect panelGeometry: Qt.rect(card.x, card.y, card.width, card.height)
    component ConnectionMetrics: ColumnLayout {
        id: metrics
        required property var connection
        required property bool showPublicIp
        readonly property var addressCells: [
            qsTranslate("Spectrum", "IPv4  ").trim(), metrics.connection.ipv4,
            qsTranslate("Spectrum", "\nIPv6  ").trim(), metrics.connection.ipv6,
            qsTranslate("Spectrum", "\nGateway  ").trim(), metrics.connection.gateway,
            qsTranslate("Spectrum", "\nPublic IP  ").trim(), widget.theme.network.public_ip
        ]
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: 2

                delegate: Rectangle {
                    id: speed
                    required property int index
                    readonly property bool download: index === 0
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 0
                    implicitHeight: speedText.implicitHeight + 10
                    radius: 8
                    color: widget.theme.colors.surface_alt

                    Text {
                        id: speedText
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: (speed.download ? "↓ " : "↑ ") + ((speed.download ? metrics.connection.download : metrics.connection.upload) || "—")
                        textFormat: Text.PlainText
                        color: speed.download ? widget.featureAccent : (widget.theme.colors.accent_alt || widget.featureAccent)
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 2; bold: true }
                    }
                }
            }
        }

        GridLayout {
            columns: 2
            Layout.fillWidth: true
            columnSpacing: 10
            rowSpacing: 2

            Repeater {
                model: metrics.showPublicIp ? 8 : 6

                delegate: Text {
                    required property int index
                    readonly property bool isLabel: index % 2 === 0
                    Layout.fillWidth: !isLabel
                    Layout.alignment: Qt.AlignTop
                    text: metrics.addressCells[index] || "—"
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    color: isLabel ? widget.theme.colors.muted : widget.featureAccent
                    font {
                        family: widget.theme.fontFamily
                        pixelSize: widget.theme.fontSize + (isLabel ? -2 : 0)
                        weight: isLabel ? Font.Normal : Font.DemiBold
                    }
                }
            }
        }
    }

    property string page: "audio"
    property string barPosition: "top"
    property string barProfile: "standard"
    property int panelLeftInset: theme.panelLeftInset
    property int panelTopInset: theme.panelTopInset
    property bool expanded: false
    readonly property rect pickerAnchor: Qt.rect(card.x, card.y, card.width, card.height)
    property int previewMasterVolume: -1
    readonly property bool draggingVolume: volumeSlider.pressed || deviceDragging(outputDevices) || deviceDragging(inputDevices)
    function deviceDragging(repeater): bool {
        for (let index = 0; index < repeater.count; index++) {
            const item = repeater.itemAt(index);
            if (item && item.dragging) return true;
        }
        return false;
    }
    signal extraRequested(string action)
    property bool showConnectionProfiles: false
    property string pendingSsid: ""
    onExpandedChanged: if (!expanded && page === "audio") theme.dismissMediaChoice()
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery.ready && battery.isLaptopBattery

    function batteryTime(seconds): string {
        const minutes = Math.round(seconds / 60);
        return Math.floor(minutes / 60) + "h " + String(minutes % 60).padStart(2, "0") + "m";
    }

    screen: targetScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "spectrum-widget-barwidget"
    color: "transparent"
    visible: motion.active
    WlrLayershell.keyboardFocus: panelFocus.mode
    ShellFocus { id: panelFocus; window: widget; enabled: expanded && !(page === "time" && timeRegionLoader.item && timeRegionLoader.item.busy) && !(page === "appimages" && appImagesLoader.item && appImagesLoader.item.busy) }

    function open(name): void {
        page = name;
        pendingSsid = "";
        passwordInput.text = "";
        theme.actionError = "";
        expanded = true;
        theme.refreshControls(name);
        if (name === "extras") {
            bodyScroll.contentY = 0;
            extrasContent.ensureLoaded();
            extrasContent.item.activate();
        }
    }

    function highlightMediaChoices(): void {
        Qt.callLater(mediaChoices.revealChoices);
    }

    AppImageManager { id: appImageManager; theme: widget.theme }

    MouseArea { anchors.fill: parent; onClicked: widget.expanded = false }

    DockedSurface {
        fullHeightSide: ["igor", "extras"].includes(widget.page) ? "right" : ""
        dockTheme: widget.theme
        dockMonitor: widget.screen ? widget.screen.name : ""
        id: card
        objectName: "bar-widget-surface"
        transform: ShellMotion {
            id: motion
            surface: card
            animationsEnabled: widget.theme.animationsEnabled !== false
            bounceEnabled: widget.theme.widgetBounceEnabled !== false
            expanded: widget.expanded
            edge: "top"
            viewportWidth: widget.screen.width
            viewportHeight: widget.screen.height
        }
        readonly property int contentHeight: body.implicitHeight + 44
        undockedWidth: widget.page === "igor" ? 640 : ["displays", "appimages"].includes(widget.page) ? 560 : 440
        undockedHeight: ["igor", "extras"].includes(widget.page) ? availableHeight : Math.min(contentHeight, availableHeight)
        radius: 26
        color: widget.theme.colors.surface
        focus: widget.expanded
        Keys.onEscapePressed: widget.expanded = false

        MouseArea { anchors.fill: parent }

        Flickable {
            id: bodyScroll
            objectName: "audio-scroll"
            interactive: !["igor", "extras"].includes(widget.page) && !widget.draggingVolume
            flickableDirection: Flickable.VerticalFlick
            anchors.fill: parent
            anchors.margins: 22
            clip: true
            contentWidth: width
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: body
                width: parent.width
                height: ["igor", "extras"].includes(widget.page) ? bodyScroll.height : implicitHeight
                spacing: 9

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: widget.page === "igor" ? qsTranslate("Spectrum", "IGOR WARDROBE") : widget.page === "appimages" ? qsTranslate("Spectrum", "APPIMAGES") : widget.page === "extras" ? qsTranslate("Spectrum", "MORE") : widget.page === "mouse" ? qsTranslate("Spectrum", "MOUSE") : widget.page === "time" ? qsTranslate("Spectrum", "TIME & REGION") : widget.page === "typography" ? qsTranslate("Spectrum", "TYPOGRAPHY") : widget.page === "wifi" ? qsTranslate("Spectrum", "NETWORK") : widget.page === "bluetooth" ? qsTranslate("Spectrum", "BLUETOOTH") : widget.page === "brightness" ? qsTranslate("Spectrum", "Brightness") : widget.page === "displays" ? qsTranslate("Spectrum", "DISPLAYS") : widget.page === "weather" ? qsTranslate("Spectrum", "WEATHER") : widget.page === "battery" ? (widget.hasBattery ? qsTranslate("Spectrum", "POWER & BATTERY") : qsTranslate("Spectrum", "POWER & SYSTEM")) : qsTranslate("Spectrum", "AUDIO")
                        color: widget.featureAccent
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 4; bold: true }
                    }
                    Item { Layout.fillWidth: true }
                    ShellButton {
                        label: "✕"
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: widget.expanded = false
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: widget.theme.colors.surface_alt }

                CachedContent {
                    id: extrasContent
                    Layout.fillHeight: widget.page === "extras"
                    requested: widget.expanded && widget.page === "extras"
                    visible: widget.page === "extras"
                    Layout.fillWidth: true
                    sourceComponent: BarExtras {
                        detailed: widget.barProfile === "detailed"
                        multimedia: widget.barProfile === "multimedia"
                        theme: widget.theme
                        window: widget
                        onChosen: action => { widget.expanded = false; widget.extraRequested(action); }
                        onCloseRequested: widget.expanded = false
                    }
                }
                CachedContent {
                    id: appImagesLoader
                    requested: widget.expanded && widget.page === "appimages"
                    visible: widget.page === "appimages"
                    Layout.fillWidth: true
                    sourceComponent: AppImageWidgetContent {
                        id: appImageContent
                        manager: appImageManager
                        active: widget.expanded && visible
                        theme: widget.theme
                    }
                }
                CachedContent {
                    id: mouseContent
                    requested: widget.expanded && widget.page === "mouse"
                    visible: widget.page === "mouse"
                    Layout.fillWidth: true
                    sourceComponent: MouseWidgetContent {
                        active: widget.expanded && visible
                        theme: widget.theme
                    }
                }

                CachedContent {
                    id: timeRegionLoader
                    requested: widget.expanded && widget.page === "time"
                    visible: widget.page === "time"
                    Layout.fillWidth: true
                    sourceComponent: TimeRegionWidgetContent {
                        id: timeRegionContent
                        active: widget.expanded && visible
                        theme: widget.theme
                        onPickerOpened: selector => {
                            const top = selector.mapToItem(body, 0, 0).y;
                            const bottom = top + selector.height;
                            const target = bottom > bodyScroll.contentY + bodyScroll.height
                                ? bottom - bodyScroll.height : Math.min(bodyScroll.contentY, top);
                            bodyScroll.contentY = Math.max(0, Math.min(target, bodyScroll.contentHeight - bodyScroll.height));
                        }
                    }
                }

                Text {
                    visible: widget.page === "typography"
                    text: widget.theme.fontSize + " px"
                    Accessible.name: qsTranslate("Spectrum", "GLOBAL FONT SIZE  ·  ") + widget.theme.fontSize
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 20; bold: true }
                }
                Flow {
                    visible: widget.page === "typography"
                    Layout.fillWidth: true
                    Layout.maximumWidth: body.width
                    spacing: 5
                    Repeater {
                        model: [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24]
                        ShellButton {
                            required property int modelData
                            label: String(modelData)
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize - 1
                            backgroundColor: widget.theme.fontSize === modelData ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: widget.theme.fontSize === modelData ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: widget.theme.runAction([widget.theme.backend("font-size-menu"), "--set", String(modelData)])
                        }
                    }
                }
                Text {
                    visible: widget.page === "typography"
                    text: qsTranslate("Spectrum", "SYSTEM FONT FAMILY")
                    color: widget.theme.colors.foreground
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
                }
                Flow {
                    visible: widget.page === "typography"
                    Layout.fillWidth: true
                    Layout.maximumWidth: body.width
                    spacing: 5
                    Repeater {
                        model: widget.theme.overview.font_families || []
                        ShellButton {
                            required property var modelData
                            label: modelData.label
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize - 1
                            backgroundColor: widget.theme.overview.font_family === modelData.key ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: widget.theme.overview.font_family === modelData.key ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: widget.theme.runAction([widget.theme.backend("font-family-menu"), "--set", modelData.key])
                        }
                    }
                }

                Rectangle {
                    visible: widget.page === "typography"
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: widget.theme.colors.surface_alt
                }
                Text {
                    visible: widget.page === "typography"
                    text: qsTranslate("Spectrum", "KEYBOARD LAYOUT")
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
                }
                Text {
                    visible: widget.page === "typography"
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", "Current: ") + widget.theme.keyboardLayout.label
                    wrapMode: Text.Wrap
                    color: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                }
                Flow {
                    visible: widget.page === "typography"
                    Layout.fillWidth: true
                    Layout.maximumWidth: body.width
                    spacing: 6
                    Repeater {
                        model: [
                            { id: "us", label: qsTranslate("Spectrum", "English (US)") },
                            { id: "us-intl", label: qsTranslate("Spectrum", "US International") },
                            { id: "latam", label: qsTranslate("Spectrum", "Spanish (Latin America)") },
                            { id: "es", label: qsTranslate("Spectrum", "Spanish (Spain)") },
                            { id: "us,latam", label: qsTranslate("Spectrum", "US + Latin America") },
                            { id: "us-intl,latam", label: qsTranslate("Spectrum", "US International + Latin America") },
                            { id: "us-intl,es", label: qsTranslate("Spectrum", "US International + Spain") }
                        ]
                        ShellButton {
                            required property var modelData
                            label: modelData.label
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize - 1
                            backgroundColor: widget.theme.keyboardLayout.id === modelData.id ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: widget.theme.keyboardLayout.id === modelData.id ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: widget.theme.runAction([widget.theme.backend("keyboard-layout"), "--set", modelData.id])
                        }
                    }
                }

                ColumnLayout {
                    id: mediaChoices
                    visible: widget.page === "audio" && widget.theme.mediaPlayers.length > 0
                    Layout.fillWidth: true
                    spacing: 7
                    readonly property bool awaitingSelection: visible && widget.expanded && !!widget.theme.mediaPendingAction
                    readonly property bool cueEnabled: awaitingSelection && widget.theme.animationsEnabled !== false
                    property real pulse: 0
                    onCueEnabledChanged: {
                        if (!cueEnabled) {
                            playerCue.stop();
                            pulse = 0;
                        }
                    }

                    function revealChoices(): void {
                        if (!awaitingSelection)
                            return;
                        bodyScroll.cancelFlick();
                        const top = Math.min(y, bodyScroll.contentY);
                        const target = Math.min(y, Math.max(top, y + height - bodyScroll.height));
                        bodyScroll.contentY = Math.max(0, Math.min(target, bodyScroll.contentHeight - bodyScroll.height));
                        if (cueEnabled) {
                            pulse = 0;
                            playerCue.restart();
                        }
                    }

                    SequentialAnimation {
                        id: playerCue
                        PauseAnimation { duration: 180 }
                        SequentialAnimation {
                            loops: 2
                            NumberAnimation { target: mediaChoices; property: "pulse"; from: 0; to: 1; duration: 180; easing.type: Easing.InOutSine }
                            NumberAnimation { target: mediaChoices; property: "pulse"; to: 0; duration: 300; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: widget.theme.mediaChoiceRequired ? qsTranslate("Spectrum", "Choose which app media keys control") : qsTranslate("Spectrum", "Media keys control")
                        wrapMode: Text.Wrap
                        color: widget.featureAccent
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: !!widget.theme.mediaPendingAction
                        text: qsTranslate("Spectrum", "Select an app to ") + ({toggle: qsTranslate("Spectrum", "play / pause"), next: qsTranslate("Spectrum", "skip to the next track"), previous: qsTranslate("Spectrum", "go to the previous track"), stop: qsTranslate("Spectrum", "stop playback")}[widget.theme.mediaPendingAction] || qsTranslate("Spectrum", "control playback")) + "."
                        wrapMode: Text.Wrap
                        color: widget.theme.colors.muted
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                    }
                    Repeater {
                        objectName: "media-player-choices"
                        model: widget.theme.mediaPlayers
                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: mediaPlayerContent.implicitHeight + 20
                            radius: 10
                            color: modelData.selected ? Qt.tint(widget.theme.colors.surface_alt, Qt.rgba(widget.featureAccent.r, widget.featureAccent.g, widget.featureAccent.b, 0.35)) : widget.theme.colors.surface_alt
                            border.width: mediaChoices.awaitingSelection ? 1 : 0
                            border.color: widget.featureAccent
                            Rectangle {
                                objectName: "media-player-cue"
                                anchors.fill: parent
                                radius: parent.radius
                                color: widget.featureAccent
                                opacity: mediaChoices.awaitingSelection ? 0.1 + mediaChoices.pulse * 0.24 : 0
                            }
                            ColumnLayout {
                                id: mediaPlayerContent
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                                spacing: 4
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name + (modelData.selected ? qsTranslate("Spectrum", " · Selected") : "")
                                    elide: Text.ElideRight
                                    color: widget.theme.colors.foreground
                                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.status + " · " + modelData.title
                                    elide: Text.ElideRight
                                    color: widget.theme.colors.muted
                                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                                }
                            }
                            KeyboardAction {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onActivated: widget.theme.selectMediaPlayer(parent.modelData.id)
                            }
                        }
                    }
                }

                RowLayout {
                    visible: widget.page === "audio"
                    Layout.fillWidth: true
                    spacing: 12
                    MediaArtwork {
                        readonly property var player: widget.theme.mediaPlayer || null
                        artUrl: widget.page === "audio" && motion.active ? widget.theme.media.artUrl || "" : ""
                        vinyl: !!player && /(^|[. _-])stash($|[. _-])/i.test([player.identity, player.desktopEntry, player.dbusName].join(" "))
                        spinning: !!widget.theme.media.playing
                        animationActive: widget.page === "audio" && motion.active && widget.theme.animationsEnabled !== false
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.featureAccent
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: widget.theme.media.title
                            elide: Text.ElideRight
                            color: ShellPalette.accent(widget.theme.colors, "media")
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: widget.theme.media.artist
                            elide: Text.ElideRight
                            color: widget.theme.colors.muted
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                        }
                    }
                }

                Canvas {
                    visible: widget.page === "audio"
                    Layout.fillWidth: true
                    implicitHeight: 28
                    property var values: widget.theme.waveSamples
                    property color first: widget.featureAccent
                    property color second: ShellPalette.accent(widget.theme.colors, "network")
                    property color third: widget.featureAccent
                    onValuesChanged: if (visible) requestPaint()
                    onFirstChanged: requestPaint()
                    onSecondChanged: requestPaint()
                    onThirdChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const painter = getContext("2d");
                        painter.clearRect(0, 0, width, height);
                        if (values.length < 2 || width <= 0) return;
                        const gradient = painter.createLinearGradient(0, 0, width, 0);
                        gradient.addColorStop(0, first);
                        gradient.addColorStop(0.5, second);
                        gradient.addColorStop(1, third);
                        painter.strokeStyle = gradient;
                        painter.lineWidth = 1.6;
                        painter.beginPath();
                        for (let index = 0; index < values.length; index++) {
                            const x = index * width / (values.length - 1);
                            const amplitude = Math.max(0, Math.min(1, values[index] / 100));
                            const y = height / 2 + Math.sin(index * 1.35) * amplitude * height * 0.43;
                            if (index === 0) painter.moveTo(x, y);
                            else painter.lineTo(x, y);
                        }
                        painter.stroke();
                    }
                }
                RowLayout {
                    visible: widget.page === "audio"
                    Layout.fillWidth: true
                    ShellButton {
                        label: widget.theme.volumeMuted ? "󰖁" : "󰕾"
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize + 2
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: widget.theme.runAction([widget.theme.backend("volume"), "mute", "--quiet"])
                    }
                    Controls.Slider {
                        id: volumeSlider
                        objectName: "master-volume"
                        enabled: widget.theme.volumeAvailable || !!widget.theme.audioDevices.available
                        Layout.fillWidth: true
                        implicitHeight: 32
                        from: 0
                        to: 100
                        stepSize: 1
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: widget.featureAccent
                            opacity: 0.2
                            visible: volumeSlider.activeFocus
                        }
                        onMoved: {
                            widget.previewMasterVolume = Math.round(value);
                            widget.theme.setAudioVolume("sink", "@DEFAULT_SINK@", widget.previewMasterVolume);
                        }
                        Binding { target: volumeSlider; property: "value"; value: widget.theme.volumeAvailable ? widget.theme.volumePercent : widget.previewMasterVolume >= 0 ? widget.previewMasterVolume : parseInt(widget.theme.audioDevices.volume) || 0; when: !volumeSlider.pressed && !widget.theme.audioVolumeBusy; restoreMode: Binding.RestoreNone }
                        background: Rectangle {
                            x: volumeSlider.leftPadding
                            y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                            width: volumeSlider.availableWidth
                            height: 5
                            radius: 3
                            color: widget.theme.colors.surface_alt
                            Rectangle {
                                width: parent.width * volumeSlider.visualPosition
                                height: parent.height
                                radius: parent.radius
                                color: widget.featureAccent
                            }
                        }
                        handle: Rectangle {
                            x: volumeSlider.leftPadding + volumeSlider.visualPosition * (volumeSlider.availableWidth - width)
                            y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                            width: 14
                            height: 14
                            radius: 7
                            color: volumeSlider.activeFocus ? widget.theme.colors.foreground : widget.featureAccent
                        }
                    }
                    Text {
                        text: volumeSlider.enabled ? Math.round(volumeSlider.value) + "%" : "—"
                        color: widget.featureAccent
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 8; bold: true }
                    }
                }
                Text {
                    visible: widget.page === "audio"
                    text: qsTranslate("Spectrum", "OUTPUT DEVICE")
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2; bold: true }
                }
                Repeater {
                    id: outputDevices
                    objectName: "audio-output-devices"
                    model: widget.page === "audio" ? widget.theme.audioDevices.sinks || [] : []
                    AudioDeviceControl {
                        required property var modelData
                        Layout.fillWidth: true
                        theme: widget.theme
                        device: modelData
                        output: true
                    }
                }
                Text {
                    visible: widget.page === "audio"
                    text: qsTranslate("Spectrum", "INPUT DEVICE")
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2; bold: true }
                }
                Repeater {
                    id: inputDevices
                    objectName: "audio-input-devices"
                    model: widget.page === "audio" ? widget.theme.audioDevices.sources || [] : []
                    AudioDeviceControl {
                        required property var modelData
                        Layout.fillWidth: true
                        theme: widget.theme
                        device: modelData
                        output: false
                    }
                }

                AudioApplicationControls {
                    visible: widget.page === "audio"
                    Layout.fillWidth: true
                    theme: widget.theme
                }

                RowLayout {
                    visible: widget.page === "wifi"
                    Layout.fillWidth: true
                    ShellButton {
                        label: "Proton VPN"
                        backgroundColor: protonVpn.expanded ? widget.featureAccent : widget.theme.colors.surface_alt
                        foregroundColor: protonVpn.expanded ? widget.theme.colors.background : widget.theme.colors.foreground
                        onClicked: protonVpn.expanded = !protonVpn.expanded
                    }
                    ShellButton {
                        visible: (widget.theme.network.profiles || []).length > 0
                        label: (widget.showConnectionProfiles ? "▾ " : "▸ ") + qsTranslate("Spectrum", "Saved connection settings")
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize - 2
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: widget.showConnectionProfiles = !widget.showConnectionProfiles
                    }
                }
                ProtonVpnControl {
                    id: protonVpn
                    Layout.fillWidth: true
                    visible: widget.page === "wifi" && expanded
                    active: widget.page === "wifi" && widget.visible
                    showToggle: false
                    theme: widget.theme
                }

                Text {
                    visible: widget.page === "wifi" && widget.showConnectionProfiles && (widget.theme.network.profiles || []).length > 0
                    text: qsTranslate("Spectrum", "CONNECTION PROTOCOLS")
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2; bold: true }
                }
                Text {
                    visible: widget.page === "wifi" && widget.showConnectionProfiles && (widget.theme.network.profiles || []).length > 0
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", "Choose IPv4, IPv6 or both. Changes may reconnect that connection.")
                    color: widget.theme.colors.muted
                    wrapMode: Text.WordWrap
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2 }
                }
                Repeater {
                    model: widget.page === "wifi" && widget.showConnectionProfiles ? widget.theme.network.profiles || [] : []
                    ConnectionIpControl {
                        required property var modelData
                        Layout.fillWidth: true
                        theme: widget.theme
                        profile: modelData
                    }
                }
                RowLayout {
                    visible: widget.page === "wifi"
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: qsTranslate("Spectrum", widget.theme.network.status)
                        elide: Text.ElideRight
                        color: widget.theme.colors.foreground
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                    }
                    ShellButton {
                        label: widget.theme.network.wifi_enabled ? qsTranslate("Spectrum", "Wi-Fi on") : qsTranslate("Spectrum", "Wi-Fi off")
                        enabled: widget.theme.network.available
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize - 1
                        backgroundColor: widget.theme.network.wifi_enabled ? widget.featureAccent : widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.network.wifi_enabled ? widget.theme.colors.background : widget.theme.colors.foreground
                        onClicked: widget.theme.runAction([widget.theme.backend("network-adapter"), "toggle"])
                    }
                }
                Text {
                    visible: widget.page === "wifi" && widget.theme.network.ethernet.connected
                    text: qsTranslate("Spectrum", "ETHERNET  ·  ") + widget.theme.network.ethernet.connection
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 2; bold: true }
                }
                Text {
                    visible: widget.page === "wifi" && widget.theme.network.ethernet.connected
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", "Interface  ") + widget.theme.network.ethernet.interface + qsTranslate("Spectrum", "    Link  ") + widget.theme.network.ethernet.speed
                    elide: Text.ElideRight
                    color: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2 }
                }
                ConnectionMetrics {
                    visible: widget.page === "wifi" && !!widget.theme.network.ethernet.connected
                    Layout.fillWidth: true
                    connection: widget.theme.network.ethernet
                    showPublicIp: true
                }
                Text {
                    visible: widget.page === "wifi"
                    text: qsTranslate("Spectrum", "WI-FI") + (widget.theme.network.wifi.connected ? "  ·  " + widget.theme.network.wifi.ssid : "")
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: widget.featureAccent
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 2; bold: true }
                }
                Text {
                    visible: widget.page === "wifi" && widget.theme.network.wifi.connected
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", "Interface  ") + widget.theme.network.wifi.interface + qsTranslate("Spectrum", "    Rate  ") + widget.theme.network.wifi.speed + qsTranslate("Spectrum", "    Signal  ") + widget.theme.network.wifi.signal + "%"
                    elide: Text.ElideRight
                    color: widget.theme.colors.muted
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2 }
                }
                ConnectionMetrics {
                    visible: widget.page === "wifi" && !!widget.theme.network.wifi.connected
                    Layout.fillWidth: true
                    connection: widget.theme.network.wifi
                    showPublicIp: !widget.theme.network.ethernet.connected
                }
                RowLayout {
                    visible: widget.page === "wifi"
                    Layout.fillWidth: true
                    Text {
                        text: qsTranslate("Spectrum", "NEARBY NETWORKS")
                        color: widget.featureAccent
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2; bold: true }
                    }
                    Item { Layout.fillWidth: true }
                    ShellButton {
                        label: qsTranslate("Spectrum", "Rescan")
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize - 1
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: widget.theme.runAction([widget.theme.backend("network-adapter"), "rescan"])
                    }
                }
                Repeater {
                    model: widget.page === "wifi" ? widget.theme.network.networks || [] : []
                    ColumnLayout {
                        id: networkRow
                        required property var modelData
                        Layout.fillWidth: true
                        ShellButton {
                            property var modelData: networkRow.modelData
                            Layout.fillWidth: true
                            label: (modelData.active ? "✓ " : "") + modelData.ssid + "  ·  " + modelData.signal + "%  ·  " + modelData.security
                            enabled: !modelData.active && !widget.theme.actionBusy
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize - 1
                            backgroundColor: modelData.active ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: modelData.active ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: {
                                if (modelData.saved)
                                    widget.theme.runAction([widget.theme.backend("network-adapter"), "connect", modelData.uuid]);
                                else if (modelData.security === "Open" || modelData.security === "--")
                                    widget.theme.runAction([widget.theme.backend("network-adapter"), "connect-open", modelData.ssid]);
                                else {
                                    widget.pendingSsid = modelData.ssid;
                                    passwordInput.forceActiveFocus();
                                }
                            }
                        }
                        RowLayout {
                            visible: networkRow.modelData.saved
                            ShellButton {
                                label: qsTranslate("Spectrum", "Change password")
                                visible: networkRow.modelData.security !== "Open" && networkRow.modelData.security !== "--"
                                enabled: !widget.theme.actionBusy
                                fontFamily: widget.theme.fontFamily
                                fontSize: widget.theme.fontSize - 2
                                backgroundColor: widget.theme.colors.surface_alt
                                foregroundColor: widget.theme.colors.foreground
                                onClicked: {
                                    widget.pendingSsid = networkRow.modelData.ssid;
                                    passwordInput.text = "";
                                    passwordInput.forceActiveFocus();
                                }
                            }
                            ShellButton {
                                label: qsTranslate("Spectrum", "Forget")
                                enabled: !widget.theme.actionBusy
                                fontFamily: widget.theme.fontFamily
                                fontSize: widget.theme.fontSize - 2
                                backgroundColor: widget.theme.colors.surface_alt
                                foregroundColor: widget.theme.colors.foreground
                                onClicked: {
                                    widget.pendingSsid = "";
                                    passwordInput.text = "";
                                    widget.theme.runAction([widget.theme.backend("network-adapter"), "forget", networkRow.modelData.uuid]);
                                }
                            }
                        }
                    }
                }
                Text {
                    visible: widget.page === "wifi" && widget.pendingSsid.length > 0
                    text: qsTranslate("Spectrum", "Password · ") + widget.pendingSsid
                    color: widget.theme.colors.foreground
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                }
                Rectangle {
                    visible: widget.page === "wifi" && widget.pendingSsid.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 8
                    color: widget.theme.colors.background
                    TextInput {
                        activeFocusOnTab: true
                        id: passwordInput
                        anchors.fill: parent
                        anchors.margins: 8
                        echoMode: TextInput.Password
                        color: widget.theme.colors.foreground
                        selectionColor: widget.featureAccent
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                        Keys.onReturnPressed: {
                            if (widget.theme.actionBusy || !text) return;
                            widget.theme.connectSecuredWifi(widget.pendingSsid, text);
                            text = "";
                        }
                    }
                }
                ShellButton {
                    visible: widget.page === "wifi" && widget.pendingSsid.length > 0
                    Layout.fillWidth: true
                    label: qsTranslate("Spectrum", "Connect")
                    enabled: passwordInput.text.length > 0 && !widget.theme.actionBusy
                    fontFamily: widget.theme.fontFamily
                    fontSize: widget.theme.fontSize - 1
                    backgroundColor: widget.featureAccent
                    foregroundColor: widget.theme.colors.background
                    onClicked: {
                        widget.theme.connectSecuredWifi(widget.pendingSsid, passwordInput.text);
                        passwordInput.text = "";
                    }
                }
                RowLayout {
                    visible: widget.page === "wifi"
                    Layout.fillWidth: true
                    ShellButton {
                        Layout.fillWidth: true
                        label: qsTranslate("Spectrum", "Manage networks")
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize - 1
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: Quickshell.execDetached([widget.theme.backend("network-adapter"), "menu"])
                    }
                    ShellButton {
                        Layout.fillWidth: true
                        label: qsTranslate("Spectrum", "Edit connections")
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize - 1
                        backgroundColor: widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.colors.foreground
                        onClicked: ApplicationLaunch.start(["uwsm", "app", "-t", "scope", "--", "nm-connection-editor"])
                    }
                }

                BluetoothWidgetContent {
                    Layout.fillWidth: true
                    visible: widget.page === "bluetooth"
                    active: widget.expanded && visible
                    theme: widget.theme
                    onSettingsRequested: widget.expanded = false
                }

                BrightnessControls {
                    visible: widget.page === "brightness"
                    Layout.fillWidth: true
                    theme: widget.theme
                }
                CachedContent {
                    requested: widget.expanded && widget.page === "igor"
                    visible: widget.page === "igor"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    sourceComponent: IgorWardrobeContent {
                        theme: widget.theme
                        previewActive: widget.expanded && widget.page === "igor"
                    }
                }
                DisplayWidgetContent {
                    visible: widget.page === "displays"
                    Layout.fillWidth: true
                    theme: widget.theme
                }
                WeatherWidgetContent {
                    visible: widget.page === "weather"
                    Layout.fillWidth: true
                    theme: widget.theme
                }

                ColumnLayout {
                    visible: widget.page === "battery"
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        visible: widget.hasBattery
                        Layout.fillWidth: true
                        spacing: 12
                        Text {
                            text: "󰁹  " + Math.round(widget.battery.percentage * 100) + "%"
                            color: widget.featureAccent
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 24; bold: true }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 8
                            radius: 4
                            color: widget.theme.colors.surface_alt
                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(1, widget.battery.percentage))
                                height: parent.height
                                radius: parent.radius
                                color: widget.featureAccent
                            }
                        }
                        Text {
                            text: widget.battery.state === UPowerDeviceState.Charging ? qsTranslate("Spectrum", "Charging") : widget.battery.state === UPowerDeviceState.FullyCharged ? qsTranslate("Spectrum", "Fully charged") : widget.battery.state === UPowerDeviceState.Discharging ? qsTranslate("Spectrum", "On battery") : qsTranslate("Spectrum", "Battery status unavailable")
                            color: widget.theme.colors.foreground
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; bold: true }
                        }
                        Text {
                            visible: (widget.battery.state === UPowerDeviceState.Charging && widget.battery.timeToFull > 0) || (widget.battery.state === UPowerDeviceState.Discharging && widget.battery.timeToEmpty > 0)
                            text: widget.battery.state === UPowerDeviceState.Charging ? widget.batteryTime(widget.battery.timeToFull) + qsTranslate("Spectrum", " until full") : widget.batteryTime(widget.battery.timeToEmpty) + qsTranslate("Spectrum", " remaining")
                            color: widget.theme.colors.muted
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                        }
                        Text {
                            visible: widget.battery.healthSupported
                            text: qsTranslate("Spectrum", "Battery health  ") + Math.round(widget.battery.healthPercentage) + "%"
                            color: widget.theme.colors.accent_alt || widget.featureAccent
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; weight: Font.DemiBold }
                        }
                        Text {
                            visible: widget.battery.changeRate > 0
                            text: qsTranslate("Spectrum", "Power rate  ") + widget.battery.changeRate.toFixed(1) + qsTranslate("Spectrum", " W")
                            color: widget.theme.colors.accent_alt || widget.featureAccent
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize; weight: Font.DemiBold }
                        }
                    }
                    ColumnLayout {
                        visible: !widget.hasBattery
                        Layout.fillWidth: true
                        spacing: 9
                        Text {
                            Layout.fillWidth: true
                            text: widget.theme.overview.hostname || "SpectrumOS"
                            elide: Text.ElideRight
                            color: widget.theme.colors.foreground
                            font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 3; bold: true }
                        }
                        Repeater {
                            model: [
                                { label: qsTranslate("Spectrum", "CPU load"), value: widget.theme.overview.load },
                                { label: qsTranslate("Spectrum", "Memory"), value: widget.theme.overview.memory_detail || widget.theme.overview.memory },
                                { label: qsTranslate("Spectrum", "Temperature"), value: widget.theme.overview.temperature },
                                { label: qsTranslate("Spectrum", "Uptime"), value: widget.theme.overview.uptime_long || widget.theme.overview.uptime }
                            ]
                            RowLayout {
                                required property var modelData
                                visible: !!modelData.value
                                Layout.fillWidth: true
                                Text {
                                    text: modelData.label
                                    color: widget.theme.colors.muted
                                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.value || ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: widget.featureAccent
                                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize + 2; weight: Font.DemiBold }
                                }
                            }
                        }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: widget.theme.colors.surface_alt }
                    Text {
                        text: qsTranslate("Spectrum", "POWER MODE")
                        color: widget.featureAccent
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 2; bold: true }
                    }
                    RowLayout {
                        spacing: 8
                        ShellButton {
                            label: qsTranslate("Spectrum", "Balanced")
                            enabled: widget.theme.performance.available && !widget.theme.performancePending && (widget.theme.performance.modes || []).includes("balanced")
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize
                            backgroundColor: widget.theme.performance.mode === "balanced" ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: widget.theme.performance.mode === "balanced" ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: widget.theme.setPerformanceMode("balanced")
                        }
                        ShellButton {
                            label: qsTranslate("Spectrum", "Performance")
                            enabled: widget.theme.performance.available && !widget.theme.performancePending && (widget.theme.performance.modes || []).includes("performance")
                            fontFamily: widget.theme.fontFamily
                            fontSize: widget.theme.fontSize
                            backgroundColor: widget.theme.performance.mode === "performance" ? widget.featureAccent : widget.theme.colors.surface_alt
                            foregroundColor: widget.theme.performance.mode === "performance" ? widget.theme.colors.background : widget.theme.colors.foreground
                            onClicked: widget.theme.setPerformanceMode("performance")
                        }
                    }
                    ShellButton {
                        Layout.fillWidth: true
                        label: qsTranslate("Spectrum", "Power Saver")
                        enabled: widget.theme.performance.available && !widget.theme.performancePending && (widget.theme.performance.modes || []).includes("power-saver")
                        fontFamily: widget.theme.fontFamily
                        fontSize: widget.theme.fontSize
                        backgroundColor: widget.theme.performance.mode === "power-saver" ? widget.featureAccent : widget.theme.colors.surface_alt
                        foregroundColor: widget.theme.performance.mode === "power-saver" ? widget.theme.colors.background : widget.theme.colors.foreground
                        onClicked: widget.theme.setPerformanceMode("power-saver")
                    }
                    Text {
                        visible: !widget.theme.performance.available
                        text: qsTranslate("Spectrum", "Power mode control is unavailable")
                        color: widget.theme.colors.muted
                        font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                    }
                }

                Text {
                    visible: widget.theme.actionError.length > 0
                    Layout.fillWidth: true
                    text: qsTranslate("Spectrum", widget.theme.actionError)
                    wrapMode: Text.Wrap
                    color: widget.theme.colors.error || "#ff8c9a"
                    font { family: widget.theme.fontFamily; pixelSize: widget.theme.fontSize - 1 }
                }
            }
        }
    }

}
