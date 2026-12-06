import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import "../components"
import "../singletons"

Scope {
    id: root
    required property var state
    property int reloadRevision: 0
    readonly property bool secure: {
        reloadRevision
        return state.locked && lock.secure
    }

    readonly property var player: {
        const players = Mpris.players.values;
        let fallback = null;
        for (let i = 0; i < players.length; ++i) {
            const p = players[i];
            if (p.isPlaying) return p;
            if (!fallback || (!fallback.canControl && p.canControl)) fallback = p;
        }
        return fallback;
    }

    readonly property var previewNotifications: {
        if (!state.lockNotifications || state.dnd || !state.notificationServer) return [];
        const vals = state.notificationServer.trackedNotifications.values;
        const out = [];
        for (let i = 0; i < Math.min(vals.length, 3); ++i) out.push(vals[i]);
        return out;
    }

    function unlock(): void {
        Haptics.uiTick()
        root.state.locked = false
    }

    Connections {
        target: Quickshell
        function onReloadCompleted() { ++root.reloadRevision }
    }

    SystemClock {
        id: clock
        enabled: root.state.locked
        precision: SystemClock.Minutes
    }

    WlSessionLock {
        id: lock
        locked: root.state.locked

        WlSessionLockSurface {
            id: lockSurface
            color: Theme.surface

            FocusScope {
                id: canvas
                anchors.fill: parent
                focus: true
                property real swipeY: 0

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.unlock()
                        event.accepted = true
                    }
                }

                Image {
                    anchors.fill: parent
                    source: root.state.wallpaper.startsWith("/") ? "file://" + root.state.wallpaper.split("/").map(encodeURIComponent).join("/") : ""
                    sourceSize.width: Math.round(lockSurface.width * (lockSurface.screen?.devicePixelRatio ?? 1))
                    sourceSize.height: Math.round(lockSurface.height * (lockSurface.screen?.devicePixelRatio ?? 1))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    visible: status === Image.Ready
                }
                Rectangle {
                    anchors.fill: parent
                    color: Theme.scrimFor(0.54 * Math.max(0.15, 1 + Math.min(0, canvas.swipeY) / 240))
                }

                // Swipe up anywhere on the lock screen to unlock (Android Swipe lock)
                DragHandler {
                    id: swipeUnlock
                    target: null
                    xAxis.enabled: false
                    dragThreshold: 12
                    property bool inFlight: false
                    property real startSceneY: 0
                    property real lastVy: 0
                    property double lastTs: 0

                    function finishUnlockDrag(cancelled: bool): void {
                        if (!inFlight) return
                        inFlight = false
                        const vy = Date.now() - lastTs <= 140 ? lastVy : 0
                        const dy = canvas.swipeY
                        canvas.swipeY = 0
                        if (!cancelled && (dy <= -90 || (dy <= -28 && vy < -450))) {
                            root.unlock()
                        }
                    }

                    onActiveChanged: {
                        if (active) {
                            startSceneY = centroid.scenePressPosition.y
                            lastVy = 0
                            lastTs = 0
                            inFlight = true
                        } else {
                            finishUnlockDrag(false)
                        }
                    }
                    onTranslationChanged: {
                        if (!active || !inFlight) return
                        canvas.swipeY = Math.min(0, centroid.scenePosition.y - startSceneY)
                        lastVy = centroid.velocity.y
                        lastTs = Date.now()
                    }
                    onGrabChanged: (transition, point) => {
                        if (!inFlight) return
                        if (transition === PointerDevice.UngrabExclusive) {
                            if (point.state === EventPoint.Released) {
                                canvas.swipeY = Math.min(0, point.scenePosition.y - startSceneY)
                                finishUnlockDrag(false)
                            } else {
                                finishUnlockDrag(true)
                            }
                        } else if (transition === PointerDevice.CancelGrabExclusive) {
                            finishUnlockDrag(true)
                        }
                    }
                }

                Behavior on swipeY {
                    enabled: !swipeUnlock.active
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                Column {
                    id: content
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: canvas.swipeY * 0.6
                    opacity: Math.max(0.2, 1 + Math.min(0, canvas.swipeY) / 240)
                    width: Math.min(760, parent.width - 48)
                    spacing: 24

                    Column {
                        width: parent.width
                        spacing: 4
                        M3Text {
                            width: parent.width
                            text: Qt.formatTime(clock.date, "H:mm")
                            horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: 92
                            color: Theme.fgSurface
                        }
                        M3Text {
                            width: parent.width
                            text: Qt.formatDate(clock.date, "dddd, MMMM d")
                            horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: 18
                            color: Theme.fgSurface
                        }
                    }

                    // Media playback & notification previews (side-by-side in landscape, stacked in portrait)
                    GridLayout {
                        visible: !!root.player || root.previewNotifications.length > 0
                        width: parent.width
                        columns: lockSurface.width > lockSurface.height ? 2 : 1
                        columnSpacing: 12
                        rowSpacing: 12

                        Rectangle {
                            visible: !!root.player
                            Layout.fillWidth: true
                            Layout.preferredHeight: lockMediaCol.implicitHeight + 24
                            radius: 24
                            color: Theme.surfaceContainer

                            ColumnLayout {
                                id: lockMediaCol
                                anchors { fill: parent; margins: 12 }
                                spacing: 4

                                M3Text {
                                    Layout.fillWidth: true
                                    text: root.player ? (root.player.trackTitle || root.player.identity || "Now playing") : ""
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                M3Text {
                                    Layout.fillWidth: true
                                    visible: !!text
                                    text: root.player ? (root.player.trackArtist || "") : ""
                                    color: Theme.fgSurfaceVariant
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    spacing: 6
                                    M3Button {
                                        Layout.fillWidth: true
                                        text: "Prev"
                                        enabled: !!root.player && root.player.canGoPrevious
                                        onClicked: { Haptics.uiTick(); root.player.previous(); }
                                    }
                                    M3Button {
                                        Layout.fillWidth: true
                                        filled: true
                                        text: root.player && root.player.isPlaying ? "Pause" : "Play"
                                        enabled: !!root.player && root.player.canTogglePlaying
                                        onClicked: { Haptics.uiTick(); root.player.togglePlaying(); }
                                    }
                                    M3Button {
                                        Layout.fillWidth: true
                                        text: "Next"
                                        enabled: !!root.player && root.player.canGoNext
                                        onClicked: { Haptics.uiTick(); root.player.next(); }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            visible: root.previewNotifications.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.previewNotifications
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: lockNotifCol.implicitHeight + 16
                                    radius: 18
                                    color: Theme.surfaceContainer

                                    ColumnLayout {
                                        id: lockNotifCol
                                        anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 8; bottomMargin: 8 }
                                        spacing: 2
                                        M3Text {
                                            Layout.fillWidth: true
                                            text: modelData.appName || "Notification"
                                            color: Theme.primary
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }
                                        M3Text {
                                            Layout.fillWidth: true
                                            text: modelData.summary || "New notification"
                                            font.pixelSize: 14
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom swipe-up / tap-to-unlock pill
                Column {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 }
                    spacing: 10
                    opacity: Math.max(0.2, 1 + Math.min(0, canvas.swipeY) / 180)

                    M3Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        filled: true
                        height: 50
                        leftPadding: 28
                        rightPadding: 28
                        text: qsTr("Swipe up or tap to unlock")
                        onClicked: root.unlock()
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 120
                        height: 4
                        radius: 2
                        color: Theme.fgSurface
                        opacity: 0.75
                    }
                }
            }
        }
    }
}
