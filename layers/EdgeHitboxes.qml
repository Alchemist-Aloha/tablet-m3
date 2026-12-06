import QtQuick
import QtQuick.Shapes
import QtQuick.Templates as T
import Quickshell
import Quickshell.Wayland
import "../components"
import "../singletons"

Scope {
    id: edges

    readonly property bool buttonNav: ShellState.navMode === "buttons"
    readonly property int gestureStrip: hasKeyboard ? 20 : 34
    readonly property int navInset: 20
    readonly property int statusInset: 27
    readonly property int statusLeftInset: 108
    readonly property real flickSpeed: 420
    readonly property real navDistance: 44
    readonly property bool hasPanel: ShellState.settingsOpen || ShellState.recentsOpen
        || ShellState.shadeProgress > 0.002
    readonly property bool hasKeyboard: ShellState.oskRequested || ShellState.oskProgress > 0.002
    readonly property int recentsHoldMs: 135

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
    // Visual pill stays compact (20px), while active touch mask expands to 34px when keyboard is closed.
    Layer {
        id: navigation
        visible: !ShellState.locked
        implicitHeight: 34
        anchors { bottom: true; left: true; right: true }
        // App windows keep clear of this strip via the bottom gaps_out in hypr/tablet-m3.lua.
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
                visible: !edges.buttonNav || edges.hasKeyboard
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                width: 180
                height: edges.gestureStrip
                property bool keyboardAction: false

                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Home")
                Accessible.description: qsTr("Tap for Home, swipe up fast for Home, swipe up slowly or hold for recent apps, swipe left or right to switch windows.")
                Accessible.onPressAction: edges.homePressed()

                Rectangle {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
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
                    dragThreshold: 8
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

            // 3-Button Android navigation bar (Back · Home · Recents) when navMode === "buttons"
            Row {
                id: threeButtonBar
                visible: edges.buttonNav && !edges.hasKeyboard
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                height: edges.gestureStrip
                spacing: Math.min(84, Math.max(24, Math.round((navigation.width - 260) / 4)))

                component NavBarBtn: T.AbstractButton {
                    id: nbtn
                    property string svgPath: ""
                    implicitWidth: 68
                    implicitHeight: edges.gestureStrip
                    focusPolicy: Qt.NoFocus
                    hoverEnabled: true
                    scale: down ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

                    background: Rectangle {
                        anchors.centerIn: parent
                        width: 56
                        height: 26
                        radius: 13
                        color: nbtn.down ? Theme.primaryContainer
                             : nbtn.hovered ? Theme.scrimFor(0.42)
                             : Theme.scrimFor(0.32)
                    }
                    contentItem: Item {
                        Shape {
                            anchors.centerIn: parent
                            width: 16; height: 16
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: nbtn.down ? Theme.fgPrimaryContainer : Theme.fgSurface
                                strokeWidth: 1.9
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg { path: nbtn.svgPath }
                            }
                        }
                    }
                }

                NavBarBtn {
                    Accessible.name: qsTr("Back")
                    svgPath: "M 10.5 3.5 L 5.5 8 L 10.5 12.5"
                    onClicked: {
                        Haptics.uiTick();
                        ShellState.back();
                    }
                }
                NavBarBtn {
                    Accessible.name: qsTr("Home")
                    svgPath: "M 8 3 A 5 5 0 1 0 8 13 A 5 5 0 1 0 8 3 Z"
                    onClicked: edges.homePressed()
                }
                NavBarBtn {
                    Accessible.name: qsTr("Recent apps")
                    svgPath: "M 4 4 L 12 4 L 12 12 L 4 12 Z"
                    onClicked: {
                        Haptics.uiTick();
                        if (ShellState.recentsOpen) ShellState.closePanels();
                        else ShellState.showRecents();
                    }
                }
            }

            DragHandler {
                id: navDrag
                target: null
                dragThreshold: 6
                grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesCancellation
                enabled: active || route.length > 0 || ((!edges.buttonNav || edges.hasKeyboard) && !shadeDrag.inFlight && !ShellState.shadeDragging)

                property string route: ""
                property bool consumed: false
                property bool appSwipeStarted: false
                property real startSceneX: 0
                property real startSceneY: 0
                property real prevDx: 0
                property real prevDy: 0
                property double prevSampleMs: 0
                property real shadeOrigin: 1
                property real shadeTravel: 1
                property real distance: 0
                property real horizDistance: 0
                property real restDistance: 0
                property double restSince: 0
                property real sampledVx: 0
                property real sampledVelocity: 0
                property real sampledSpeed: 0
                property double sampledAt: 0

                function recentsCardMetrics() {
                    const sw = Math.max(1, navigation.screen?.width ?? 1140);
                    const sh = Math.max(1, (navigation.screen?.height ?? 714) - edges.statusInset);
                    const cardW = Math.min(620, sw * 0.72);
                    const targetScale = Math.max(0.45, Math.min(0.75, cardW / sw));
                    // Recents card center sits slightly below screen center due to 52px top toolbar
                    const targetY = Math.round(sh * 0.025);
                    return { scale: targetScale, y: targetY };
                }

                function sampleMovement(dx, dy) {
                    const now = Date.now();
                    const dt = now - prevSampleMs;
                    if (dt >= 4 && dt <= 120) {
                        const instVx = ((dx - prevDx) * 1000) / dt;
                        const instVy = ((dy - prevDy) * 1000) / dt;
                        sampledVx = sampledVx === 0 ? instVx : (sampledVx * 0.42 + instVx * 0.58);
                        sampledVelocity = sampledVelocity === 0 ? instVy : (sampledVelocity * 0.42 + instVy * 0.58);
                        sampledSpeed = Math.hypot(sampledVx, sampledVelocity);
                        sampledAt = now;
                    } else if (Math.abs(centroid.velocity.y) > 0.1 || Math.abs(centroid.velocity.x) > 0.1) {
                        sampledVx = centroid.velocity.x;
                        sampledVelocity = centroid.velocity.y;
                        sampledSpeed = Math.hypot(sampledVx, sampledVelocity);
                        sampledAt = now;
                    }
                    prevDx = dx;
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

                    if ((route === "apps" || route === "home") && !appSwipeStarted) {
                        if (Math.abs(dx) > 32 && Math.abs(dx) > Math.abs(dy) * 1.4 && distance < 32) {
                            recentHold.stop();
                            route = "quickswitch";
                            return;
                        }
                    }

                    // Shared AOSP finger-drag zoom gesture for Home & Multitask when leaving an app
                    if (route === "apps") {
                        if (!appSwipeStarted && distance >= 6) {
                            appSwipeStarted = true;
                            ShellState.beginAppSwipe(Compositor.currentActiveToplevel());
                        }
                        if (appSwipeStarted) {
                            const sh = Math.max(1, (navigation.screen?.height ?? 714) - edges.statusInset);
                            ShellState.updateAppSwipe(dx, dy, sh);

                            // AOSP MotionPauseDetector: slow drag (<240 px/s) or pause past 52dp
                            // transitions smoothly into Multitask peek; fast drag resets timer.
                            if (distance >= 52) {
                                if (ShellState.appSwipePhase === "dragging") {
                                    if (sampledSpeed < 240) {
                                        if (!recentHold.running) {
                                            restDistance = distance;
                                            restSince = Date.now();
                                            recentHold.restart();
                                        }
                                    } else {
                                        // Moving fast: disallow pause while flinging upward
                                        recentHold.stop();
                                    }
                                }
                            } else {
                                recentHold.stop();
                                if (ShellState.appSwipePhase === "overview_peek" && distance < 30) {
                                    ShellState.leaveAppSwipeOverviewPeek();
                                }
                            }
                        }
                        return;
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
                    const vx = edges.releaseVelocity(sampledVx, sampledAt);
                    const reachedHold = edges.canOpenRecents(route) && recentHold.running
                        && Date.now() - restSince >= edges.recentsHoldMs;
                    const destination = route;
                    const finalDx = horizDistance;
                    const wasAppSwipe = appSwipeStarted;
                    recentHold.stop();
                    route = "";
                    appSwipeStarted = false;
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

                    if (destination === "apps") {
                        if (!wasAppSwipe) {
                            if (completed && (distance >= edges.navDistance
                                || (distance >= 20 && velocity < -edges.flickSpeed))) {
                                Haptics.uiTick();
                                Compositor.goHome();
                            }
                            return;
                        }
                        const metrics = recentsCardMetrics();
                        // Priority 1: cancelled, downward flick, or too short & not flicked -> cancel back to app
                        if (!completed || velocity > 320 || (distance < 34 && velocity > -360)) {
                            ShellState.settleAppSwipe("cancel", vx, velocity, metrics.scale, metrics.y);
                            return;
                        }
                        // Priority 2: fast upward flick ALWAYS goes Home (even if slow-drag already peeked Multitask!)
                        if (velocity < -edges.flickSpeed && distance >= 20) {
                            Haptics.uiTick();
                            Compositor.goHomeFromSwipe();
                            ShellState.settleAppSwipe("home", vx, velocity, metrics.scale, metrics.y);
                            return;
                        }
                        // Priority 3: already transitioned to Multitask peek via slow drag/pause -> settle into Multitask
                        if (ShellState.appSwipePhase === "overview_peek") {
                            ShellState.settleAppSwipe("recents", vx, velocity, metrics.scale, metrics.y);
                            return;
                        }
                        // Priority 4: slow drag released past 72dp -> Multitask
                        if (distance >= 72 && Math.abs(velocity) <= 180) {
                            Haptics.uiTick();
                            ShellState.settleAppSwipe("recents", vx, velocity, metrics.scale, metrics.y);
                            return;
                        }
                        // Priority 5: medium upward drag -> Home
                        if (distance >= edges.navDistance) {
                            Haptics.uiTick();
                            Compositor.goHomeFromSwipe();
                            ShellState.settleAppSwipe("home", vx, velocity, metrics.scale, metrics.y);
                            return;
                        }
                        ShellState.settleAppSwipe("cancel", vx, velocity, metrics.scale, metrics.y);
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
                        || (distance >= 20 && velocity < -edges.flickSpeed))) {
                        Haptics.uiTick();
                        if (destination === "keyboard")
                            ShellState.hideOsk();
                        else if (destination === "panel")
                            ShellState.closePanels();
                        else if (destination === "home")
                            ShellState.showRecents();
                    }
                }

                onActiveChanged: {
                    if (active) {
                        if (ShellState.locked) return;
                        consumed = true;
                        appSwipeStarted = false;
                        startSceneX = centroid.scenePressPosition.x;
                        startSceneY = centroid.scenePressPosition.y;
                        prevDx = centroid.scenePosition.x - startSceneX;
                        prevDy = centroid.scenePosition.y - startSceneY;
                        prevSampleMs = Date.now();
                        distance = 0;
                        horizDistance = 0;
                        sampledVx = 0;
                        sampledVelocity = 0;
                        sampledSpeed = 0;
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
                interval: edges.recentsHoldMs
                onTriggered: {
                    if (!navDrag.active || ShellState.locked) return;
                    if (navDrag.route === "apps" && navDrag.appSwipeStarted) {
                        // Only transition into Multitask peek if still dragging slowly or paused
                        const stillSlow = Date.now() - navDrag.sampledAt > 90 || navDrag.sampledSpeed < 240;
                        if (stillSlow && navDrag.distance >= 52 && ShellState.appSwipePhase === "dragging") {
                            Haptics.uiTick();
                            ShellState.enterAppSwipeOverviewPeek();
                        }
                    } else if (edges.canOpenRecents(navDrag.route)) {
                        navDrag.route = "consumed";
                        Haptics.uiTick();
                        ShellState.showRecents();
                    }
                }
            }
        }
    }
}
