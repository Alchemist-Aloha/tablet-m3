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
    readonly property bool showing: (expiry.running || trackMouse.pressed) && !ShellState.locked

    function brieflyShow(forBrightness: bool): void {
        if (ShellState.locked) return
        brightnessMode = forBrightness
        expiry.restart()
    }

    onShowingChanged: revealSpring.animateTo(showing ? 1 : 0, 0)

    anchors.right: true
    margins.right: 12
    implicitWidth: 64
    implicitHeight: 244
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
        radius: width / 2
        color: Theme.surfaceContainerHigh
        border.color: Theme.outlineVariant
        border.width: 1

        // Icon on top (tap to toggle mute in volume mode)
        Item {
            id: iconHit
            anchors {
                top: parent.top
                topMargin: 6
                horizontalCenter: parent.horizontalCenter
            }
            width: 48
            height: 48
            Accessible.role: osd.brightnessMode ? Accessible.Graphic : Accessible.Button
            Accessible.name: osd.brightnessMode ? qsTr("Brightness") : (osd.muted ? qsTr("Unmute") : qsTr("Mute"))

            Rectangle {
                anchors.centerIn: parent
                width: 40
                height: 40
                radius: 20
                color: iconMouse.pressed && !osd.brightnessMode
                    ? Theme.scrimFor(0.18)
                    : (osd.muted ? Theme.primaryContainer : "transparent")
            }

            Image {
                anchors.centerIn: parent
                width: 22
                height: 22
                source: Quickshell.iconPath(osd.brightnessMode
                    ? "brightness-high-symbolic"
                    : (osd.muted || osd.value <= 0.001)
                        ? "audio-volume-muted-symbolic"
                        : osd.value < 0.34
                            ? "audio-volume-low-symbolic"
                            : osd.value < 0.67
                                ? "audio-volume-medium-symbolic"
                                : "audio-volume-high-symbolic", true)
                visible: status === Image.Ready
            }

            MouseArea {
                id: iconMouse
                anchors.fill: parent
                enabled: !osd.brightnessMode
                onClicked: {
                    Haptics.uiTick()
                    Compositor.toggleMute()
                    expiry.restart()
                }
            }
        }

        // Touch-draggable vertical slider track (like stock Android edge volume/brightness OSD)
        Item {
            id: trackHit
            anchors {
                top: iconHit.bottom
                topMargin: 6
                bottom: level.top
                bottomMargin: 10
                left: parent.left
                right: parent.right
            }
            Accessible.role: Accessible.Slider
            Accessible.name: osd.brightnessMode ? qsTr("Brightness") : qsTr("Volume")
            Accessible.description: (osd.muted ? "0%" : Math.round(osd.value * 100) + "%")

            property double lastBrightEmit: 0

            function applyAtY(py: real): void {
                const ratio = Math.max(0, Math.min(1, 1 - py / Math.max(1, height)))
                expiry.restart()
                if (osd.brightnessMode) {
                    const now = Date.now()
                    if (now - lastBrightEmit >= 55) {
                        lastBrightEmit = now
                        Compositor.setBrightness(Math.max(0.01, ratio))
                    }
                } else {
                    if (Compositor.muted && ratio > 0) Compositor.toggleMute()
                    Compositor.setVolume(ratio)
                }
            }

            Rectangle {
                id: trackBg
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    horizontalCenter: parent.horizontalCenter
                }
                width: 14
                radius: width / 2
                color: Theme.outlineVariant

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: osd.value <= 0 ? 0 : Math.max(parent.width, Math.min(1, osd.value) * parent.height)
                    radius: parent.radius
                    color: Theme.primary

                    Behavior on height {
                        enabled: !trackMouse.pressed
                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                    }
                }
            }

            MouseArea {
                id: trackMouse
                anchors.fill: parent
                onPressed: mouse => trackHit.applyAtY(mouse.y)
                onPositionChanged: mouse => { if (pressed) trackHit.applyAtY(mouse.y) }
                onReleased: mouse => {
                    expiry.restart()
                    if (osd.brightnessMode) {
                        const ratio = Math.max(0.01, Math.min(1, 1 - mouse.y / Math.max(1, trackHit.height)))
                        Compositor.setBrightness(ratio)
                    }
                }
            }
        }

        // Level number below the bar
        M3Text {
            id: level
            anchors {
                bottom: parent.bottom
                bottomMargin: 14
                left: parent.left
                right: parent.right
                leftMargin: 4
                rightMargin: 4
            }
            horizontalAlignment: Text.AlignHCenter
            text: osd.muted ? "0%" : Math.round(osd.value * 100) + "%"
            font.pixelSize: 13
            font.weight: Font.Medium
            color: osd.muted ? Theme.fgSurfaceVariant : Theme.fgSurface
        }
    }
}
