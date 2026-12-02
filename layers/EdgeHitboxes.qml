import QtQuick
import QtQuick.Shapes
import QtQuick.Templates as T
import Quickshell
import Quickshell.Wayland
import "../components"
import "../singletons"

Scope {
    id: edges

    readonly property int gestureStrip: 20
    readonly property int navInset: 20
    readonly property int statusInset: 27
    readonly property int statusLeftInset: 96
    readonly property real flickSpeed: 580
    readonly property real navDistance: 44
    readonly property bool hasPanel: ShellState.settingsOpen || ShellState.recentsOpen
        || ShellState.shadeProgress > 0.002
    readonly property bool hasKeyboard: ShellState.oskRequested || ShellState.oskProgress > 0.002
    readonly property int recentsHoldMs: 170

    function canOpenRecents(route) {
        return !ShellState.recentsOpen && (route === "home" || route === "apps" || route === "keyboard");
    }

    function switchAdjacentWindow(step: int): void {
        const wins = ToplevelManager.toplevels.values;
        if (!wins || wins.length === 0) return;
        const active = ToplevelManager.activeToplevel;
        let idx = -1;
        for (let i = 0; i < wins.length; ++i) {
            if (wins[i] === active) { idx = i; break; }
        }
        let targetIdx;
        if (idx < 0) targetIdx = step > 0 ? 0 : wins.length - 1;
        else targetIdx = (idx + step + wins.length) % wins.length;
        if (targetIdx === idx && wins.length === 1 && !Compositor.onHome) return;
        Haptics.uiTick();
        ShellState.closePanels();
        wins[targetIdx].activate();
    }

    function resetDrags(): void {
        shadeDrag.finishShadeDrag(true);
        navDrag.finishNavDrag(true);
        navTarget.keyboardAction = false;
        recentHold.stop();
        staleDragGuard.stop();
    }

    Timer {
        id: staleDragGuard
        interval: 3500
        onTriggered: {
            if (!shadeDrag.active && !navDrag.active) edges.resetDrags();
        }
    }

    Connections {
        target: ShellState
        function onLockedChanged() {
            if (ShellState.locked) edges.resetDrags();
        }
    }

    function slideTravel(screen) {
        return Math.max(1, (screen?.height ?? 0) - statusInset - navInset);
    }

    function settleOpen(progress, distance, velocity) {
        return progress > 0.30 || (distance >= gestureStrip && velocity > flickSpeed);
    }

    function releaseVelocity(sample, sampledAt) {
        return Date.now() - sampledAt <= 120 ? sample : 0;
    }

    function homePressed() {
        if (ShellState.locked || shadeDrag.inFlight || navDrag.route.length)
            return;
        Haptics.uiTick();
        if (hasPanel || hasKeyboard) {
            if (hasKeyboard)
                ShellState.hideOsk();
            else
                ShellState.closePanels();
        } else if (!Compositor.onHome) {
            Compositor.goHome();
        }
    }

    // Full status-bar height top edge: drag down OR tap to open Quick Settings
    Layer {
        id: topEdge
        visible: !ShellState.locked
        anchors { top: true; left: true; right: true }
        implicitHeight: edges.statusInset + 2
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "tablet-m3-top-edge"
        onVisibleChanged: if (!visible) shadeDrag.finishShadeDrag(true)
        mask: Region {
            x: edges.statusLeftInset
            width: Math.max(0, topEdge.width - edges.statusLeftInset)
            height: topEdge.height
        }

        Item {
            anchors.fill: parent

            TapHandler {
                dragThreshold: 8
                enabled: !shadeDrag.inFlight && !navDrag.route.length
                onTapped: {
                    Haptics.uiTick();
                    if (ShellState.shadeProgress > 0.25 || ShellState.shadeTarget > 0.5)
                        ShellState.closePanels();
                    else
                        ShellState.showShade();
                }
            }

            DragHandler {
                id: shadeDrag
                target: null
                xAxis.enabled: false
                dragThreshold: 8
                grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesCancellation
                enabled: active || inFlight || (!navDrag.route.length && !ShellState.shadeDragging
                    && !ShellState.settingsOpen && !ShellState.recentsOpen)

                property bool inFlight: false
                property real origin: 0
                property real startSceneY: 0
                property real prevDelta: 0
                property double prevSampleMs: 0
                property real distance: 0
                property real travel: 1
                property real sampledVelocity: 0
                property double sampledAt: 0

                function sampleMovement(delta) {
                    const now = Date.now();
                    const dt = now - prevSampleMs;
                    if (dt >= 4 && dt <= 120) {
                        const instVy = ((delta - prevDelta) * 1000) / dt;
                        sampledVelocity = sampledVelocity === 0 ? instVy : (sampledVelocity * 0.40 + instVy * 0.60);
                        sampledAt = now;
                    } else if (Math.abs(centroid.velocity.y) > 0.1) {
                        sampledVelocity = centroid.velocity.y;
                        sampledAt = now;
                    }
                    prevDelta = delta;
                    prevSampleMs = now;
                    updateDistance(delta);
                }

                function updateDistance(delta) {
                    distance = delta;
                    ShellState.dragShade(origin + distance / travel);
                }

                function finishShadeDrag(cancelled: bool): void {
                    if (!inFlight) return;
                    inFlight = false;
                    if (!navDrag.route.length) staleDragGuard.stop();
                    if (!ShellState.shadeDragging) return;
                    if (cancelled) {
                        ShellState.endShade(0, origin >= 0.5 ? ShellState.shadeProgress > 0.80 : ShellState.shadeProgress >= 0.5);
                        return;
                    }
                    const velocity = edges.releaseVelocity(sampledVelocity, sampledAt);
                    let open;
                    if (origin >= 0.5) {
                        open = Math.abs(velocity) > 320 && Math.abs(distance) >= 12
                            ? velocity > 0 : ShellState.shadeProgress > 0.82;
                    } else {
                        open = edges.settleOpen(ShellState.shadeProgress, distance, velocity);
                    }
                    if (open !== (origin >= 0.5)) Haptics.uiTick();
                    ShellState.endShade(velocity, open);
                }

                onActiveChanged: {
                    if (active) {
                        if (ShellState.locked) return;
                        origin = ShellState.shadeProgress;
                        startSceneY = centroid.scenePressPosition.y;
                        prevDelta = centroid.scenePosition.y - startSceneY;
                        prevSampleMs = Date.now();
                        distance = 0;
                        sampledVelocity = 0;
                        sampledAt = 0;
                        travel = edges.slideTravel(topEdge.screen);
                        inFlight = true;
                        staleDragGuard.restart();
                        ShellState.beginShade();
                        sampleMovement(centroid.scenePosition.y - startSceneY);
                    } else {
                        finishShadeDrag(false);
                    }
                }

                onTranslationChanged: {
                    if (active && inFlight)
                        sampleMovement(centroid.scenePosition.y - startSceneY);
                }

                onGrabChanged: (transition, point) => {
                    if (!inFlight) return;
                    if (transition === PointerDevice.UngrabExclusive) {
                        if (point.state === EventPoint.Released) {
                            updateDistance(point.scenePosition.y - startSceneY);
                            finishShadeDrag(false);
                        } else {
                            finishShadeDrag(true);
                        }
                    } else if (transition === PointerDevice.CancelGrabExclusive) {
                        finishShadeDrag(true);
                    }
                }
            }
        }
    }

    // Compact Bottom Pull-Up Gesture Indicator (sits on WlrLayer.Overlay above apps & keyboard)
    Layer {
        id: navigation
        visible: !ShellState.locked
        implicitHeight: edges.navInset
        anchors { bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "tablet-m3-navigation"
        onVisibleChanged: if (!visible) edges.resetDrags()
        onWidthChanged: edges.resetDrags()
        onHeightChanged: edges.resetDrags()
        mask: Region {
            item: bottomStrip
        }

        Item {
            anchors.fill: parent

            Item {
                id: bottomStrip
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: edges.gestureStrip
            }

            Item {
                id: navTarget
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                width: 156
                height: edges.navInset
                property bool keyboardAction: false

                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Home")
                Accessible.description: qsTr("Tap for Home, swipe up and hold for recent apps, swipe left or right to switch windows.")
                Accessible.onPressAction: edges.homePressed()

                Rectangle {
                    anchors.centerIn: parent
                    width: 128
                    height: 8
                    radius: 4
                    color: Theme.scrimFor(0.45)

                    Rectangle {
                        anchors.centerIn: parent
                        width: navTap.pressed || navDrag.route.length ? 122 : 114
                        height: 4
                        radius: 2
                        color: navTap.pressed || navDrag.route.length ? Theme.primary : Theme.fgSurface
                        Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutQuad } }
                    }
                }

                TapHandler {
                    id: navTap
                    dragThreshold: 10
                    onPressedChanged: {
                        if (pressed)
                            navTarget.keyboardAction = false;
                        else
                            Qt.callLater(() => { if (!pressed) navTarget.keyboardAction = false; });
                    }
                    onTapped: {
                        if (!navTarget.keyboardAction && !navDrag.consumed)
                            edges.homePressed();
                    }
                    onLongPressed: {
                        if (!navDrag.route.length && !shadeDrag.inFlight && !ShellState.locked) {
                            navTarget.keyboardAction = true;
                            Haptics.uiTick();
                            ShellState.toggleOsk();
                        }
                    }
                }
            }

            DragHandler {
                id: navDrag
                target: null
                dragThreshold: 10
                grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesCancellation
                enabled: active || route.length > 0 || (!shadeDrag.inFlight && !ShellState.shadeDragging)

                property string route: ""
                property bool consumed: false
                property real startSceneX: 0
                property real startSceneY: 0
                property real prevDy: 0
                property double prevSampleMs: 0
                property real shadeOrigin: 1
                property real shadeTravel: 1
                property real distance: 0
                property real horizDistance: 0
                property real restDistance: 0
                property double restSince: 0
                property real sampledVelocity: 0
                property double sampledAt: 0

                function sampleMovement(dx, dy) {
                    const now = Date.now();
                    const dt = now - prevSampleMs;
                    if (dt >= 4 && dt <= 120) {
                        const instVy = ((dy - prevDy) * 1000) / dt;
                        sampledVelocity = sampledVelocity === 0 ? instVy : (sampledVelocity * 0.40 + instVy * 0.60);
                        sampledAt = now;
                    } else if (Math.abs(centroid.velocity.y) > 0.1) {
                        sampledVelocity = centroid.velocity.y;
                        sampledAt = now;
                    }
                    prevDy = dy;
                    prevSampleMs = now;
                    updateDistance(dx, dy);
                }

                function updateDistance(dx, dy) {
                    horizDistance = dx;
                    distance = -dy;

                    if (route === "shade") {
                        ShellState.dragShade(shadeOrigin + dy / shadeTravel);
                        return;
                    }

                    if (route === "apps" || route === "home") {
                        if (Math.abs(dx) > 36 && Math.abs(dx) > Math.abs(dy) * 1.4 && distance < 32) {
                            recentHold.stop();
                            route = "quickswitch";
                            return;
                        }
                    }

                    if (edges.canOpenRecents(route)) {
                        if (distance < edges.navDistance) {
                            recentHold.stop();
                        } else if (!recentHold.running || Math.abs(distance - restDistance) >= 16) {
                            restDistance = distance;
                            restSince = Date.now();
                            recentHold.restart();
                        }
                    }
                }

                function finishNavDrag(cancelled: bool): void {
                    if (!route.length) return;
                    const completed = !cancelled && !ShellState.locked;
                    const velocity = edges.releaseVelocity(sampledVelocity, sampledAt);
                    const reachedHold = edges.canOpenRecents(route) && recentHold.running
                        && Date.now() - restSince >= edges.recentsHoldMs;
                    const destination = route;
                    const finalDx = horizDistance;
                    recentHold.stop();
                    route = "";
                    if (!shadeDrag.inFlight) staleDragGuard.stop();
                    Qt.callLater(() => { if (!route.length) consumed = false; });

                    if (destination === "shade") {
                        if (ShellState.shadeDragging) {
                            if (!completed) {
                                ShellState.endShade(0, ShellState.shadeProgress > 0.80);
                            } else {
                                const open = Math.abs(velocity) > 320 && Math.abs(distance) >= 12
                                    ? velocity > 0 : ShellState.shadeProgress > 0.82;
                                if (!open) Haptics.uiTick();
                                ShellState.endShade(velocity, open);
                            }
                        }
                        return;
                    }

                    if (completed && destination === "quickswitch") {
                        if (Math.abs(finalDx) >= 48) {
                            edges.switchAdjacentWindow(finalDx < 0 ? 1 : -1);
                        }
                    } else if (completed && reachedHold) {
                        Haptics.uiTick();
                        ShellState.showRecents();
                    } else if (completed && (distance >= edges.navDistance
                        || (distance >= edges.gestureStrip && velocity < -edges.flickSpeed))) {
                        Haptics.uiTick();
                        if (destination === "keyboard")
                            ShellState.hideOsk();
                        else if (destination === "panel")
                            ShellState.closePanels();
                        else if (destination === "apps")
                            Compositor.goHome();
                    }
                }

                onActiveChanged: {
                    if (active) {
                        if (ShellState.locked) return;
                        consumed = true;
                        startSceneX = centroid.scenePressPosition.x;
                        startSceneY = centroid.scenePressPosition.y;
                        prevDy = centroid.scenePosition.y - startSceneY;
                        prevSampleMs = Date.now();
                        distance = 0;
                        horizDistance = 0;
                        sampledVelocity = 0;
                        sampledAt = 0;
                        staleDragGuard.restart();
                        if (navTarget.keyboardAction) {
                            route = "consumed";
                        } else if (edges.hasKeyboard) {
                            route = "keyboard";
                        } else if (ShellState.shadeProgress > 0.02 && !ShellState.settingsOpen && !ShellState.recentsOpen) {
                            route = "shade";
                            shadeOrigin = ShellState.shadeProgress;
                            shadeTravel = edges.slideTravel(navigation.screen);
                            ShellState.beginShade();
                        } else if (edges.hasPanel) {
                            route = "panel";
                        } else if (Compositor.onHome) {
                            route = "home";
                        } else {
                            route = "apps";
                        }
                        sampleMovement(
                            centroid.scenePosition.x - startSceneX,
                            centroid.scenePosition.y - startSceneY
                        );
                    } else {
                        finishNavDrag(false);
                    }
                }

                onTranslationChanged: {
                    if (active && route.length)
                        sampleMovement(centroid.scenePosition.x - startSceneX, centroid.scenePosition.y - startSceneY);
                }

                onGrabChanged: (transition, point) => {
                    if (!route.length) return;
                    if (transition === PointerDevice.UngrabExclusive) {
                        if (point.state === EventPoint.Released) {
                            updateDistance(
                                point.scenePosition.x - startSceneX,
                                point.scenePosition.y - startSceneY
                            );
                            finishNavDrag(false);
                        } else {
                            finishNavDrag(true);
                        }
                    } else if (transition === PointerDevice.CancelGrabExclusive) {
                        finishNavDrag(true);
                    }
                }
            }

            Timer {
                id: recentHold
                interval: edges.recentsHoldMs + 1
                onTriggered: {
                    if (navDrag.active && edges.canOpenRecents(navDrag.route) && !ShellState.locked) {
                        navDrag.route = "consumed";
                        Haptics.uiTick();
                        ShellState.showRecents();
                    }
                }
            }
        }
    }
}
