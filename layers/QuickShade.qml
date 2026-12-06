import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Templates as T
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Wayland
import Quickshell.Widgets
import "../components"
import "../singletons"

Layer {
    id: shade

    required property var notifications
    readonly property var notificationModel: notifications ? notifications.trackedNotifications : null
    readonly property real progress: ShellState.clamp(ShellState.shadeProgress)
    readonly property real spatialProgress: ShellState.shadeProgress
    readonly property bool localDragInFlight: scrimDrag.inFlight || toolbarDrag.inFlight
        || quickControlsDrag.inFlight || notificationsDrag.inFlight || handleDrag.inFlight
    readonly property bool interactive: visible && progress > 0.80 && !ShellState.shadeDragging
    // Surface is on WlrLayer.Top, which Hyprland already anchors flush below StatusBar (y=28).
    readonly property real frameTop: 0
    readonly property real navBottom: 20
    readonly property real keyboardInset: ShellState.oskTarget === wifiPassField ? Math.max(0, (ShellState.oskHeight - navBottom) * ShellState.oskProgress) : 0
    readonly property real sheetHeight: Math.max(0, canvas.height - frameTop - navBottom)
    property bool editingTiles: false
    property string detailPanel: "" // "", "wifi", "bluetooth"
    property string wifiAuthSsid: ""
    property string wifiAuthSecurity: ""

    function openWifiPassword(ssid: string, security: string): void {
        wifiAuthSsid = ssid;
        wifiAuthSecurity = security || "";
        wifiPassField.clear();
        wifiPassPopup.showPassword = false;
        wifiPassPopup.open();
        Qt.callLater(() => {
            if (wifiPassPopup.visible) {
                wifiPassField.forceActiveFocus();
                ShellState.openOsk(wifiPassField);
            }
        });
    }

    readonly property var tiles: ({
        wifi: { label: qsTr("Wi-Fi"), icon: "network-wireless", expandable: true },
        bluetooth: { label: qsTr("Bluetooth"), icon: "network-bluetooth", expandable: true },
        rotation: { label: qsTr("Rotation lock"), icon: "object-rotate-right", expandable: false },
        dnd: { label: qsTr("Do Not Disturb"), icon: "notifications-disabled", expandable: false },
        nightlight: { label: qsTr("Night light"), icon: "redshift-status-on", expandable: false },
        autobrightness: { label: qsTr("Adaptive"), icon: "brightness-high-symbolic", expandable: false },
        power: { label: qsTr("Power mode"), icon: "battery-profile-powersave", expandable: false },
        screenshot: { label: qsTr("Screenshot"), icon: "applets-screenshooter", expandable: false }
    })
    readonly property var player: {
        const players = Mpris.players.values;
        let fallback = null;
        for (let i = 0; i < players.length; i++) {
            const entry = players[i];
            if (entry.isPlaying)
                return entry;
            if (!fallback || (!fallback.canControl && entry.canControl))
                fallback = entry;
        }
        return fallback;
    }

    anchors { top: true; right: true; bottom: true; left: true }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "tablet-m3-shade"
    WlrLayershell.keyboardFocus: visible && !ShellState.shadeDragging && ShellState.shadeTarget >= 0.5 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    visible: !ShellState.locked && (progress > 0.002 || ShellState.shadeDragging)
    mask: Region {
        y: shade.frameTop
        width: (ShellState.shadeDragging && !shade.localDragInFlight)
            || (!ShellState.shadeDragging && ShellState.shadeTarget < 0.5) ? 0 : canvas.width
        height: Math.max(0, canvas.height - shade.frameTop - shade.navBottom - shade.keyboardInset)
    }

    function cancelAllDrags(): void {
        scrimDrag.finishDrag(true);
        toolbarDrag.finishDrag(true);
        quickControlsDrag.finishDrag(true);
        notificationsDrag.finishDrag(true);
        handleDrag.finishDrag(true);
    }

    function openDetail(kind: string): void {
        Haptics.uiTick();
        editingTiles = false;
        wifiAuthSsid = "";
        wifiAuthSecurity = "";
        wifiPassPopup.close();
        detailPanel = kind;
        quickControls.contentY = 0;
        if (kind === "wifi") Compositor.refreshWifiList(false);
        else if (kind === "bluetooth") Compositor.refreshBluetoothList();
    }

    function closeDetail(): void {
        if (ShellState.oskTarget === wifiPassField) ShellState.hideOsk();
        wifiPassPopup.close();
        wifiAuthSsid = "";
        wifiAuthSecurity = "";
        detailPanel = "";
        quickControls.contentY = 0;
    }

    onVisibleChanged: {
        if (visible)
            canvas.forceActiveFocus();
        else {
            shade.cancelAllDrags();
            editingTiles = false;
            closeDetail();
            powerMenu.close();
            wifiPassPopup.close();
        }
    }

    function tileActive(tile): bool {
        switch (tile) {
        case "wifi": return Compositor.wifiEnabled;
        case "bluetooth": return Compositor.bluetoothEnabled;
        case "rotation": return ShellState.rotationLocked;
        case "dnd": return ShellState.dnd;
        case "nightlight": return Compositor.nightLightEnabled;
        case "autobrightness": return Compositor.autoBrightnessEnabled;
        case "power": return Compositor.powerProfile === "power-saver" || Compositor.powerProfile === "performance";
        case "screenshot": return false;
        default: return false;
        }
    }

    function status(tile, active): string {
        if (tile === "wifi" && active && Compositor.networkLabel)
            return Compositor.networkLabel;
        if (tile === "rotation")
            return active ? qsTr("Locked") : qsTr("Auto-rotate");
        if (tile === "nightlight")
            return active ? qsTr("Warm tint") : qsTr("Off");
        if (tile === "autobrightness")
            return active ? qsTr("Auto") : qsTr("Manual");
        if (tile === "power") {
            if (Compositor.powerProfile === "power-saver") return qsTr("Power saver");
            if (Compositor.powerProfile === "performance") return qsTr("Performance");
            return qsTr("Balanced");
        }
        if (tile === "screenshot")
            return qsTr("Capture screen");
        return active ? qsTr("On") : qsTr("Off");
    }

    function toggle(tile): void {
        Haptics.uiTick();
        switch (tile) {
        case "wifi": Compositor.toggleWifi(); break;
        case "bluetooth": Compositor.toggleBluetooth(); break;
        case "rotation": Compositor.setRotationLocked(!ShellState.rotationLocked); break;
        case "dnd": ShellState.dnd = !ShellState.dnd; break;
        case "nightlight": Compositor.toggleNightLight(); break;
        case "autobrightness": Compositor.toggleAutoBrightness(); break;
        case "power": Compositor.cyclePowerProfile(); break;
        case "screenshot": Compositor.takeScreenshot(); break;
        }
    }

    function clearNotifications(): void {
        if (!notificationModel)
            return;
        Haptics.heavy();
        const values = notificationModel.values;
        const entries = [];
        for (let i = 0; i < values.length; i++)
            entries.push(values[i]);
        for (const entry of entries)
            entry.dismiss();
    }

    SystemClock { id: clock; enabled: shade.visible; precision: SystemClock.Minutes }

    component SettingTile: T.Button {
        id: tile
        required property string tileId
        readonly property bool selected: shade.editingTiles ? ShellState.toList(ShellState.quickTiles).includes(tileId) : shade.tileActive(tileId)
        readonly property bool expandable: !shade.editingTiles && !!shade.tiles[tileId].expandable
        readonly property string detail: shade.editingTiles
            ? (selected ? qsTr("Pinned") : qsTr("Not pinned")) : shade.status(tileId, selected)
        readonly property color foreground: selected ? Theme.fgPrimaryContainer : Theme.fgSurface
        text: shade.tiles[tileId].label
        leftPadding: 14
        rightPadding: expandable ? 8 : 14
        hoverEnabled: true
        Accessible.checkable: true
        Accessible.checked: selected
        Accessible.description: detail

        scale: tile.down ? 0.96 : 1.0
        Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

        onClicked: {
            if (shade.editingTiles) {
                Haptics.uiTick();
                ShellState.toggleTile(tileId);
            } else {
                shade.toggle(tileId);
            }
        }
        onPressAndHold: {
            if (tile.expandable) shade.openDetail(tileId);
        }

        background: Rectangle {
            radius: tile.selected ? 22 : 32
            color: tile.selected ? (tile.down ? Theme.primary : Theme.primaryContainer)
                : (tile.down || tile.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
            border.color: Theme.primary
            border.width: tile.visualFocus ? 2 : 0
        }

        contentItem: RowLayout {
            spacing: 10

            IconImage {
                implicitSize: 22
                asynchronous: true
                source: Quickshell.iconPath(shade.tiles[tile.tileId].icon, true)
                visible: source.toString().length > 0
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                M3Text {
                    Layout.fillWidth: true
                    text: tile.text
                    color: tile.selected && tile.down ? Theme.fgPrimary : tile.foreground
                    font.pixelSize: Theme.sp(14)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                M3Text {
                    Layout.fillWidth: true
                    text: tile.detail
                    textFormat: Text.PlainText
                    color: tile.selected ? (tile.down ? Theme.fgPrimary : Theme.fgPrimaryContainer) : Theme.fgSurfaceVariant
                    font.pixelSize: Theme.sp(12)
                    elide: Text.ElideRight
                }
            }

            // Inline sub-sheet expand chevron for Wi-Fi / Bluetooth
            T.AbstractButton {
                id: expandBtn
                visible: tile.expandable
                Layout.preferredWidth: 44
                Layout.preferredHeight: 48
                focusPolicy: Qt.TabFocus
                Accessible.name: qsTr("More %1 options").arg(tile.text)
                onClicked: shade.openDetail(tile.tileId)

                background: Rectangle {
                    anchors.centerIn: parent
                    width: 36
                    height: 36
                    radius: 18
                    color: expandBtn.down ? Theme.scrimFor(0.24) : "transparent"
                    border.width: expandBtn.visualFocus ? 2 : 0
                    border.color: Theme.primary
                }
                contentItem: Item {
                    Shape {
                        anchors.centerIn: parent
                        width: 12; height: 12
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: tile.foreground
                            strokeWidth: 1.8
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            PathSvg { path: "M 4 2 L 8.5 6 L 4 10" }
                        }
                    }
                }
            }
        }
    }

    component LevelSlider: T.Slider {
        id: level
        required property real reading
        property int throttleMs: 0
        property real pendingValue: -1
        property double lastEmitMs: 0
        signal adjusted(real newValue)
        implicitHeight: 48
        from: 0
        to: 1
        stepSize: 0.01
        padding: 12
        onMoved: {
            if (throttleMs > 0 && pressed) {
                const now = Date.now();
                pendingValue = value;
                if (now - lastEmitMs >= throttleMs) {
                    lastEmitMs = now;
                    pendingValue = -1;
                    adjusted(value);
                }
            } else {
                adjusted(value);
            }
        }
        onPressedChanged: {
            if (!pressed && pendingValue >= 0) {
                const requested = pendingValue;
                pendingValue = -1;
                lastEmitMs = Date.now();
                adjusted(requested);
            }
        }

        Binding {
            target: level
            property: "value"
            value: Math.max(0, Math.min(1, level.reading))
            when: !level.pressed
            restoreMode: Binding.RestoreNone
        }

        background: Rectangle {
            x: level.leftPadding
            y: (level.height - height) / 2
            width: Math.max(0, level.availableWidth)
            height: 20
            radius: 10
            color: Theme.surfaceContainerHigh
            border.width: level.visualFocus ? 2 : 0
            border.color: Theme.primary

            Rectangle {
                width: Math.max(0, level.visualPosition * parent.width)
                height: parent.height
                radius: parent.radius
                color: Theme.primary
                visible: level.enabled
            }
        }

        handle: Rectangle {
            x: level.leftPadding + level.visualPosition * level.availableWidth - width / 2
            y: (level.height - height) / 2
            width: level.pressed ? 6 : 4
            height: 30
            radius: 2
            color: Theme.primary
            visible: level.enabled
        }
    }

    component ShadeCloseDrag: DragHandler {
        id: drag
        target: null
        xAxis.enabled: false
        dragThreshold: 10
        grabPermissions: PointerHandler.CanTakeOverFromItems
            | PointerHandler.CanTakeOverFromHandlersOfDifferentType
            | PointerHandler.ApprovesCancellation
        property bool allowStart: true
        enabled: active || inFlight || (allowStart && shade.interactive
            && !powerMenu.visible && !wifiPassPopup.visible && !volumeSlider.pressed && !brightness.pressed)

        property bool inFlight: false
        property real startProgress: 1
        property real startSceneY: 0
        property real prevSceneY: 0
        property double prevSampleMs: 0
        property real lastDistance: 0
        property real velocityY: 0
        property double sampledAt: 0

        function updateFromSceneY(sy: real): void {
            const now = Date.now();
            const dt = now - prevSampleMs;
            if (dt >= 4 && dt <= 120) {
                const instVy = ((sy - prevSceneY) * 1000) / dt;
                velocityY = velocityY === 0 ? instVy : (velocityY * 0.40 + instVy * 0.60);
                sampledAt = now;
            } else if (Math.abs(centroid.velocity.y) > 0.1) {
                velocityY = centroid.velocity.y;
                sampledAt = now;
            }
            prevSceneY = sy;
            prevSampleMs = now;
            lastDistance = sy - startSceneY;
            ShellState.dragShade(startProgress + lastDistance / Math.max(1, sheet.height));
        }

        function finishDrag(cancelled: bool): void {
            if (!inFlight) return;
            inFlight = false;
            if (!ShellState.shadeDragging) return;
            const velocity = Date.now() - sampledAt <= 140 ? velocityY : 0;
            if (cancelled) {
                ShellState.endShade(0, shade.progress > 0.80);
                return;
            }
            // Interactive Android close: flick up (<-320 px/s) or drag up >18% closes;
            // dragging back down rebounds smoothly open.
            const open = Math.abs(velocity) > 320 && Math.abs(lastDistance) >= 12
                ? velocity > 0 : shade.progress > 0.82;
            if (!open) Haptics.uiTick();
            ShellState.endShade(velocity, open);
        }

        onActiveChanged: {
            if (active) {
                startProgress = shade.progress;
                startSceneY = centroid.scenePressPosition.y;
                prevSceneY = centroid.scenePosition.y;
                prevSampleMs = Date.now();
                lastDistance = 0;
                velocityY = 0;
                sampledAt = 0;
                inFlight = true;
                ShellState.beginShade();
                updateFromSceneY(centroid.scenePosition.y);
            } else {
                finishDrag(false);
            }
        }
        onTranslationChanged: {
            if (active && inFlight)
                updateFromSceneY(centroid.scenePosition.y);
        }
        onGrabChanged: (transition, point) => {
            if (!inFlight) return;
            if (transition === PointerDevice.UngrabExclusive) {
                if (point.state === EventPoint.Released) {
                    updateFromSceneY(point.scenePosition.y);
                    finishDrag(false);
                } else {
                    finishDrag(true);
                }
            } else if (transition === PointerDevice.CancelGrabExclusive) {
                finishDrag(true);
            }
        }
    }

    FocusScope {
        id: canvas
        anchors.fill: parent

        Shortcut {
            enabled: shade.visible
            sequence: "Escape"
            onActivated: {
                if (wifiPassPopup.visible)
                    wifiPassPopup.close();
                else if (powerMenu.visible)
                    powerMenu.close();
                else if (shade.detailPanel.length)
                    shade.closeDetail();
                else if (shade.editingTiles)
                    shade.editingTiles = false;
                else
                    ShellState.closePanels();
            }
        }

        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: shade.frameTop }
            color: Theme.scrimFor(0.56 * shade.progress)
            TapHandler {
                enabled: !shade.localDragInFlight
                onTapped: {
                    Haptics.uiTick();
                    ShellState.closePanels();
                }
            }
            ShadeCloseDrag {
                id: scrimDrag
            }
        }

        Item {
            id: viewport
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: shade.frameTop }
            height: shade.sheetHeight
            clip: true

            Rectangle {
                id: sheet
                width: Math.min(parent.width, 960 + 64 * shade.progress)
                height: viewport.height
                x: (parent.width - width) / 2
                y: (shade.spatialProgress - 1) * height + ShellState.shadeOvershoot
                bottomLeftRadius: 42 - 14 * shade.progress
                bottomRightRadius: bottomLeftRadius
                color: Theme.surface

                // Block tap-through to scrim without stealing vertical drags
                TapHandler {}

                RowLayout {
                    id: toolbar
                    anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 12; leftMargin: 24; rightMargin: 24 }
                    height: 56
                    spacing: 8
                    enabled: shade.interactive

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        M3Text {
                            Layout.fillWidth: true
                            text: Qt.formatTime(clock.date, "H:mm")
                            font.pixelSize: 28
                            elide: Text.ElideRight
                        }

                        M3Text {
                            Layout.fillWidth: true
                            text: Qt.formatDate(clock.date, "ddd, MMM d")
                            color: Theme.fgSurfaceVariant
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }
                    }

                    component ToolbarIconBtn: T.AbstractButton {
                        id: tbtn
                        property string svgPath: ""
                        property bool selected: false
                        implicitWidth: 48
                        implicitHeight: 48
                        focusPolicy: Qt.TabFocus
                        hoverEnabled: true
                        scale: down ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

                        background: Rectangle {
                            radius: 24
                            color: tbtn.selected ? Theme.primaryContainer : Theme.surfaceContainerHigh
                            border.width: tbtn.visualFocus ? 2 : 0
                            border.color: tbtn.selected ? Theme.fgPrimaryContainer : Theme.primary
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: tbtn.selected ? Theme.fgPrimaryContainer : Theme.fgSurface
                                opacity: tbtn.down ? 0.14 : tbtn.hovered ? 0.08 : 0
                            }
                        }
                        contentItem: Item {
                            Shape {
                                anchors.centerIn: parent
                                width: 20; height: 20
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: tbtn.selected ? Theme.fgPrimaryContainer : Theme.fgSurface
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: tbtn.svgPath }
                                }
                            }
                        }
                    }

                    ToolbarIconBtn {
                        selected: shade.editingTiles
                        Accessible.name: shade.editingTiles ? qsTr("Done editing quick tiles") : qsTr("Edit quick tiles")
                        svgPath: shade.editingTiles
                            ? "M 4 10.5 L 8.2 14.5 L 16 5.5"
                            : "M 13.5 3.5 L 16.5 6.5 L 6.5 16.5 L 3.5 16.5 L 3.5 13.5 Z M 11.2 5.8 L 14.2 8.8"
                        onClicked: {
                            Haptics.uiTick();
                            shade.closeDetail();
                            shade.editingTiles = !shade.editingTiles;
                            quickControls.contentY = 0;
                        }
                    }
                    ToolbarIconBtn {
                        Accessible.name: qsTr("Tablet settings")
                        svgPath: "M 10 7.4 A 2.6 2.6 0 1 0 10 12.6 A 2.6 2.6 0 1 0 10 7.4 Z M 8.7 2.0 L 11.3 2.0 L 11.8 4.0 L 13.3 4.6 L 15.0 3.5 L 16.5 5.0 L 15.4 6.7 L 16.0 8.2 L 18.0 8.7 L 18.0 11.3 L 16.0 11.8 L 15.4 13.3 L 16.5 15.0 L 15.0 16.5 L 13.3 15.4 L 11.8 16.0 L 11.3 18.0 L 8.7 18.0 L 8.2 16.0 L 6.7 15.4 L 5.0 16.5 L 3.5 15.0 L 4.6 13.3 L 4.0 11.8 L 2.0 11.3 L 2.0 8.7 L 4.0 8.2 L 4.6 6.7 L 3.5 5.0 L 5.0 3.5 L 6.7 4.6 L 8.2 4.0 Z"
                        onClicked: {
                            Haptics.uiTick();
                            ShellState.openSettings(false);
                        }
                    }
                    ToolbarIconBtn {
                        Accessible.name: qsTr("Power options")
                        svgPath: "M 10 2.8 L 10 9.8 M 6.2 5.2 A 6.2 6.2 0 1 0 13.8 5.2"
                        onClicked: {
                            Haptics.uiTick();
                            powerMenu.open();
                        }
                    }
                }

                GridLayout {
                    id: areas
                    readonly property bool sideBySide: width >= 780 && width > height
                    anchors {
                        top: toolbar.bottom
                        bottom: handle.top
                        bottomMargin: shade.keyboardInset
                        left: parent.left
                        right: parent.right
                        topMargin: 16
                        leftMargin: 24
                        rightMargin: 24
                    }
                    columns: sideBySide ? 2 : 1
                    columnSpacing: 28
                    rowSpacing: 16
                    enabled: shade.interactive

                    Flickable {
                        id: quickControls
                        Layout.fillWidth: true
                        Layout.fillHeight: areas.sideBySide
                        Layout.preferredWidth: areas.sideBySide ? (areas.width - areas.columnSpacing) * 0.50 : areas.width
                        Layout.preferredHeight: areas.sideBySide ? areas.height : Math.min(contentHeight, Math.max(0, areas.height * 0.65))
                        Layout.minimumHeight: 0
                        clip: true
                        contentWidth: width
                        contentHeight: settings.implicitHeight + 12
                        interactive: contentHeight > height + 2
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar {}

                        ColumnLayout {
                            id: settings
                            width: quickControls.width
                            spacing: 12

                            // ===== INLINE WI-FI DETAIL SUB-SHEET =====
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: shade.detailPanel === "wifi"
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    M3Button {
                                        text: qsTr("Back")
                                        onClicked: { Haptics.uiTick(); shade.closeDetail(); }
                                    }
                                    M3Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Wi-Fi")
                                        font.pixelSize: 22
                                    }
                                    M3Switch {
                                        text: qsTr("Wi-Fi")
                                        checked: Compositor.wifiEnabled
                                        onClicked: { Haptics.uiTick(); Compositor.toggleWifi(); }
                                    }
                                    M3Button {
                                        text: Compositor.wifiScanning ? qsTr("Scanning…") : qsTr("Scan")
                                        enabled: Compositor.wifiEnabled && !Compositor.wifiScanning
                                        onClicked: { Haptics.uiTick(); Compositor.refreshWifiList(true); }
                                    }
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    visible: Compositor.wifiError.length > 0
                                    text: Compositor.wifiError
                                    color: Theme.error
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                Repeater {
                                    model: Compositor.wifiEnabled ? Compositor.wifiNetworks : []
                                    delegate: Rectangle {
                                        id: wifiRow
                                        required property var modelData
                                        readonly property bool needsPassword: !modelData.connected && !modelData.saved
                                            && !!modelData.security && modelData.security !== "--"
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 60
                                        radius: 18
                                        color: modelData.connected ? Theme.primaryContainer : Theme.surfaceContainer

                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                            spacing: 8

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                M3Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.ssid
                                                    color: modelData.connected ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                    font.pixelSize: Theme.sp(15)
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }
                                                M3Text {
                                                    Layout.fillWidth: true
                                                    text: (modelData.connected ? qsTr("Connected · ") : modelData.saved ? qsTr("Saved · ") : "")
                                                        + modelData.signal + "%"
                                                        + (modelData.security && modelData.security !== "--" ? (" · " + modelData.security) : qsTr(" · Open"))
                                                    color: modelData.connected ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                                                    font.pixelSize: Theme.sp(12)
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            M3Button {
                                                filled: !modelData.connected
                                                text: modelData.connected ? qsTr("Disconnect") : qsTr("Connect")
                                                onClicked: {
                                                    Haptics.uiTick();
                                                    if (modelData.connected) {
                                                        Compositor.disconnectWifi();
                                                    } else if (wifiRow.needsPassword) {
                                                        shade.openWifiPassword(modelData.ssid, modelData.security);
                                                    } else {
                                                        Compositor.connectWifi(modelData.ssid);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    visible: !Compositor.wifiEnabled || Compositor.wifiNetworks.length === 0
                                    text: !Compositor.wifiEnabled ? qsTr("Wi-Fi is turned off.") : qsTr("No networks found. Tap Scan.")
                                    color: Theme.fgSurfaceVariant
                                    font.pixelSize: 14
                                }
                            }

                            // ===== INLINE BLUETOOTH DETAIL SUB-SHEET =====
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: shade.detailPanel === "bluetooth"
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    M3Button {
                                        text: qsTr("Back")
                                        onClicked: { Haptics.uiTick(); shade.closeDetail(); }
                                    }
                                    M3Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Bluetooth")
                                        font.pixelSize: 22
                                    }
                                    M3Switch {
                                        text: qsTr("Bluetooth")
                                        checked: Compositor.bluetoothEnabled
                                        onClicked: { Haptics.uiTick(); Compositor.toggleBluetooth(); }
                                    }
                                    M3Button {
                                        text: Compositor.btScanning ? qsTr("Scanning…") : qsTr("Scan")
                                        enabled: Compositor.bluetoothEnabled && !Compositor.btScanning
                                        onClicked: { Haptics.uiTick(); Compositor.scanBluetooth(); }
                                    }
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    visible: Compositor.btError.length > 0
                                    text: Compositor.btError
                                    color: Theme.error
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                Repeater {
                                    model: Compositor.bluetoothEnabled ? Compositor.bluetoothDevices : []
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 58
                                        radius: 18
                                        color: modelData.connected ? Theme.primaryContainer : Theme.surfaceContainer

                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                            spacing: 8

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                M3Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: modelData.connected ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                    font.pixelSize: 15
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }
                                                M3Text {
                                                    Layout.fillWidth: true
                                                    text: (modelData.connected ? qsTr("Connected · ") : qsTr("Paired · ")) + modelData.mac
                                                    color: modelData.connected ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                                                    font.pixelSize: 12
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            M3Button {
                                                filled: !modelData.connected
                                                text: modelData.connected ? qsTr("Disconnect") : qsTr("Connect")
                                                onClicked: {
                                                    Haptics.uiTick();
                                                    Compositor.toggleBluetoothDevice(modelData.mac, modelData.connected);
                                                }
                                            }
                                        }
                                    }
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    visible: !Compositor.bluetoothEnabled || Compositor.bluetoothDevices.length === 0
                                    text: !Compositor.bluetoothEnabled ? qsTr("Bluetooth is turned off.") : qsTr("No paired devices found. Tap Scan.")
                                    color: Theme.fgSurfaceVariant
                                    font.pixelSize: 14
                                }
                            }

                            // ===== MAIN QUICK SETTINGS GRID + SLIDERS =====
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: shade.detailPanel === ""
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 44
                                    M3Text {
                                        Layout.fillWidth: true
                                        text: shade.editingTiles ? qsTr("Pinned tiles") : qsTr("Quick settings")
                                        font.pixelSize: 22
                                    }
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    text: shade.editingTiles ? qsTr("Choose which controls appear in Quick Settings.")
                                                            : qsTr("No tiles pinned. Use Edit to add controls.")
                                    visible: shade.editingTiles || settingTiles.count === 0
                                    color: Theme.fgSurfaceVariant
                                    font.pixelSize: 14
                                    wrapMode: Text.Wrap
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    Repeater {
                                        id: settingTiles
                                        model: shade.editingTiles ? Object.keys(shade.tiles) : ShellState.quickTiles.filter(tile => shade.tiles[tile])
                                        delegate: SettingTile {
                                            required property string modelData
                                            tileId: modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            Layout.preferredHeight: 66
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    visible: !shade.editingTiles
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        M3Button {
                                            Layout.minimumWidth: 96
                                            text: Compositor.muted ? qsTr("Muted") : qsTr("Sound")
                                            selected: Compositor.muted
                                            onClicked: {
                                                Haptics.uiTick();
                                                Compositor.toggleMute();
                                            }
                                            contentItem: Row {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Shape {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 16; height: 16
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: Compositor.muted ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                        strokeWidth: 1.7
                                                        capStyle: ShapePath.RoundCap
                                                        joinStyle: ShapePath.RoundJoin
                                                        PathSvg {
                                                            path: Compositor.muted
                                                                ? "M 2 6 L 5.5 6 L 9.5 2.5 L 9.5 13.5 L 5.5 10 L 2 10 Z M 12 6 L 15 10 M 15 6 L 12 10"
                                                                : "M 2 6 L 5.5 6 L 9.5 2.5 L 9.5 13.5 L 5.5 10 L 2 10 Z M 12 5.5 Q 14.5 8 12 10.5"
                                                        }
                                                    }
                                                }
                                                M3Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: Compositor.muted ? qsTr("Muted") : qsTr("Sound")
                                                    color: Compositor.muted ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }

                                        LevelSlider {
                                            id: volumeSlider
                                            Layout.fillWidth: true
                                            reading: Compositor.volume
                                            Accessible.name: qsTr("Volume")
                                            onAdjusted: newValue => Compositor.setVolume(newValue)
                                        }

                                        M3Text {
                                            Layout.preferredWidth: 44
                                            text: qsTr("%1%").arg(Math.round(Compositor.volume * 100))
                                            horizontalAlignment: Text.AlignRight
                                            font.pixelSize: 13
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        M3Button {
                                            Layout.minimumWidth: 96
                                            text: Compositor.autoBrightnessEnabled ? qsTr("Auto") : qsTr("Manual")
                                            selected: Compositor.autoBrightnessEnabled
                                            Accessible.name: qsTr("Toggle adaptive brightness")
                                            onClicked: {
                                                Haptics.uiTick();
                                                Compositor.toggleAutoBrightness();
                                            }
                                            contentItem: Row {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Shape {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 16; height: 16
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: Compositor.autoBrightnessEnabled ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                        strokeWidth: 1.6
                                                        capStyle: ShapePath.RoundCap
                                                        PathSvg { path: "M 8 5 A 3 3 0 1 0 8 11 A 3 3 0 1 0 8 5 Z M 8 1.5 L 8 3 M 8 13 L 8 14.5 M 1.5 8 L 3 8 M 13 8 L 14.5 8 M 3.4 3.4 L 4.5 4.5 M 11.5 11.5 L 12.6 12.6 M 12.6 3.4 L 11.5 4.5 M 4.5 11.5 L 3.4 12.6" }
                                                    }
                                                }
                                                M3Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: Compositor.autoBrightnessEnabled ? qsTr("Auto") : qsTr("Manual")
                                                    color: Compositor.autoBrightnessEnabled ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }

                                        LevelSlider {
                                            id: brightness
                                            throttleMs: 60
                                            Layout.fillWidth: true
                                            reading: Compositor.brightness
                                            enabled: reading >= 0
                                            Accessible.name: qsTr("Brightness")
                                            onAdjusted: newValue => Compositor.setBrightness(newValue)
                                        }

                                        M3Text {
                                            Layout.preferredWidth: 44
                                            text: brightness.enabled ? qsTr("%1%").arg(Math.round(brightness.value * 100)) : qsTr("N/A")
                                            horizontalAlignment: Text.AlignRight
                                            font.pixelSize: 13
                                        }
                                    }
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    visible: !!text
                                    text: Compositor.settingsError
                                    textFormat: Text.PlainText
                                    color: Theme.error
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: media.implicitHeight + 24
                                    visible: !shade.editingTiles && !!shade.player
                                    color: Theme.surfaceContainer
                                    radius: 24

                                    ColumnLayout {
                                        id: media
                                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                        spacing: 2

                                        M3Text {
                                            id: mediaTitle
                                            Layout.fillWidth: true
                                            text: shade.player ? (shade.player.trackTitle || shade.player.identity || qsTr("Media player")) : ""
                                            textFormat: Text.PlainText
                                            font.pixelSize: 17
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        M3Text {
                                            Layout.fillWidth: true
                                            text: shade.player ? (shade.player.trackArtist || shade.player.identity) : ""
                                            visible: !!text && text !== mediaTitle.text
                                            textFormat: Text.PlainText
                                            color: Theme.fgSurfaceVariant
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 6
                                            spacing: 8

                                            M3Button {
                                                Layout.fillWidth: true
                                                text: qsTr("Previous")
                                                enabled: !!shade.player && shade.player.canGoPrevious
                                                onClicked: { Haptics.uiTick(); shade.player.previous(); }
                                            }
                                            M3Button {
                                                Layout.fillWidth: true
                                                filled: true
                                                text: shade.player && shade.player.isPlaying ? qsTr("Pause") : qsTr("Play")
                                                enabled: !!shade.player && shade.player.canTogglePlaying
                                                onClicked: { Haptics.uiTick(); shade.player.togglePlaying(); }
                                            }
                                            M3Button {
                                                Layout.fillWidth: true
                                                text: qsTr("Next")
                                                enabled: !!shade.player && shade.player.canGoNext
                                                onClicked: { Haptics.uiTick(); shade.player.next(); }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        id: notificationsCol
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: areas.sideBySide ? (areas.width - areas.columnSpacing) * 0.50 : areas.width
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 44
                            spacing: 8

                            M3Text {
                                Layout.fillWidth: true
                                text: qsTr("Notifications")
                                font.pixelSize: 22
                                elide: Text.ElideRight
                            }

                            M3Button {
                                visible: notificationList.count > 0
                                text: qsTr("Clear all")
                                onClicked: shade.clearNotifications()
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            M3Text {
                                anchors.centerIn: parent
                                visible: notificationList.count === 0
                                text: qsTr("No notifications")
                                color: Theme.fgSurfaceVariant
                                font.pixelSize: 16
                            }

                            ListView {
                                id: notificationList
                                anchors.fill: parent
                                clip: true
                                model: shade.notificationModel
                                spacing: 8
                                interactive: contentHeight > height + 2
                                boundsBehavior: Flickable.StopAtBounds
                                Accessible.name: qsTr("Notifications")
                                ScrollBar.vertical: ScrollBar {}

                                delegate: Item {
                                    id: notifWrapper
                                    required property Notification modelData
                                    width: notificationList.width
                                    height: notificationCard.height

                                    Rectangle {
                                        id: notificationCard
                                        property bool expanded: false
                                        x: notifSpring.value
                                        width: parent.width
                                        height: notificationContents.implicitHeight + 24
                                        opacity: Math.max(0.15, 1 - Math.abs(notifSpring.value) / (width * 0.55))
                                        radius: 24
                                        color: Theme.surfaceContainer

                                        AndroidSpring {
                                            id: notifSpring
                                            stiffness: 520
                                            dampingRatio: 0.78
                                            epsilon: 0.5
                                            velocityEpsilon: 4
                                        }

                                        DragHandler {
                                            id: notifSwipe
                                            target: null
                                            yAxis.enabled: false
                                            dragThreshold: 12
                                            property bool inFlight: false
                                            property real lastVx: 0
                                            property double lastTs: 0

                                            function finishSwipe(cancelled: bool): void {
                                                if (!inFlight) return;
                                                inFlight = false;
                                                const vx = Date.now() - lastTs <= 140 ? lastVx : 0;
                                                const xPos = notifSpring.value;
                                                if (!cancelled && (Math.abs(xPos) > notificationCard.width * 0.32
                                                    || (Math.abs(xPos) > 24 && Math.abs(vx) > 550))) {
                                                    Haptics.uiTick();
                                                    notifWrapper.modelData.dismiss();
                                                } else {
                                                    notifSpring.animateTo(0, vx);
                                                }
                                            }

                                            onActiveChanged: {
                                                if (active) {
                                                    inFlight = true;
                                                    notifSpring.stop();
                                                    lastVx = 0;
                                                    lastTs = 0;
                                                } else {
                                                    finishSwipe(false);
                                                }
                                            }
                                            onTranslationChanged: {
                                                if (active && inFlight) {
                                                    notifSpring.snapTo(activeTranslation.x);
                                                    lastVx = centroid.velocity.x;
                                                    lastTs = Date.now();
                                                }
                                            }
                                            onGrabChanged: (transition, point) => {
                                                if (transition === PointerDevice.CancelGrabExclusive)
                                                    finishSwipe(true);
                                                else if (transition === PointerDevice.UngrabExclusive)
                                                    finishSwipe(point.state !== EventPoint.Released);
                                            }
                                        }

                                        ColumnLayout {
                                            id: notificationContents
                                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                            spacing: 4

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8

                                                M3Text {
                                                    Layout.fillWidth: true
                                                    text: notifWrapper.modelData.appName || qsTr("Notification")
                                                    textFormat: Text.PlainText
                                                    color: Theme.fgSurfaceVariant
                                                    font.pixelSize: 13
                                                    elide: Text.ElideRight
                                                }

                                                M3Button {
                                                    text: qsTr("Dismiss")
                                                    onClicked: {
                                                        Haptics.uiTick();
                                                        notifWrapper.modelData.dismiss();
                                                    }
                                                }
                                            }

                                            M3Text {
                                                Layout.fillWidth: true
                                                visible: !!text
                                                text: notifWrapper.modelData.summary
                                                textFormat: Text.PlainText
                                                font.pixelSize: 17
                                                font.weight: Font.Medium
                                                wrapMode: Text.Wrap
                                            }

                                            M3Text {
                                                id: body
                                                Layout.fillWidth: true
                                                visible: !!text
                                                text: notifWrapper.modelData.body
                                                textFormat: Text.PlainText
                                                color: Theme.fgSurfaceVariant
                                                font.pixelSize: 14
                                                wrapMode: Text.Wrap
                                                maximumLineCount: notificationCard.expanded ? 2147483647 : 6
                                                elide: Text.ElideRight
                                            }

                                            M3Button {
                                                visible: notificationCard.expanded || body.truncated
                                                text: notificationCard.expanded ? qsTr("Show less") : qsTr("Show more")
                                                onClicked: notificationCard.expanded = !notificationCard.expanded
                                            }

                                            Flow {
                                                Layout.fillWidth: true
                                                Layout.topMargin: visible ? 4 : 0
                                                visible: actions.count > 0
                                                spacing: 8

                                                Repeater {
                                                    id: actions
                                                    model: notifWrapper.modelData.actions
                                                    delegate: M3Button {
                                                        required property NotificationAction modelData
                                                        width: Math.min(implicitWidth, parent.width)
                                                        text: modelData.text || (modelData.identifier === "default" ? qsTr("Open") : qsTr("Run action"))
                                                        onClicked: {
                                                            Haptics.uiTick();
                                                            modelData.invoke();
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: handle
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 48

                    Rectangle {
                        width: 44
                        height: 4
                        radius: 2
                        anchors.centerIn: parent
                        color: Theme.fgSurfaceVariant
                        opacity: shade.localDragInFlight ? 0.90 : 0.55
                    }
                }
            }

            // Stationary 1:1 drag-up zones (siblings of moving `sheet` inside `viewport` so
            // Qt6 DragHandler's local activeTranslation NEVER cancels out as `sheet.y` moves!)
            readonly property real openSheetW: Math.min(width, 1024)
            readonly property real openSheetX: (width - openSheetW) / 2

            Item {
                x: viewport.openSheetX
                y: 0
                width: viewport.openSheetW
                height: areas.y

                ShadeCloseDrag {
                    id: toolbarDrag
                    dragThreshold: 12
                }
            }

            Item {
                x: viewport.openSheetX
                y: areas.y
                width: areas.sideBySide ? viewport.openSheetW * 0.5 : viewport.openSheetW
                height: areas.sideBySide ? areas.height : Math.max(0, quickControls.height + areas.rowSpacing * 0.5)

                ShadeCloseDrag {
                    id: quickControlsDrag
                    dragThreshold: 14
                    allowStart: !quickControls.interactive
                }
            }

            Item {
                x: areas.sideBySide ? viewport.openSheetX + viewport.openSheetW * 0.5 : viewport.openSheetX
                y: areas.sideBySide ? areas.y : areas.y + notificationsCol.y
                width: areas.sideBySide ? viewport.openSheetW * 0.5 : viewport.openSheetW
                height: areas.sideBySide ? areas.height : notificationsCol.height

                ShadeCloseDrag {
                    id: notificationsDrag
                    dragThreshold: 14
                    allowStart: !notificationList.interactive
                }
            }

            Item {
                x: viewport.openSheetX
                y: Math.max(0, viewport.height - 48)
                width: viewport.openSheetW
                height: 48

                TapHandler {
                    dragThreshold: 10
                    enabled: !shade.localDragInFlight && shade.interactive
                    onTapped: {
                        Haptics.uiTick();
                        ShellState.closePanels();
                    }
                }

                ShadeCloseDrag {
                    id: handleDrag
                    dragThreshold: 8
                }
            }
        }

        Popup {
            id: powerMenu
            x: Math.round((canvas.width - width) / 2)
            y: Math.round((canvas.height - height) / 2)
            width: Math.min(340, canvas.width - 40)
            padding: 20
            modal: true
            dim: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

            background: Rectangle {
                radius: 28
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant
            }
            Overlay.modal: Rectangle { color: Theme.scrimFor(0.45) }

            contentItem: ColumnLayout {
                spacing: 10

                M3Text {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 4
                    text: qsTr("Power options")
                    font.pixelSize: 22
                    font.weight: Font.Medium
                }

                M3Button {
                    Layout.fillWidth: true
                    text: qsTr("Screen off")
                    onClicked: {
                        Haptics.uiTick();
                        powerMenu.close();
                        Compositor.powerAction("screen-off");
                    }
                }
                M3Button {
                    Layout.fillWidth: true
                    text: qsTr("Lock screen")
                    onClicked: {
                        Haptics.uiTick();
                        powerMenu.close();
                        Compositor.requestLock();
                    }
                }
                M3Button {
                    Layout.fillWidth: true
                    text: qsTr("Sleep")
                    onClicked: {
                        Haptics.uiTick();
                        powerMenu.close();
                        Compositor.powerAction("suspend");
                    }
                }
                M3Button {
                    Layout.fillWidth: true
                    text: qsTr("Restart")
                    onClicked: {
                        Haptics.heavy();
                        powerMenu.close();
                        Compositor.powerAction("reboot");
                    }
                }
                M3Button {
                    Layout.fillWidth: true
                    text: qsTr("Reboot to Fastboot")
                    onClicked: {
                        Haptics.heavy();
                        powerMenu.close();
                        Compositor.powerAction("fastboot");
                    }
                }
                M3Button {
                    Layout.fillWidth: true
                    filled: true
                    text: qsTr("Power off")
                    onClicked: {
                        Haptics.heavy();
                        powerMenu.close();
                        Compositor.powerAction("poweroff");
                    }
                }
                M3Button {
                    Layout.fillWidth: true
                    text: qsTr("Cancel")
                    onClicked: powerMenu.close()
                }
            }
        }

        // Modal Wi-Fi Password Popup for connecting to a new secured SSID
        Popup {
            id: wifiPassPopup
            property bool showPassword: false
            x: Math.round((canvas.width - width) / 2)
            y: {
                const availH = Math.max(height + 24, canvas.height - (ShellState.oskRequested ? ShellState.oskHeight + 24 : 0));
                return Math.max(20, Math.round((availH - height) / 2));
            }
            width: Math.min(420, canvas.width - 36)
            padding: 20
            modal: true
            dim: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: {
                if (ShellState.oskTarget === wifiPassField) ShellState.hideOsk();
                wifiPassField.clear();
                showPassword = false;
                shade.wifiAuthSsid = "";
                shade.wifiAuthSecurity = "";
            }

            function submitPassword(): void {
                const ssid = shade.wifiAuthSsid;
                const pw = wifiPassField.text;
                if (!ssid || !pw.length) return;
                wifiPassPopup.close();
                Compositor.connectWifi(ssid, pw);
            }

            background: Rectangle {
                radius: 28
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant
            }
            Overlay.modal: Rectangle { color: Theme.scrimFor(0.45) }

            contentItem: ColumnLayout {
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    M3Text {
                        Layout.fillWidth: true
                        text: shade.wifiAuthSsid
                        font.pixelSize: Theme.sp(20)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    M3Text {
                        Layout.fillWidth: true
                        text: shade.wifiAuthSecurity.length
                            ? qsTr("Enter %1 password").arg(shade.wifiAuthSecurity)
                            : qsTr("Enter Wi-Fi password")
                        font.pixelSize: Theme.sp(13)
                        color: Theme.fgSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Field {
                        id: wifiPassField
                        Layout.fillWidth: true
                        echoMode: wifiPassPopup.showPassword ? TextInput.Normal : TextInput.Password
                        passwordMaskDelay: 0
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        placeholderText: qsTr("Password")
                        Accessible.name: qsTr("Wi-Fi password")
                        onFieldTapped: {
                            wifiPassField.forceActiveFocus();
                            ShellState.openOsk(wifiPassField);
                        }
                        onAccepted: wifiPassPopup.submitPassword()
                    }

                    M3Button {
                        text: wifiPassPopup.showPassword ? qsTr("Hide") : qsTr("Show")
                        selected: wifiPassPopup.showPassword
                        onClicked: {
                            Haptics.uiTick();
                            wifiPassPopup.showPassword = !wifiPassPopup.showPassword;
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    M3Button {
                        text: qsTr("Cancel")
                        onClicked: {
                            Haptics.uiTick();
                            wifiPassPopup.close();
                        }
                    }
                    M3Button {
                        filled: true
                        enabled: wifiPassField.text.length > 0
                        text: qsTr("Connect")
                        onClicked: {
                            Haptics.uiTick();
                            wifiPassPopup.submitPassword();
                        }
                    }
                }
            }
        }
    }
}
