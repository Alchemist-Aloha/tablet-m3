import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components"
import "../singletons"

Layer {
    id: window
    property bool blocked: false
    readonly property int bottomSafeInset: 20
    // In split layout mode, reserve the keyboard height as a Wayland exclusive zone when open
    // for external app windows so Hyprland tiles the app directly above the keyboard with zero overlap.
    readonly property bool splitActive: ShellState.oskSplitMode && ShellState.oskRequested
        && !ShellState.oskTarget && !blocked && !ShellState.locked
    // Render on WlrLayer.Top so the WlrLayer.Overlay bottom pull-up indicator sits cleanly above
    // the keyboard's bottom safe area without ever blocking swipe-up / multitask gestures.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "tablet-m3-keyboard"
    exclusionMode: splitActive ? ExclusionMode.Normal : ExclusionMode.Ignore
    // Minus the 33 px bottom gaps_out (hypr/tablet-m3.lua) that already keeps tiles off the gesture strip.
    exclusiveZone: splitActive ? window.implicitHeight - 33 : 0
    anchors { left: true; right: true; bottom: true }
    margins.bottom: 0
    implicitHeight: keyboard.implicitHeight + 22 + bottomSafeInset
    visible: !blocked && !ShellState.locked && (ShellState.oskRequested || ShellState.oskProgress > 0.015)
    mask: Region {
        width: ShellState.oskRequested ? window.width : 0
        height: ShellState.oskRequested ? Math.max(0, window.implicitHeight - window.bottomSafeInset) : 0
    }

    Binding {
        target: ShellState
        property: "oskHeight"
        value: window.implicitHeight
    }

    AndroidSpring {
        id: dragOffsetSpring
        stiffness: 520
        dampingRatio: 0.78
        minValue: -20
        maxValue: window.implicitHeight
        epsilon: 0.5
        velocityEpsilon: 4
    }

    onVisibleChanged: {
        if (!visible) {
            headerDrag.finishHeaderDrag(true)
            dragOffsetSpring.snapTo(0)
            keyboard.resetState()
        }
    }

    Rectangle {
        id: keyboardSurface
        y: Math.round(height * (1 - ShellState.oskProgress) + dragOffsetSpring.value)
        opacity: ShellState.clamp(ShellState.oskProgress * 4)
        width: parent.width
        height: window.implicitHeight
        color: Theme.surfaceContainer
        topLeftRadius: window.splitActive ? 0 : 24
        topRightRadius: window.splitActive ? 0 : 24

        Rectangle {
            visible: window.splitActive
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 1
            color: Theme.outlineVariant
            opacity: 0.35
        }

        // Interactive swipe-down grab handle visual pill (moves with keyboardSurface)
        Item {
            id: dragHeader
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 22

            Rectangle {
                anchors.centerIn: parent
                width: 38
                height: 4
                radius: 2
                color: Theme.fgSurfaceVariant
                opacity: headerDrag.inFlight ? 0.85 : 0.45
            }
        }

        TouchKeys {
            id: keyboard
            width: Math.max(0, parent.width - 24)
            y: 22
            anchors.horizontalCenter: parent.horizontalCenter
            enabled: !window.blocked && ShellState.oskRequested && !ShellState.locked
            auxiliaryHide: true
            showUtilityRow: !ShellState.oskTarget
            onHideRequested: ShellState.hideOsk()
            onKeyPressed: (keysym, value, modifiers) => {
                if (window.blocked || ShellState.locked || !ShellState.oskRequested) return
                const target = ShellState.oskTarget
                if (target) edit(target, keysym, value)
                else if (value.length && !modifiers.length) Compositor.typeText(value)
                else Compositor.key(keysym, modifiers)
            }
        }
    }

    // Stationary top drag zone so Qt6 DragHandler's activeTranslation never cancels out as keyboardSurface moves
    Item {
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: 24

        DragHandler {
            id: headerDrag
            target: null
            xAxis.enabled: false
            dragThreshold: 6
            property bool inFlight: false
            property real startSceneY: 0
            property real lastVy: 0
            property double lastTs: 0

            function finishHeaderDrag(cancelled: bool): void {
                if (!inFlight) return
                inFlight = false
                const vy = Date.now() - lastTs <= 140 ? lastVy : 0
                const off = dragOffsetSpring.value
                if (!cancelled && (off > 52 || (off > 18 && vy > 420))) {
                    Haptics.uiTick()
                    dragOffsetSpring.snapTo(0)
                    ShellState.hideOsk(-Math.min(5.0, Math.max(1.0, vy / Math.max(1, keyboardSurface.height))))
                } else {
                    dragOffsetSpring.animateTo(0, cancelled ? 0 : vy)
                }
            }

            onActiveChanged: {
                if (active) {
                    dragOffsetSpring.stop()
                    startSceneY = centroid.scenePressPosition.y
                    lastVy = 0
                    lastTs = 0
                    inFlight = true
                } else {
                    finishHeaderDrag(false)
                }
            }
            onTranslationChanged: {
                if (!active || !inFlight) return
                const dy = centroid.scenePosition.y - startSceneY
                dragOffsetSpring.snapTo(dy >= 0 ? dy : Theme.rubberBand(dy, 18, 0.35))
                lastVy = centroid.velocity.y
                lastTs = Date.now()
            }
            onGrabChanged: (transition, point) => {
                if (!inFlight) return
                if (transition === PointerDevice.UngrabExclusive) {
                    if (point.state === EventPoint.Released) {
                        const dy = point.scenePosition.y - startSceneY
                        dragOffsetSpring.snapTo(dy >= 0 ? dy : Theme.rubberBand(dy, 18, 0.35))
                        finishHeaderDrag(false)
                    } else {
                        finishHeaderDrag(true)
                    }
                } else if (transition === PointerDevice.CancelGrabExclusive) {
                    finishHeaderDrag(true)
                }
            }
        }
    }
}
