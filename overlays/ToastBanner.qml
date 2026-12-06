import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../components"
import "../singletons"

Layer {
    id: banner

    readonly property bool suppressed: ShellState.dnd || ShellState.locked || ShellState.shadeDragging || ShellState.shadeProgress > 0
    readonly property bool showing: expiry.running && !suppressed
    property var activeNotification: null
    property string senderName: ""
    property string headline: ""
    property string detail: ""
    property bool critical: false

    function show(notification): void {
        if (!notification || suppressed || notification.lastGeneration || notification.urgency === NotificationUrgency.Low) return
        activeNotification = notification
        senderName = notification.appName || "Notification"
        headline = notification.summary
        detail = notification.body
        critical = notification.urgency === NotificationUrgency.Critical
        dragSpring.snapTo(0)
        expiry.interval = critical ? 6500 : 4200
        expiry.restart()
    }

    function dismiss(): void {
        toastDrag.inFlight = false
        expiry.stop()
        dragSpring.snapTo(0)
        activeNotification = null
    }

    onShowingChanged: revealSpring.animateTo(showing ? 1 : 0, 0)

    onSuppressedChanged: {
        if (suppressed) {
            toastDrag.inFlight = false
            expiry.stop()
            dragSpring.snapTo(0)
            revealSpring.snapTo(0)
            activeNotification = null
            senderName = headline = detail = ""
        }
    }

    anchors.top: true
    margins.top: 38
    implicitWidth: Math.min(440, screen ? screen.width - 48 : 440)
    implicitHeight: card.implicitHeight + 16
    visible: !suppressed && revealSpring.value > 0.005
    mask: Region {
        width: banner.showing ? banner.implicitWidth : 0
        height: banner.showing ? card.height : 0
    }

    AndroidSpring {
        id: revealSpring
        stiffness: 500
        dampingRatio: 0.80
        minValue: 0
        maxValue: 1.05
    }
    AndroidSpring {
        id: dragSpring
        stiffness: 540
        dampingRatio: 0.78
        minValue: -120
        maxValue: 24
        epsilon: 0.5
        velocityEpsilon: 4
    }

    Timer { id: expiry }

    Rectangle {
        id: card
        width: parent.width
        implicitHeight: copy.implicitHeight + 32
        height: implicitHeight
        y: Math.round(-22 * (1 - revealSpring.value) + dragSpring.value)
        scale: 0.95 + 0.05 * revealSpring.value
        opacity: ShellState.clamp(revealSpring.value * 1.2) * Math.max(0.15, 1 + Math.min(0, dragSpring.value) / 72)
        radius: 24
        color: Theme.surfaceContainerHigh
        border.color: banner.critical ? Theme.error : Theme.outlineVariant
        border.width: 1
        Accessible.role: Accessible.AlertMessage
        Accessible.name: (banner.senderName ? banner.senderName + ": " : "") + banner.headline
        Accessible.description: banner.detail

        TapHandler {
            onTapped: {
                Haptics.uiTick()
                const n = banner.activeNotification
                banner.dismiss()
                if (n && n.actions && n.actions.length > 0) {
                    const def = n.actions.find(a => a.identifier === "default") ?? n.actions[0]
                    if (def) { def.invoke(); return }
                }
                ShellState.showShade()
            }
        }

        DragHandler {
            id: toastDrag
            target: null
            xAxis.enabled: false
            dragThreshold: 8
            property bool inFlight: false
            property real startSceneY: 0
            property real lastVy: 0
            property double lastTs: 0

            function finishDrag(cancelled: bool): void {
                if (!inFlight) return
                inFlight = false
                const vy = Date.now() - lastTs <= 140 ? lastVy : 0
                if (!cancelled && (dragSpring.value < -24 || vy < -380)) {
                    Haptics.uiTick()
                    banner.dismiss()
                } else {
                    dragSpring.animateTo(0, cancelled ? 0 : vy)
                }
            }

            onActiveChanged: {
                if (active) {
                    dragSpring.stop()
                    startSceneY = centroid.scenePressPosition.y
                    lastVy = 0
                    lastTs = 0
                    inFlight = true
                } else {
                    finishDrag(false)
                }
            }
            onTranslationChanged: {
                if (!active || !inFlight) return
                const dy = centroid.scenePosition.y - startSceneY
                dragSpring.snapTo(dy < 0 ? dy : Theme.rubberBand(dy, 18, 0.35))
                lastVy = centroid.velocity.y
                lastTs = Date.now()
            }
            onGrabChanged: (transition, point) => {
                if (!inFlight) return
                if (transition === PointerDevice.UngrabExclusive) {
                    if (point.state === EventPoint.Released) {
                        const dy = point.scenePosition.y - startSceneY
                        dragSpring.snapTo(dy < 0 ? dy : Theme.rubberBand(dy, 18, 0.35))
                        finishDrag(false)
                    } else {
                        finishDrag(true)
                    }
                } else if (transition === PointerDevice.CancelGrabExclusive) {
                    finishDrag(true)
                }
            }
        }

        Column {
            id: copy
            x: 20
            y: 16
            width: parent.width - 40
            spacing: 4

            M3Text {
                text: banner.senderName
                textFormat: Text.PlainText
                width: parent.width
                elide: Text.ElideRight
                font.pixelSize: Theme.sp(13)
                color: banner.critical ? Theme.error : Theme.primary
            }
            M3Text {
                text: banner.headline
                textFormat: Text.PlainText
                visible: text.length > 0
                width: parent.width
                elide: Text.ElideRight
                font.pixelSize: Theme.sp(17)
                font.weight: Font.Medium
            }
            M3Text {
                text: banner.detail
                textFormat: Text.PlainText
                visible: text.length > 0
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Theme.sp(14)
                color: Theme.fgSurfaceVariant
            }
        }
    }
}
