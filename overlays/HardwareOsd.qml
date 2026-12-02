import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components"
import "../singletons"

Layer {
    id: osd

    property bool brightnessMode: false
    property bool observedBrightness: false
    property bool observedVolume: false
    readonly property bool muted: !brightnessMode && Compositor.muted
    readonly property real value: muted ? 0 : Math.max(0, brightnessMode ? Compositor.brightness : Compositor.volume)
    readonly property bool showing: expiry.running && !ShellState.locked

    function brieflyShow(forBrightness: bool): void {
        if (ShellState.locked) return
        brightnessMode = forBrightness
        expiry.restart()
    }

    onShowingChanged: revealSpring.animateTo(showing ? 1 : 0, 0)

    anchors.right: true
    margins.right: 20
    implicitWidth: 244
    implicitHeight: 96
    WlrLayershell.namespace: "tablet-m3-osd"
    visible: !ShellState.locked && revealSpring.value > 0.005
    // Interactive while visible so user can directly drag Volume/Brightness like Android OSD
    mask: Region {
        width: osd.showing ? osd.implicitWidth : 0
        height: osd.showing ? osd.implicitHeight : 0
    }

    AndroidSpring {
        id: revealSpring
        stiffness: 540
        dampingRatio: 0.84
        minValue: 0
        maxValue: 1.04
    }

    Timer {
        id: expiry
        interval: 1800
    }
    Timer {
        id: audioBaseline
        interval: 100
        onTriggered: osd.observedVolume = Compositor.audioReady
    }
    Connections {
        target: Compositor
        function onBrightnessChanged() {
            if (Compositor.brightness < 0) osd.observedBrightness = false
            else if (!osd.observedBrightness) osd.observedBrightness = true
            else osd.brieflyShow(true)
        }
        function onAudioReadyChanged() {
            osd.observedVolume = false
            if (Compositor.audioReady) audioBaseline.restart()
            else audioBaseline.stop()
        }
        function onVolumeChanged() {
            if (!Compositor.audioReady) return
            if (!osd.observedVolume) audioBaseline.restart()
            else osd.brieflyShow(false)
        }
        function onMutedChanged() { onVolumeChanged() }
    }
    Connections {
        target: ShellState
        function onLockedChanged() {
            if (ShellState.locked) {
                expiry.stop()
                revealSpring.snapTo(0)
            }
        }
    }
    Component.onCompleted: {
        observedBrightness = Compositor.brightness >= 0
        if (Compositor.audioReady) audioBaseline.start()
    }

    Rectangle {
        id: osdCard
        width: parent.width
        height: parent.height
        x: Math.round(24 * (1 - revealSpring.value))
        scale: 0.94 + 0.06 * revealSpring.value
        opacity: ShellState.clamp(revealSpring.value * 1.2)
        radius: 26
        color: Theme.surfaceContainerHigh
        border.color: Theme.outlineVariant
        border.width: 1

        Row {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 18
            spacing: 8

            Image {
                width: 20
                height: 20
                source: Quickshell.iconPath(osd.brightnessMode ? "display-brightness-symbolic"
                    : osd.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic", true)
                visible: status === Image.Ready
            }
            M3Text {
                width: parent.width - x - level.implicitWidth - 8
                text: osd.brightnessMode ? "Brightness" : "Volume"
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            M3Text {
                id: level
                text: osd.muted ? "Muted" : Math.round(osd.value * 100) + "%"
                font.pixelSize: 14
                color: Theme.fgSurfaceVariant
            }
        }

        // Touch-draggable slider track (just like stock Android volume/brightness OSD)
        Item {
            id: trackHit
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                leftMargin: 16
                rightMargin: 16
                bottomMargin: 10
            }
            height: 36

            property double lastBrightEmit: 0

            function applyAtX(px: real): void {
                const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)))
                expiry.restart()
                if (osd.brightnessMode) {
                    const now = Date.now()
                    if (now - lastBrightEmit >= 55) {
                        lastBrightEmit = now
                        Compositor.setBrightness(Math.max(0.01, ratio))
                    }
                } else {
                    Compositor.setVolume(ratio)
                }
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: 12
                radius: 6
                color: Theme.outlineVariant
                Rectangle {
                    width: Math.min(1, osd.value) * parent.width
                    height: parent.height
                    radius: parent.radius
                    color: Theme.primary
                }
            }

            MouseArea {
                anchors.fill: parent
                onPressed: mouse => trackHit.applyAtX(mouse.x)
                onPositionChanged: mouse => { if (pressed) trackHit.applyAtX(mouse.x) }
                onReleased: mouse => {
                    if (osd.brightnessMode) {
                        const ratio = Math.max(0.01, Math.min(1, mouse.x / Math.max(1, trackHit.width)))
                        Compositor.setBrightness(ratio)
                    }
                }
            }
        }
    }
}
