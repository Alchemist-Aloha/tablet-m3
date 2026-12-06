//@ pragma StateDir $BASE/tablet-m3
//@ pragma IconTheme breeze-dark
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland
import "singletons"
import "components"
import "layers"
import "overlays"

ShellRoot {
    id: root
    readonly property bool isolated: Quickshell.env("TABLET_M3_ISOLATED") === "1"
    property var transientNotifications: []
    property bool backCommitted: false
    property bool backClosing: false

    Component.onCompleted: {
        Quickshell.watchFiles = false;
        ShellState.notificationServer = server;
        void Haptics.binary;
    }

    // Screen timeout: DPMS off after ShellState.screenTimeout s without input; wake only what we turned off,
    // so a screen switched off with the power button is not woken by a stray touch.
    // Quickshell 0.3.2's IdleMonitor ignores later timeout changes, so Variants recreates it per value.
    property bool screenOffByIdle: false
    Variants {
        model: ShellState.screenTimeout > 0 ? [ShellState.screenTimeout] : []
        IdleMonitor {
            required property int modelData
            timeout: modelData
            respectInhibitors: true
            onIsIdleChanged: {
                if (isIdle) {
                    root.screenOffByIdle = true;
                    Quickshell.execDetached(["bash", Compositor.helper, "dpms", "off", Compositor.panelOutput]);
                } else if (root.screenOffByIdle) {
                    root.screenOffByIdle = false;
                    Quickshell.execDetached(["bash", Compositor.helper, "dpms", "idle-on", Compositor.panelOutput]);
                }
            }
        }
    }

    NotificationServer {
        id: server
        actionsSupported: true
        persistenceSupported: true
        bodyMarkupSupported: false
        onNotification: notification => {
            notification.tracked = true;
            if (!notification.lastGeneration) toast.show(notification);
            if (notification.transient) {
                const timeout = notification.expireTimeout;
                if (timeout !== 0) root.transientNotifications = root.transientNotifications.concat({notification, expiry: Date.now() + (timeout > 0 ? timeout * 1000 : 5000)});
            }
        }
    }
    Binding {
        target: ShellState
        property: "notificationCount"
        value: server.trackedNotifications.values.length
    }
    Timer {
        interval: 1000; repeat: true; running: root.transientNotifications.length > 0
        onTriggered: {
            const now = Date.now();
            root.transientNotifications = root.transientNotifications.filter(entry => {
                if (!entry.notification) return false;
                if (entry.expiry > now) return true;
                entry.notification.expire();
                return false;
            });
        }
    }

    DesktopHome {}
    StatusBar {}
    QuickShade { notifications: server }
    RecentsOverview {}
    SettingsSheet {}
    VirtualKeyboard { blocked: polkit.active }
    HardwareOsd {}
    ToastBanner { id: toast }
    PowerMenu {}
    PolkitDialog { id: polkit; enabled: !root.isolated }
    Binding { target: ShellState; property: "oskBlocked"; value: polkit.active }
    Binding { target: Theme; property: "reduceMotion"; value: ShellState.reduceMotion }
    Binding { target: Theme; property: "fontScale"; value: ShellState.fontScale }
    EdgeHitboxes {}

    // AOSP BackPanelController / EdgePanelParams Predictive Back physics
    AndroidSpring {
        id: backStretchSpring
        stiffness: 760
        dampingRatio: 0.78
        minValue: 0
        maxValue: 96
        epsilon: 0.3
        velocityEpsilon: 1.5
    }
    AndroidSpring {
        id: backPopSpring
        stiffness: Theme.springFastSpatialK
        dampingRatio: 0.58
        value: 1.0
        target: 1.0
        minValue: 0.4
        maxValue: 1.35
    }
    AndroidSpring {
        id: backAlphaSpring
        stiffness: 650
        dampingRatio: 1.0
        minValue: 0
        maxValue: 1
    }

    Layer {
        visible: !ShellState.locked && (backStretchSpring.value > 0.5 || backAlphaSpring.value > 0.01)
        anchors { top: true; left: true; right: true; bottom: true }
        WlrLayershell.namespace: "tablet-m3-back"
        mask: Region {}

        // AOSP Android 14-16 detached Material 3 predictive-back pill with threshold spring morph
        Rectangle {
            id: backPill
            readonly property real stretch: backStretchSpring.value
            readonly property real morph: root.backCommitted ? 1 : Math.min(1, stretch / 42)
            width: 34 + 18 * morph
            height: 46 + (root.backCommitted ? 4 : 0)
            radius: height / 2
            readonly property real edgeOffset: Math.max(4, stretch * 0.48 - 6)
            x: ShellState.backRight ? parent.width - width - edgeOffset : edgeOffset
            y: Math.max(36, Math.min(parent.height - height - 64, parent.height * ShellState.backY - height / 2))
            scale: backPopSpring.value
            opacity: backAlphaSpring.value
            color: root.backCommitted ? Theme.primary : Theme.primaryContainer
            border.width: root.backCommitted ? 0 : 1
            border.color: Theme.outlineVariant

            Behavior on color { ColorAnimation { duration: 110 } }
            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Shape {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.backCommitted ? (ShellState.backRight ? -2 : 2) : 0
                width: 20; height: 20
                Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                transform: Scale {
                    origin.x: 10
                    xScale: ShellState.backRight ? -1 : 1
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.backCommitted ? Theme.fgPrimary : Theme.fgPrimaryContainer
                    strokeWidth: 2.4
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 12.5 5 L 7.5 10 L 12.5 15" }
                }
            }
        }
    }

    IpcHandler {
        target: "shell"
        function ping(): string { return "tablet-m3"; }
        function quit(): bool {
            if (ShellState.locked || ShellState.lockSecure) return false;
            Qt.callLater(Qt.quit);
            return true;
        }
        function lock(): void { Compositor.requestLock(); }
        function isLocked(): bool { return ShellState.locked || ShellState.lockSecure; }
        function lockSecure(): bool { return ShellState.lockSecure; }
        function polkitReady(): bool { return polkit.registered; }
        function home(): void { if (!ShellState.locked) Compositor.goHome(); }
        function shade(): void { ShellState.showShade(); }
        function drawer(): void { if (!ShellState.locked) Compositor.goHome(); }
        function recents(): void { ShellState.showRecents(); }
        function close(): void { if (!ShellState.locked) ShellState.closePanels(); }
        function back(): void { ShellState.back(); }
        function powerMenu(): void { if (!ShellState.locked) ShellState.openPowerMenu(); }
    }
    IpcHandler {
        target: "settings"
        function open(): void { ShellState.openSettings(true); }
        function sheet(): void { ShellState.openSettings(false); }
        function wallpaper(path: string): void { if (!ShellState.locked) Compositor.setWallpaper(path); }
        function rotation(locked: bool): void { if (!ShellState.locked) Compositor.setRotationLocked(locked); }
        function toggleRotation(): void { rotation(!ShellState.rotationLocked); }
        function rotate(): void { if (!ShellState.locked) Compositor.rotateStep(); }
        function syncTouch(): void { Compositor.syncTouchOrientation(); }
        function chargeLimit(enabled: bool): void { if (!ShellState.locked) Compositor.setChargeLimit(enabled); }
        function toggleChargeLimit(): void { if (!ShellState.locked) Compositor.toggleChargeLimit(); }
        function chargeLimitStatus(): string {
            if (!Compositor.chargeLimitSupported) return "unsupported";
            return (Compositor.chargeLimitEnabled ? "on" : "off") + " " + Compositor.chargeLimitStart + " " + Compositor.chargeLimitEnd;
        }
    }
    IpcHandler {
        target: "hardware"
        function volume(step: real): void { Compositor.setVolume(Compositor.volume + step); }
        function mute(): void { Compositor.toggleMute(); }
        function brightness(step: real): void { Compositor.setBrightness(Compositor.brightness + step); }
    }
    IpcHandler {
        target: "osk"
        function open(): void { ShellState.openOsk(); }
        function hide(): void { ShellState.hideOsk(); }
        function toggle(): void { ShellState.toggleOsk(); }
        function toggleLayout(): void { ShellState.oskSplitMode = !ShellState.oskSplitMode; }
        function focus(typing: bool): void {
            if (!typing) {
                if (ShellState.oskFromExternalFocus) hide();
                return;
            }
            if (Date.now() - ShellState.lastOskHideMs < 260) return;
            if (!ShellState.oskRequested && !Compositor.onHome) ShellState.openOsk(null, true);
        }
    }
    IpcHandler {
        target: "gestures"
        function start(side: string, y: real): void {
            if (ShellState.locked || (side !== "left" && side !== "right")) return;
            clearStaleBack.restart();
            root.backCommitted = false;
            root.backClosing = false;
            ShellState.backRight = side === "right";
            ShellState.backY = ShellState.clamp(y);
            ShellState.backDragging = true;
            ShellState.backDistance = 0;
            ShellState.backProgress = 0;
            backStretchSpring.snapTo(4);
            backPopSpring.snapTo(0.85);
            backPopSpring.animateTo(1.0, 2.0);
            backAlphaSpring.animateTo(1.0, 0);
        }
        function update(distance: real): void {
            if (!ShellState.backDragging) return;
            clearStaleBack.restart();
            const d = Math.max(0, distance);
            ShellState.backDistance = d;
            ShellState.backProgress = ShellState.clamp(d / 100);
            backStretchSpring.animateTo(Theme.rubberBand(d, 88, 0.65), 0);
            if (!root.backCommitted && d >= 56) {
                root.backCommitted = true;
                Haptics.uiTick();
                // Authentic AOSP threshold commit bounce
                backPopSpring.animateTo(1.0, 4.2);
            } else if (root.backCommitted && d < 42) {
                root.backCommitted = false;
                backPopSpring.animateTo(0.94, -2.0);
            }
        }
        function finish(distance: real, cancelled: bool): void {
            if (!ShellState.backDragging) return;
            clearStaleBack.stop();
            ShellState.backDragging = false;
            ShellState.backProgress = 0;
            ShellState.backDistance = 0;
            const didCommit = !cancelled && distance >= 56;
            root.backCommitted = didCommit;
            if (didCommit) {
                backPopSpring.animateTo(0.62, -2.5);
                backAlphaSpring.animateTo(0, 0);
                backStretchSpring.animateTo(backStretchSpring.value + 10, 0);
                ShellState.back();
            } else {
                // Cancel: spring retract smoothly back to edge
                backPopSpring.animateTo(0.85, 0);
                backStretchSpring.animateTo(0, 0);
                backAlphaSpring.animateTo(0, 0);
            }
        }
    }
    Timer {
        id: clearStaleBack
        interval: 3000
        onTriggered: {
            ShellState.backDragging = false;
            ShellState.backProgress = 0;
            ShellState.backDistance = 0;
            root.backCommitted = false;
            backStretchSpring.animateTo(0, 0);
            backAlphaSpring.animateTo(0, 0);
        }
    }
}
