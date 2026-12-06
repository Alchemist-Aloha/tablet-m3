import QtQuick
import "../singletons"

// Real AOSP SpringForce physics driver synchronized to display vsync (120/165Hz).
// Implements: a = -stiffness * (x - target) - 2 * dampingRatio * sqrt(stiffness) * v
// with signed initial velocity handoff from touch flings and zero idle CPU cost.
QtObject {
    id: spring

    property real value: 0
    property real target: 0
    property real velocity: 0
    // Defaults match Material 3 Expressive Default Spatial (k=420, zeta=0.82)
    property real stiffness: 420
    property real dampingRatio: 0.82
    property real epsilon: 0.0015
    property real velocityEpsilon: 0.015
    property real minValue: -1e9
    property real maxValue: 1e9
    readonly property bool running: ticker.running

    signal finished()

    function snapTo(pos: real): void {
        ticker.running = false
        value = Math.max(minValue, Math.min(maxValue, pos))
        target = value
        velocity = 0
    }

    function animateTo(dest: real, initialVelocity: real): void {
        target = Math.max(minValue, Math.min(maxValue, dest))
        if (Theme.reduceMotion) {
            snapTo(target)
            finished()
            return
        }
        if (initialVelocity !== undefined && Number.isFinite(initialVelocity)) {
            velocity = initialVelocity
        }
        if (Math.abs(target - value) <= epsilon && Math.abs(velocity) <= velocityEpsilon) {
            snapTo(target)
            finished()
            return
        }
        ticker.running = true
    }

    function stop(): void {
        ticker.running = false
        velocity = 0
    }

    property var _ticker: FrameAnimation {
        id: ticker
        running: false
        onTriggered: {
            // Sub-step large frame deltas for unconditional numerical stability
            let dt = Math.min(0.05, Math.max(0.001, frameTime))
            const steps = dt > 0.012 ? 2 : 1
            const h = dt / steps
            const k = spring.stiffness
            const c = 2.0 * spring.dampingRatio * Math.sqrt(k)
            let x = spring.value
            let v = spring.velocity
            const tgt = spring.target

            for (let i = 0; i < steps; ++i) {
                // Semi-implicit Euler with midpoint correction
                const a1 = -k * (x - tgt) - c * v
                const vMid = v + 0.5 * h * a1
                const xMid = x + 0.5 * h * v
                const a2 = -k * (xMid - tgt) - c * vMid
                v += h * a2
                x += h * v
            }

            if (x < spring.minValue) { x = spring.minValue; if (v < 0) v = 0 }
            if (x > spring.maxValue) { x = spring.maxValue; if (v > 0) v = 0 }

            if (Math.abs(x - tgt) <= spring.epsilon && Math.abs(v) <= spring.velocityEpsilon) {
                spring.value = tgt
                spring.velocity = 0
                ticker.running = false
                spring.finished()
            } else {
                spring.value = x
                spring.velocity = v
            }
        }
    }
}
