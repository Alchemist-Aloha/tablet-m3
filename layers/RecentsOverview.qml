import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Templates as T
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../components"
import "../singletons"

Layer {
    id: overview

    readonly property real progress: ShellState.clamp(ShellState.recentsProgress)
    readonly property real spatialProgress: ShellState.recentsProgress
    readonly property real overviewVis: Math.max(progress, ShellState.clamp(ShellState.appSwipePeek))
    readonly property real overviewSpatial: Math.max(spatialProgress, ShellState.appSwipePeek)
    readonly property real dragZoomFactor: ShellState.appSwipeVisible ? ShellState.clamp((1 - ShellState.appSwipeScale) / 0.36) : 0
    // Surface is on WlrLayer.Top, which Hyprland already anchors flush below StatusBar (y=27).
    readonly property real frameTop: 0
    readonly property real navBottom: 20
    property var splitAnchor: null
    property var pendingFocusToplevel: null

    function localUrl(path): string {
        if (!path || !path.startsWith("/")) return "";
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function applyCenterOnToplevel(target): bool {
        const windows = ToplevelManager.toplevels.values;
        if (!windows || windows.length === 0) return false;
        let index = -1;
        if (target) {
            for (let i = 0; i < windows.length; i++) {
                if (windows[i] === target) {
                    index = i;
                    break;
                }
            }
        }
        if (index < 0) index = 0;
        cards.currentIndex = index;
        if (cards.width > 0) {
            cards.forceLayout();
            cards.positionViewAtIndex(index, ListView.Center);
            return true;
        }
        return false;
    }

    function centerOnToplevel(target): void {
        const resolved = target || ShellState.appSwipeToplevel || ShellState.recentsTargetToplevel || Compositor.currentActiveToplevel();
        pendingFocusToplevel = resolved;
        applyCenterOnToplevel(resolved);
        Qt.callLater(() => {
            if (overview.visible && overview.pendingFocusToplevel === resolved && !cards.dragging && !cards.flicking) {
                overview.applyCenterOnToplevel(resolved);
            }
        });
    }

    anchors { top: true; right: true; bottom: true; left: true }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "tablet-m3-recents"
    WlrLayershell.keyboardFocus: visible && ShellState.recentsOpen && !ShellState.appSwipeActive ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    visible: !ShellState.locked && (progress > 0.002 || ShellState.appSwipeVisible)
    mask: Region {
        y: overview.frameTop
        width: ShellState.recentsOpen && !ShellState.appSwipeActive ? canvas.width : 0
        height: Math.max(0, canvas.height - overview.frameTop - overview.navBottom)
    }

    function closeAllWindows(): void {
        const list = ToplevelManager.toplevels.values;
        const copy = [];
        for (let i = 0; i < list.length; ++i) copy.push(list[i]);
        splitAnchor = null;
        Haptics.heavy();
        for (const win of copy) win.close();
        ShellState.closePanels();
    }

    Connections {
        target: ShellState
        function onAppSwipeVisibleChanged() {
            if (ShellState.appSwipeVisible) {
                overview.centerOnToplevel(ShellState.appSwipeToplevel || Compositor.currentActiveToplevel());
            }
        }
        function onRecentsOpenChanged() {
            if (ShellState.recentsOpen) {
                overview.centerOnToplevel(ShellState.appSwipeToplevel || ShellState.recentsTargetToplevel || Compositor.currentActiveToplevel());
            } else {
                ShellState.recentsTargetToplevel = null;
            }
        }
    }

    onVisibleChanged: {
        if (!visible) {
            splitAnchor = null;
            pendingFocusToplevel = null;
            return;
        }
        splitAnchor = null;
        centerOnToplevel(ShellState.appSwipeToplevel || ShellState.recentsTargetToplevel || Compositor.currentActiveToplevel());
    }

    FocusScope {
        id: canvas
        anchors.fill: parent

        Shortcut {
            enabled: overview.visible && ShellState.recentsOpen && !ShellState.appSwipeActive
            sequence: "Escape"
            onActivated: {
                if (overview.splitAnchor) overview.splitAnchor = null;
                else ShellState.closePanels();
            }
        }

        // Wallpaper backdrop during interactive app swipe-up zoom (covers static full-screen app
        // underneath and fades out during settling_home to reveal real DesktopHome zooming in)
        Item {
            id: swipeWallpaperLayer
            anchors.fill: parent
            visible: ShellState.appSwipeVisible && ShellState.appSwipeBackdrop > 0.005
            opacity: ShellState.appSwipeBackdrop
            clip: true

            Image {
                anchors.fill: parent
                scale: 1.04 - 0.04 * overview.dragZoomFactor
                source: "../components/HomeBackdrop.svg"
                sourceSize.width: 960
                sourceSize.height: 960
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: swipeCustomWallpaper.status !== Image.Ready
            }
            Image {
                id: swipeCustomWallpaper
                anchors.fill: parent
                scale: 1.04 - 0.04 * overview.dragZoomFactor
                source: ShellState.wallpaper.length ? overview.localUrl(ShellState.wallpaper) : ""
                sourceSize.width: 960
                sourceSize.height: 960
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
            }
        }

        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: overview.frameTop }
            color: Theme.scrimFor(Math.max(0.78 * overview.overviewVis, 0.42 * overview.dragZoomFactor * ShellState.appSwipeBackdrop))
            TapHandler {
                enabled: ShellState.recentsOpen && !ShellState.appSwipeActive
                onTapped: ShellState.closePanels()
            }
        }

        Item {
            id: frame
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                topMargin: overview.frameTop
                bottomMargin: overview.navBottom
            }
            y: ShellState.reduceMotion ? 0 : 28 * (1 - overview.overviewSpatial)
            scale: ShellState.reduceMotion ? 1.0 : 0.90 + 0.10 * overview.overviewSpatial
            opacity: overview.overviewVis
            visible: overview.overviewVis > 0.005
            enabled: ShellState.recentsOpen && !ShellState.appSwipeActive && overview.progress > 0.7
            onEnabledChanged: {
                if (enabled) {
                    if (cards.count > 0)
                        cards.forceActiveFocus();
                    else
                        done.forceActiveFocus();
                }
            }

            RowLayout {
                id: toolbar
                anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 12; leftMargin: 24; rightMargin: 24 }
                height: 52
                spacing: 8

                M3Text {
                    text: overview.splitAnchor ? qsTr("Select second window for split") : qsTr("Recent apps")
                    font.pixelSize: Theme.sp(overview.splitAnchor ? 22 : 26)
                    font.weight: Font.Medium
                }

                Rectangle {
                    visible: !overview.splitAnchor && cards.count > 0
                    implicitWidth: countLabel.implicitWidth + 18
                    implicitHeight: 26
                    radius: 13
                    color: Theme.surfaceContainerHigh

                    M3Text {
                        id: countLabel
                        anchors.centerIn: parent
                        text: qsTr("%1 open").arg(cards.count)
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.fgSurfaceVariant
                    }
                }

                Item { Layout.fillWidth: true }

                M3Button {
                    visible: !!overview.splitAnchor
                    text: qsTr("Cancel split")
                    onClicked: {
                        Haptics.uiTick();
                        overview.splitAnchor = null;
                    }
                }

                M3Button {
                    visible: !overview.splitAnchor && cards.count > 0
                    text: qsTr("Clear all")
                    onClicked: overview.closeAllWindows()
                }

                M3Button {
                    id: done
                    filled: true
                    text: qsTr("Done")
                    onClicked: {
                        Haptics.uiTick();
                        ShellState.closePanels();
                    }
                }
            }

            ListView {
                id: cards
                anchors {
                    top: toolbar.bottom
                    bottom: footer.top
                    left: parent.left
                    right: parent.right
                    topMargin: 12
                    bottomMargin: 10
                }
                readonly property real cardWidth: Math.min(620, width * 0.72)
                readonly property real cardHeight: Math.min(height - 16, cardWidth * 0.88)
                readonly property real gutter: (width - cardWidth) / 2
                property bool focusedLiveReady: false
                readonly property bool canPromoteLive: overview.visible && ShellState.recentsOpen
                    && !ShellState.appSwipeVisible && !moving && !dragging && count > 0

                function scheduleFocusedLive(): void {
                    focusedLiveReady = false;
                    if (canPromoteLive) focusedLiveTimer.restart();
                    else focusedLiveTimer.stop();
                }

                onCanPromoteLiveChanged: scheduleFocusedLive()
                onCurrentIndexChanged: scheduleFocusedLive()

                Timer {
                    id: focusedLiveTimer
                    interval: 650
                    onTriggered: {
                        if (cards.canPromoteLive) cards.focusedLiveReady = true;
                    }
                }

                visible: count > 0
                clip: true
                model: ToplevelManager.toplevels
                onDraggingChanged: if (dragging) overview.pendingFocusToplevel = null
                onWidthChanged: {
                    if (count > 0) {
                        Qt.callLater(() => {
                            if (cards.count <= 0) return;
                            if (overview.pendingFocusToplevel && !cards.dragging && !cards.flicking) {
                                overview.applyCenterOnToplevel(overview.pendingFocusToplevel);
                            } else if (cards.currentIndex >= 0) {
                                cards.positionViewAtIndex(cards.currentIndex, ListView.Center);
                            }
                        });
                    }
                }
                onCountChanged: {
                    if (count > 0 && overview.pendingFocusToplevel && !cards.dragging && !cards.flicking) {
                        Qt.callLater(() => {
                            if (overview.pendingFocusToplevel && !cards.dragging && !cards.flicking)
                                overview.applyCenterOnToplevel(overview.pendingFocusToplevel);
                        });
                    }
                }
                orientation: ListView.Horizontal
                spacing: 18
                cacheBuffer: Math.round(cardWidth * 0.7)
                leftMargin: gutter
                rightMargin: gutter
                boundsBehavior: Flickable.DragOverBounds
                snapMode: ListView.SnapToItem
                preferredHighlightBegin: gutter
                preferredHighlightEnd: width - gutter
                highlightRangeMode: ListView.StrictlyEnforceRange
                keyNavigationEnabled: true
                activeFocusOnTab: count > 0
                Accessible.name: qsTr("Open windows")
                Accessible.description: qsTr("Swipe horizontally to browse, swipe up on a card to close, or tap to switch.")

                Keys.onPressed: event => {
                    if (!currentItem)
                        return;
                    if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
                        currentItem.activateWindow();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Delete) {
                        Haptics.heavy();
                        currentItem.modelData.close();
                        event.accepted = true;
                    }
                }

                component HeaderIconBtn: T.Button {
                    id: hbtn
                    property string svgPath: ""
                    property bool active: false
                    implicitWidth: 44
                    implicitHeight: 44
                    focusPolicy: Qt.TabFocus

                    background: Rectangle {
                        anchors.centerIn: parent
                        width: 38
                        height: 38
                        radius: 19
                        color: hbtn.active ? Theme.primaryContainer
                             : hbtn.down ? Theme.primaryContainer
                             : Theme.surfaceContainerHigh
                        border.width: hbtn.visualFocus ? 2 : 0
                        border.color: Theme.primary
                    }
                    contentItem: Item {
                        Shape {
                            anchors.centerIn: parent
                            width: 16; height: 16
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: hbtn.active || hbtn.down ? Theme.fgPrimaryContainer : Theme.fgSurface
                                strokeWidth: 1.8
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg { path: hbtn.svgPath }
                            }
                        }
                    }
                }

                delegate: Item {
                    id: card
                    required property Toplevel modelData
                    required property int index
                    readonly property var entry: DesktopEntries.byId(modelData.appId)
                    readonly property string appName: entry ? entry.name : modelData.appId
                    readonly property string iconName: entry ? entry.icon : modelData.appId
                    readonly property string windowTitle: modelData.title || appName || qsTr("Untitled window")
                    readonly property bool isSplitSelected: overview.splitAnchor === modelData
                    readonly property bool isSwipeGhost: ShellState.appSwipeVisible && ShellState.appSwipeToplevel === modelData
                    readonly property bool inViewport: overview.visible && (ShellState.recentsOpen || ShellState.appSwipePeek > 0.05) && overview.overviewVis > 0.08
                        && x + width > cards.contentX - 40 && x < cards.contentX + cards.width + 40
                    readonly property real centerOffset: {
                        const viewCenter = cards.contentX + cards.width / 2;
                        const itemCenter = x + width / 2;
                        return Math.min(1, Math.abs(itemCenter - viewCenter) / Math.max(1, cards.cardWidth));
                    }

                    property bool dismissing: false

                    width: cards.cardWidth
                    height: cards.height

                    AndroidSpring {
                        id: cardYSpring
                        stiffness: 540
                        dampingRatio: 0.76
                        epsilon: 0.5
                        velocityEpsilon: 4
                    }

                    function activateWindow(): void {
                        if (overview.splitAnchor) {
                            if (overview.splitAnchor === modelData) {
                                Haptics.uiTick();
                                overview.splitAnchor = null;
                                return;
                            }
                            Haptics.heavy();
                            const first = overview.splitAnchor;
                            overview.splitAnchor = null;
                            Compositor.splitPairToplevels(first, modelData);
                            return;
                        }
                        Haptics.uiTick();
                        ShellState.closePanels();
                        Compositor.activateToplevel(modelData);
                    }

                    function dismissWindow(releaseVy = -900): void {
                        if (dismissing) return;
                        if (overview.splitAnchor === modelData) overview.splitAnchor = null;
                        dismissing = true;
                        Haptics.heavy();
                        cardYSpring.stiffness = 320;
                        cardYSpring.dampingRatio = 1.0;
                        cardYSpring.animateTo(-card.height, Math.min(-750, releaseVy));
                        dismissFinishTimer.restart();
                    }

                    Timer {
                        id: dismissFinishTimer
                        interval: 190
                        onTriggered: card.modelData.close()
                    }

                    Rectangle {
                        id: cardSurface
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: cardYSpring.value
                        width: parent.width
                        height: cards.cardHeight
                        scale: 1.0 - 0.06 * card.centerOffset
                        opacity: card.isSwipeGhost ? 0
                            : (1.0 - 0.22 * card.centerOffset) * Math.max(0.1, 1.0 - Math.max(0, -cardYSpring.value) / (height * 0.65))
                        radius: 28
                        color: Theme.surfaceContainer
                        border.width: card.isSplitSelected ? 3 : (card.ListView.isCurrentItem ? 2 : 1)
                        border.color: card.isSplitSelected ? Theme.primary
                                    : (card.ListView.isCurrentItem ? Theme.primary : Theme.outlineVariant)

                        DragHandler {
                            id: swipeClose
                            target: null
                            xAxis.enabled: false
                            dragThreshold: 14
                            enabled: !card.dismissing && !overview.splitAnchor
                            property bool inFlight: false
                            property bool crossedThreshold: false
                            property real startSceneY: 0
                            property real lastVy: 0
                            property double lastTs: 0

                            function finishCardDrag(cancelled: bool): void {
                                if (!inFlight) return;
                                inFlight = false;
                                const vy = Date.now() - lastTs <= 140 ? lastVy : 0;
                                if (!cancelled && (cardYSpring.value <= -96 || (cardYSpring.value <= -32 && vy < -550))) {
                                    card.dismissWindow(vy);
                                } else if (!card.dismissing) {
                                    cardYSpring.animateTo(0, cancelled ? 0 : vy);
                                }
                            }

                            onActiveChanged: {
                                if (active) {
                                    cardYSpring.stop();
                                    cardYSpring.stiffness = 540;
                                    cardYSpring.dampingRatio = 0.76;
                                    startSceneY = centroid.scenePressPosition.y;
                                    crossedThreshold = false;
                                    lastVy = 0;
                                    lastTs = 0;
                                    inFlight = true;
                                } else {
                                    finishCardDrag(false);
                                }
                            }
                            onTranslationChanged: {
                                if (!active || !inFlight) return;
                                const ty = centroid.scenePosition.y - startSceneY;
                                // AOSP rubber-band resistance on downward pull, 1:1 tracking upward
                                cardYSpring.snapTo(ty < 0 ? ty : Theme.rubberBand(ty, 44, 0.45));
                                lastVy = centroid.velocity.y;
                                lastTs = Date.now();
                                if (!crossedThreshold && cardYSpring.value <= -96) {
                                    crossedThreshold = true;
                                    Haptics.uiTick();
                                } else if (crossedThreshold && cardYSpring.value > -80) {
                                    crossedThreshold = false;
                                }
                            }
                            onGrabChanged: (transition, point) => {
                                if (!inFlight) return;
                                if (transition === PointerDevice.UngrabExclusive) {
                                    if (point.state === EventPoint.Released) {
                                        const ty = point.scenePosition.y - startSceneY;
                                        cardYSpring.snapTo(ty < 0 ? ty : Theme.rubberBand(ty, 44, 0.45));
                                        finishCardDrag(false);
                                    } else {
                                        finishCardDrag(true);
                                    }
                                } else if (transition === PointerDevice.CancelGrabExclusive) {
                                    finishCardDrag(true);
                                }
                            }
                        }

                        RowLayout {
                            id: cardHeader
                            anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 10; leftMargin: 16; rightMargin: 10 }
                            height: 44
                            spacing: 8

                            IconImage {
                                implicitSize: 28
                                asynchronous: true
                                source: card.iconName.startsWith("/") ? "file://" + card.iconName.split("/").map(encodeURIComponent).join("/")
                                      : Quickshell.iconPath(card.iconName, true) || Qt.resolvedUrl("../components/GenericApp.svg")
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                M3Text {
                                    Layout.fillWidth: true
                                    text: card.windowTitle
                                    textFormat: Text.PlainText
                                    font.pixelSize: Theme.sp(15)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                M3Text {
                                    Layout.fillWidth: true
                                    visible: !!card.appName && card.appName !== card.windowTitle
                                    text: card.appName
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                    color: Theme.fgSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }

                            // Split-screen pairing button
                            HeaderIconBtn {
                                visible: cards.count >= 2
                                active: card.isSplitSelected
                                Accessible.name: qsTr("Split screen %1").arg(card.windowTitle)
                                svgPath: "M 2 3 L 14 3 L 14 13 L 2 13 Z M 8 3 L 8 13"
                                onClicked: {
                                    if (overview.splitAnchor && overview.splitAnchor !== card.modelData) {
                                        card.activateWindow();
                                    } else {
                                        Haptics.uiTick();
                                        overview.splitAnchor = card.isSplitSelected ? null : card.modelData;
                                    }
                                }
                            }

                            // Freeform / Float toggle button
                            HeaderIconBtn {
                                Accessible.name: qsTr("Toggle freeform floating for %1").arg(card.windowTitle)
                                svgPath: "M 3 5 L 11 5 L 11 13 L 3 13 Z M 6 3 L 13 3 L 13 10"
                                onClicked: {
                                    Haptics.uiTick();
                                    Compositor.toggleFloatToplevel(card.modelData);
                                    ShellState.closePanels();
                                    card.modelData.activate();
                                }
                            }

                            // Close window button
                            HeaderIconBtn {
                                Accessible.name: qsTr("Close %1").arg(card.windowTitle)
                                svgPath: "M 3 3 L 13 13 M 13 3 L 3 13"
                                onClicked: card.dismissWindow()
                            }
                        }

                        T.Button {
                            id: openWindow
                            anchors {
                                top: cardHeader.bottom
                                bottom: parent.bottom
                                left: parent.left
                                right: parent.right
                                topMargin: 8
                                bottomMargin: 12
                                leftMargin: 12
                                rightMargin: 12
                            }
                            padding: 2
                            text: qsTr("Open %1").arg(card.windowTitle)
                            onClicked: card.activateWindow()

                            background: Rectangle {
                                radius: 18
                                color: openWindow.down ? Theme.surfaceContainerHigh : Theme.surface
                                border.width: openWindow.visualFocus ? 2 : 0
                                border.color: Theme.primary
                            }

                            contentItem: Item {
                                clip: true

                                Loader {
                                    id: preview
                                    anchors.centerIn: parent
                                    active: card.inViewport
                                    sourceComponent: ScreencopyView {
                                        id: cardCapture
                                        captureSource: card.modelData
                                        // Static one-shot thumbnail by default; promote ONLY the focused centered card
                                        // to live after resting on it for 650ms (drops back to static immediately on scroll/close).
                                        live: cards.focusedLiveReady && card.ListView.isCurrentItem
                                            && !card.dismissing && !swipeClose.inFlight
                                        paintCursor: false
                                        constraintSize: Qt.size(preview.parent.width, preview.parent.height)
                                        property int snapTries: 0

                                        Timer {
                                            id: cardSnapTimer
                                            interval: 24
                                            repeat: true
                                            running: !cardCapture.live && !cardCapture.hasContent && !!cardCapture.captureSource
                                            onTriggered: {
                                                if (!cardCapture.captureSource || cardCapture.hasContent || cardCapture.live || cardCapture.snapTries >= 6) {
                                                    stop();
                                                    return;
                                                }
                                                cardCapture.snapTries += 1;
                                                cardCapture.captureFrame();
                                            }
                                        }

                                        onCaptureSourceChanged: {
                                            snapTries = 0;
                                            if (captureSource && !live) cardSnapTimer.restart();
                                        }
                                        onHasContentChanged: if (hasContent) cardSnapTimer.stop()
                                    }
                                }

                                Column {
                                    width: Math.max(0, parent.width - 32)
                                    anchors.centerIn: parent
                                    spacing: 12
                                    visible: !preview.item || !preview.item.hasContent

                                    IconImage {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        implicitSize: 48
                                        asynchronous: true
                                        source: card.iconName.startsWith("/") ? "file://" + card.iconName.split("/").map(encodeURIComponent).join("/")
                                              : Quickshell.iconPath(card.iconName, true) || Qt.resolvedUrl("../components/GenericApp.svg")
                                    }

                                    M3Text {
                                        width: parent.width
                                        text: qsTr("Loading preview…")
                                        color: Theme.fgSurfaceVariant
                                        font.pixelSize: Theme.sp(14)
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Column {
                id: footer
                anchors { bottom: parent.bottom; bottomMargin: 12; horizontalCenter: parent.horizontalCenter }
                spacing: 6
                visible: cards.count > 0

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    visible: cards.count > 1

                    Repeater {
                        model: cards.count
                        delegate: Rectangle {
                            required property int index
                            readonly property bool current: index === cards.currentIndex
                            width: current ? 22 : 7
                            height: 7
                            radius: 3.5
                            color: current ? Theme.primary : Theme.fgSurfaceVariant
                            opacity: current ? 1.0 : 0.45
                            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                    }
                }

                M3Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: overview.splitAnchor ? qsTr("Tap another window to pair side-by-side")
                        : qsTr("Swipe up to close · Tap split icon to tile two apps")
                    color: Theme.fgSurfaceVariant
                    opacity: 0.78
                    font.pixelSize: 12
                }
            }

            Column {
                visible: cards.count === 0
                anchors.centerIn: parent
                width: Math.min(parent.width - 32, 320)
                spacing: 12

                M3Text {
                    width: parent.width
                    text: qsTr("No recent apps")
                    font.pixelSize: 24
                    horizontalAlignment: Text.AlignHCenter
                }

                M3Text {
                    width: parent.width
                    text: qsTr("Open an app to switch to it here.")
                    color: Theme.fgSurfaceVariant
                    font.pixelSize: 14
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }

                M3Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Go Home")
                    filled: true
                    onClicked: {
                        Haptics.uiTick();
                        Compositor.goHome();
                    }
                }
            }
        }

        // Live finger-tracked zooming app window (shared between Home swipe-up & Multitask peek)
        Item {
            id: liveAppCard
            readonly property var activeTl: ShellState.appSwipeToplevel
            readonly property var appEntry: activeTl ? DesktopEntries.byId(activeTl.appId) : null
            readonly property string appName: appEntry ? appEntry.name : (activeTl ? (activeTl.title || activeTl.appId) : "")
            readonly property string iconName: appEntry ? appEntry.icon : (activeTl ? activeTl.appId : "")
            readonly property real cardRadius: Math.min(28, Math.max(0, (1 - ShellState.appSwipeScale) * 95))

            visible: ShellState.appSwipeVisible && !!activeTl && ShellState.appSwipeAlpha > 0.005
            width: canvas.width
            height: canvas.height
            x: Math.round(ShellState.appSwipeX)
            y: Math.round(ShellState.appSwipeY)
            scale: ShellState.appSwipeScale
            transformOrigin: Item.Center
            opacity: ShellState.appSwipeAlpha

            // Subtle elevation halo as window lifts off screen edges
            Rectangle {
                anchors { fill: parent; margins: -6 }
                visible: liveAppCard.cardRadius > 2
                radius: liveAppCard.cardRadius + 6
                color: Theme.scrimFor(0.32 * Math.min(1, liveAppCard.cardRadius / 24))
            }

            Rectangle {
                id: liveCardFrame
                anchors.fill: parent
                radius: liveAppCard.cardRadius
                color: Theme.surfaceContainer
                border.width: liveAppCard.cardRadius > 2 ? 2 : 0
                border.color: ShellState.appSwipePeek > 0.45 ? Theme.primary : Theme.outlineVariant
                clip: true

                Item {
                    id: livePreviewBox
                    anchors { fill: parent; margins: liveAppCard.cardRadius > 2 ? 2 : 0 }
                    clip: true

                    // Pre-allocated one-shot snapshot view: captures 1 single GPU frame at drag start
                    // and transforms that cached texture at 120fps with zero continuous screencopy overhead.
                    ScreencopyView {
                        id: swipeSnapshot
                        anchors.centerIn: parent
                        captureSource: liveAppCard.visible ? liveAppCard.activeTl : null
                        live: false
                        paintCursor: false
                        constraintSize: Qt.size(livePreviewBox.width, livePreviewBox.height)
                        property int snapTries: 0

                        Timer {
                            id: swipeSnapTimer
                            interval: 16
                            repeat: true
                            running: !swipeSnapshot.hasContent && !!swipeSnapshot.captureSource
                            onTriggered: {
                                if (!swipeSnapshot.captureSource || swipeSnapshot.hasContent || swipeSnapshot.snapTries >= 8) {
                                    stop();
                                    return;
                                }
                                swipeSnapshot.snapTries += 1;
                                swipeSnapshot.captureFrame();
                            }
                        }

                        onCaptureSourceChanged: {
                            snapTries = 0;
                            if (captureSource) swipeSnapTimer.restart();
                        }
                        onHasContentChanged: if (hasContent) swipeSnapTimer.stop()
                    }
                }

                // Subtle app badge pill peeking at top of zoomed card when entering Multitask
                Rectangle {
                    visible: ShellState.appSwipePeek > 0.15 && liveAppCard.appName.length > 0
                    opacity: ShellState.clamp((ShellState.appSwipePeek - 0.15) * 1.4)
                    anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 14 }
                    width: Math.min(parent.width - 48, badgeRow.implicitWidth + 28)
                    height: 40
                    radius: 20
                    color: Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.92)
                    border.width: 1
                    border.color: Theme.outlineVariant

                    Row {
                        id: badgeRow
                        anchors.centerIn: parent
                        spacing: 10

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 22
                            asynchronous: true
                            source: liveAppCard.iconName.startsWith("/") ? overview.localUrl(liveAppCard.iconName)
                                  : Quickshell.iconPath(liveAppCard.iconName, true) || Qt.resolvedUrl("../components/GenericApp.svg")
                        }
                        M3Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: liveAppCard.appName
                            font.pixelSize: Theme.sp(15)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
