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
    // Surface is on WlrLayer.Top, which Hyprland already anchors flush below StatusBar (y=28).
    readonly property real frameTop: 0
    readonly property real navBottom: 20
    property var splitAnchor: null

    anchors { top: true; right: true; bottom: true; left: true }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "tablet-m3-recents"
    WlrLayershell.keyboardFocus: visible && ShellState.recentsOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    visible: !ShellState.locked && progress > 0.002
    mask: Region {
        y: overview.frameTop
        width: ShellState.recentsOpen ? canvas.width : 0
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

    onVisibleChanged: {
        if (!visible) {
            splitAnchor = null;
            return;
        }
        splitAnchor = null;
        const windows = ToplevelManager.toplevels.values;
        const active = ToplevelManager.activeToplevel;
        let index = 0;
        if (active) {
            for (let i = 0; i < windows.length; i++) {
                if (windows[i] === active) {
                    index = i;
                    break;
                }
            }
        }
        if (windows.length > 0) {
            cards.currentIndex = index;
            cards.positionViewAtIndex(index, ListView.Center);
        }
    }

    FocusScope {
        id: canvas
        anchors.fill: parent

        Shortcut {
            enabled: overview.visible && ShellState.recentsOpen
            sequence: "Escape"
            onActivated: {
                if (overview.splitAnchor) overview.splitAnchor = null;
                else ShellState.closePanels();
            }
        }

        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: overview.frameTop }
            color: Theme.scrimFor(0.78 * overview.progress)
            TapHandler { onTapped: ShellState.closePanels() }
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
            y: 36 * (1 - overview.spatialProgress)
            scale: 0.92 + 0.08 * overview.spatialProgress
            opacity: overview.progress
            enabled: ShellState.recentsOpen && overview.progress > 0.7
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
                    font.pixelSize: overview.splitAnchor ? 22 : 26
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

                visible: count > 0
                clip: true
                model: ToplevelManager.toplevels
                onWidthChanged: {
                    if (count > 0 && currentIndex >= 0)
                        Qt.callLater(() => { if (cards.count > 0) cards.positionViewAtIndex(cards.currentIndex, ListView.Center); });
                }
                orientation: ListView.Horizontal
                spacing: 18
                cacheBuffer: cardWidth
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
                    implicitWidth: 38
                    implicitHeight: 38
                    focusPolicy: Qt.NoFocus

                    background: Rectangle {
                        radius: 19
                        color: hbtn.active ? Theme.primaryContainer
                             : hbtn.down ? Theme.primaryContainer
                             : Theme.surfaceContainerHigh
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
                    readonly property bool inViewport: overview.visible && ShellState.recentsOpen && overview.progress > 0.15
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
                        opacity: (1.0 - 0.22 * card.centerOffset) * Math.max(0.1, 1.0 - Math.max(0, -cardYSpring.value) / (height * 0.65))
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
                                    font.pixelSize: 15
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
                                        captureSource: card.modelData
                                        live: true
                                        paintCursor: false
                                        constraintSize: Qt.size(preview.parent.width, preview.parent.height)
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
                                        source: card.iconName.startsWith("/") ? "file://" + card.iconName.split("/").map(encodeURIComponent).join("/")
                                              : Quickshell.iconPath(card.iconName, true) || Qt.resolvedUrl("../components/GenericApp.svg")
                                    }

                                    M3Text {
                                        width: parent.width
                                        text: qsTr("Loading preview…")
                                        color: Theme.fgSurfaceVariant
                                        font.pixelSize: 14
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
    }
}
