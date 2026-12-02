import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Templates as T
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "../components"
import "../singletons"

Layer {
    id: home
    visible: Compositor.onHome && !ShellState.locked
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "tablet-m3-home"
    WlrLayershell.keyboardFocus: visible && (searchField.activeFocus || folderPopup.visible || appOptions.visible)
        ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: Theme.surface

    property string openFolderId: ""
    readonly property var activeFolder: ShellState.homeFolders.find(f => f.id === openFolderId) ?? null
    readonly property string weatherCity: ShellState.weatherLocation.trim()
    property string weatherSummary: ""
    readonly property string searchQuery: searchField.text.trim().toLocaleLowerCase()

    readonly property var allApps: {
        const entries = DesktopEntries.applications.values;
        const result = [];
        for (let i = 0; i < entries.length; ++i) {
            const app = entries[i];
            let searchText = `${app.name} ${app.genericName} ${app.id}`;
            const keywords = app.keywords;
            for (let j = 0; j < keywords.length; ++j) searchText += " " + keywords[j];
            result.push({ app, searchText: searchText.toLocaleLowerCase() });
        }
        return result.sort((a, b) => (a.app.name || a.app.id).localeCompare(b.app.name || b.app.id));
    }

    // Effective persistent dock app IDs: user-customized dockApps, or smart defaults on first run
    readonly property var effectiveDockIds: {
        if (ShellState.dockApps && ShellState.dockApps.length > 0)
            return ShellState.dockApps;
        const apps = allApps.map(e => e.app);
        const preferred = [
            /chromium|firefox|brave|vivaldi/i,
            /dolphin|thunar|nautilus|files/i,
            /ghostty|kitty|konsole|alacritty|terminal/i,
            /code|kate|kwrite/i,
            /systemsettings|settings/i
        ];
        const chosen = [];
        for (const rx of preferred) {
            const found = apps.find(a => rx.test(a.id) || rx.test(a.name));
            if (found && !chosen.includes(found.id)) chosen.push(found.id);
        }
        for (const a of apps) {
            if (chosen.length >= 5) break;
            if (!chosen.includes(a.id)) chosen.push(a.id);
        }
        return chosen;
    }

    // Build flat list of desktop items (folders + installed apps), then chunk into 5x4 (20 per page)
    readonly property var desktopPages: {
        const items = [];
        if (searchQuery.length > 0) {
            const terms = searchQuery.split(/\s+/);
            for (const entry of allApps) {
                if (terms.every(t => entry.searchText.includes(t))) {
                    items.push({ kind: "app", app: entry.app, id: entry.app.id });
                }
            }
        } else {
            const folderAppSet = {};
            const folders = ShellState.homeFolders || [];
            for (let i = 0; i < folders.length; ++i) {
                const f = folders[i];
                if (f && f.apps && f.apps.length > 0) {
                    items.push({ kind: "folder", folder: f, id: f.id });
                    for (const aid of f.apps) folderAppSet[aid] = true;
                }
            }
            for (const entry of allApps) {
                if (!folderAppSet[entry.app.id]) {
                    items.push({ kind: "app", app: entry.app, id: entry.app.id });
                }
            }
        }

        const perPage = 20; // 5 columns x 4 rows
        const pages = [];
        for (let i = 0; i < items.length; i += perPage) {
            pages.push(items.slice(i, i + perPage));
        }
        if (pages.length === 0) pages.push([]);
        return pages;
    }

    onVisibleChanged: {
        if (!visible) {
            shadePull.finishPull(true);
            openFolderId = "";
            appOptions.close();
            if (ShellState.oskTarget === searchField || ShellState.oskTarget === folderNameField)
                ShellState.hideOsk();
            searchField.clear();
        }
    }
    onActiveFolderChanged: {
        if (activeFolder) {
            folderNameField.text = activeFolder.name;
            folderPopup.open();
        } else if (folderPopup.visible) {
            folderPopup.close();
        }
    }
    onSearchQueryChanged: {
        if (pager.count > 0) {
            pager.currentIndex = 0;
            pager.positionViewAtBeginning();
        }
    }

    function localUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function iconSource(iconName) {
        if (!iconName) return Qt.resolvedUrl("../components/GenericApp.svg");
        return iconName.startsWith("/") ? localUrl(iconName)
            : Quickshell.iconPath(iconName, true) || Qt.resolvedUrl("../components/GenericApp.svg");
    }

    function isAppRunning(appId): bool {
        const wins = ToplevelManager.toplevels.values;
        for (let i = 0; i < wins.length; ++i) {
            if (wins[i].appId === appId) return true;
        }
        return false;
    }

    function launchOrFocus(app, preferFocus): void {
        if (!app) return;
        Haptics.uiTick();
        if (ShellState.oskTarget === searchField) ShellState.hideOsk();
        searchField.clear();
        if (preferFocus) {
            const wins = ToplevelManager.toplevels.values;
            for (let i = 0; i < wins.length; ++i) {
                if (wins[i].appId === app.id) {
                    ShellState.closePanels();
                    Compositor.activateToplevel(wins[i]);
                    return;
                }
            }
        }
        Compositor.launchApp(app);
    }

    function openAppOptions(app, fromDock): void {
        if (!app) return;
        Haptics.heavy();
        appOptions.app = app;
        appOptions.fromDock = !!fromDock;
        appOptions.open();
    }

    onWeatherCityChanged: {
        weatherSummary = "";
        if (weatherCity.length && !weatherFetch.running)
            weatherRefresh.restart();
    }

    Timer {
        id: weatherRefresh
        interval: 350
        onTriggered: weatherFetch.refresh()
    }

    Timer {
        interval: 30 * 60 * 1000
        repeat: true
        running: home.weatherCity.length > 0
        onTriggered: weatherFetch.refresh()
    }

    Process {
        id: weatherFetch
        property string requestedCity: ""
        stdout: StdioCollector { id: weatherOutput }

        function refresh() {
            if (!home.weatherCity.length || running)
                return;
            requestedCity = home.weatherCity;
            command = ["curl", "--disable", "--fail", "--silent", "--proto", "=https", "--max-time", "8",
                "--max-filesize", "16384", "--get", "--data-urlencode", "format=%t|%C", "--data-urlencode", "m=",
                "https://wttr.in/" + encodeURIComponent(requestedCity)];
            running = true;
        }

        onExited: (exitCode, exitStatus) => {
            if (requestedCity !== home.weatherCity) {
                if (home.weatherCity.length)
                    weatherRefresh.restart();
                return;
            }
            const match = exitCode === 0 && exitStatus === 0
                ? /^([+-]?\d+)\s*°([CF])\s*\|\s*([^\r\n|]{1,48})$/.exec(weatherOutput.text.trim()) : null;
            home.weatherSummary = match ? qsTr("%1°%2 · %3").arg(Number(match[1])).arg(match[2]).arg(match[3]) : "";
        }
    }

    Component.onCompleted: {
        if (weatherCity.length)
            weatherRefresh.restart();
    }

    SystemClock {
        id: clock
        enabled: home.visible
        precision: SystemClock.Minutes
    }

    Item {
        id: canvas
        anchors.fill: parent
        clip: true

        readonly property bool landscape: width > height
        readonly property int sideMargin: landscape ? 36 : 16
        readonly property int appIconBox: Math.min(56, Math.max(44, Math.floor(Math.min(
            (Math.max(1, width - 2 * sideMargin) / 5) - 18,
            (Math.max(1, height - 220) / 4) - 36))))
        readonly property int appIconSize: Math.round(appIconBox * 0.88)
        readonly property real overlayDepth: Math.max(
            ShellState.clamp(ShellState.recentsProgress),
            ShellState.clamp(ShellState.shadeProgress),
            ShellState.clamp(ShellState.settingsProgress) * 0.65,
            ShellState.homeRevealDepth
        )

        // Wallpaper backdrop
        Image {
            anchors.fill: parent
            source: "../components/HomeBackdrop.svg"
            sourceSize.width: 1600
            sourceSize.height: 1600
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: wallpaper.status !== Image.Ready
        }

        Image {
            id: wallpaper
            anchors.fill: parent
            source: ShellState.wallpaper.length ? home.localUrl(ShellState.wallpaper) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
        }

        Rectangle {
            anchors.fill: parent
            visible: wallpaper.status === Image.Ready
            gradient: Gradient {
                GradientStop { position: 0.00; color: Theme.scrimFor(0.56) }
                GradientStop { position: 0.45; color: Theme.scrimFor(0.28) }
                GradientStop { position: 1.00; color: Theme.scrimFor(0.48) }
            }
        }

        // Empty-area tap/long-press + cooperative downward swipe anywhere on Desktop -> QuickShade
        DragHandler {
            id: shadePull
            target: null
            xAxis.enabled: false
            dragThreshold: 18
            grabPermissions: PointerHandler.ApprovesCancellation
            enabled: active || activePull || (!ShellState.shadeDragging && !ShellState.settingsOpen
                && !ShellState.recentsOpen && !folderPopup.visible && !appOptions.visible
                && ShellState.shadeProgress < 0.02)
            property bool activePull: false
            property real startSceneY: 0
            property real travel: 1
            property real velocityY: 0
            property double sampledAt: 0

            function finishPull(cancelled: bool): void {
                if (!activePull) return;
                activePull = false;
                if (!ShellState.shadeDragging) return;
                const vy = Date.now() - sampledAt <= 140 ? velocityY : 0;
                const open = !cancelled && (ShellState.shadeProgress > 0.24 || vy > 480);
                if (open) Haptics.uiTick();
                ShellState.endShade(cancelled ? 0 : vy, open);
            }

            onActiveChanged: {
                if (active) {
                    activePull = false;
                    startSceneY = centroid.scenePressPosition.y;
                    travel = Math.max(1, canvas.height - 84);
                    velocityY = 0;
                    sampledAt = 0;
                } else {
                    finishPull(false);
                }
            }
            onTranslationChanged: {
                if (!active) return;
                const dy = centroid.scenePosition.y - startSceneY;
                velocityY = centroid.velocity.y;
                sampledAt = Date.now();
                if (!activePull && dy > 20) {
                    activePull = true;
                    ShellState.beginShade();
                }
                if (activePull) ShellState.dragShade(dy / travel);
            }
            onGrabChanged: (transition, point) => {
                if (!activePull) return;
                if (transition === PointerDevice.UngrabExclusive) {
                    if (point.state === EventPoint.Released) {
                        const dy = point.scenePosition.y - startSceneY;
                        ShellState.dragShade(dy / travel);
                        finishPull(false);
                    } else {
                        finishPull(true);
                    }
                } else if (transition === PointerDevice.CancelGrabExclusive) {
                    finishPull(true);
                }
            }
        }

        Item {
            anchors.fill: parent

            TapHandler {
                dragThreshold: 12
                onTapped: {
                    if (ShellState.oskTarget === searchField) ShellState.hideOsk();
                }
                onLongPressed: {
                    Haptics.heavy();
                    ShellState.openSettings(false);
                }
            }
        }

        // Foreground desktop container with Android Launcher3 depth zoom & fade
        Item {
            id: desktopForeground
            anchors.fill: parent
            scale: 1.0 - 0.045 * canvas.overlayDepth
            opacity: Math.max(0, 1.0 - 1.25 * canvas.overlayDepth)

        // Compact Top Header: At-a-Glance Clock/Date/Weather + Inline Search
        RowLayout {
            id: topHeader
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 36
                leftMargin: canvas.sideMargin
                rightMargin: canvas.sideMargin
            }
            height: 46
            spacing: 12

            Row {
                spacing: 10
                Layout.alignment: Qt.AlignVCenter

                M3Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatTime(clock.date, "H:mm")
                    font.pixelSize: 28
                    font.weight: Font.Medium
                    color: Theme.fgSurface
                }

                M3Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDate(clock.date, canvas.landscape ? "ddd, MMM d" : "MMM d")
                    font.pixelSize: 15
                    color: Theme.fgSurfaceVariant
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: canvas.landscape || home.weatherSummary.length > 0
                    width: Math.min(220, weatherLbl.implicitWidth + 24)
                    height: 32
                    radius: 16
                    color: weatherTap.pressed ? Theme.primaryContainer : Theme.scrimFor(0.48)
                    border.width: 1
                    border.color: Theme.outlineVariant

                    M3Text {
                        id: weatherLbl
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 12 }
                        color: weatherTap.pressed ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        text: home.weatherSummary.length ? home.weatherSummary
                            : !home.weatherCity.length ? qsTr("Weather")
                            : weatherFetch.running ? qsTr("Updating…") : qsTr("Unavailable")
                    }

                    TapHandler {
                        id: weatherTap
                        onTapped: {
                            Haptics.uiTick();
                            if (home.weatherCity.length && !home.weatherSummary.length)
                                weatherFetch.refresh();
                            else
                                ShellState.openSettings(false);
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            M3Field {
                id: searchField
                Layout.preferredWidth: canvas.landscape ? 280 : Math.min(220, canvas.width * 0.42)
                Layout.preferredHeight: 42
                placeholderText: qsTr("Search apps")
                inputMethodHints: Qt.ImhNoPredictiveText
                onFieldTapped: {
                    searchField.forceActiveFocus();
                    ShellState.openOsk(searchField);
                }
                onAccepted: {
                    const firstPage = home.desktopPages[0];
                    if (firstPage && firstPage.length > 0 && firstPage[0].kind === "app") {
                        home.launchOrFocus(firstPage[0].app, false);
                    }
                }
            }

            M3Button {
                visible: searchField.text.length > 0
                implicitHeight: 42
                text: qsTr("Clear")
                onClicked: {
                    Haptics.uiTick();
                    searchField.clear();
                    if (ShellState.oskTarget === searchField) ShellState.hideOsk();
                }
            }
        }

        // Swipeable Desktop Pages — each page is a clean 5x4 grid (20 apps/folders per page)
        ListView {
            id: pager
            anchors {
                top: topHeader.bottom
                topMargin: 10
                left: parent.left
                right: parent.right
                bottom: pageDotsRow.top
                bottomMargin: 6
            }
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: 180
            highlightMoveVelocity: 5000
            flickDeceleration: 6500
            maximumFlickVelocity: 9000
            boundsBehavior: Flickable.DragOverBounds
            interactive: !folderPopup.visible && !appOptions.visible
            model: home.desktopPages

            onWidthChanged: {
                if (count > 0 && currentIndex >= 0)
                    Qt.callLater(() => { if (pager.count > 0) pager.positionViewAtIndex(pager.currentIndex, ListView.Center); });
            }

            delegate: Item {
                id: pageContainer
                required property var modelData
                width: pager.width
                height: pager.height

                readonly property real gridWidth: Math.max(1, width - 2 * canvas.sideMargin)
                readonly property real gridHeight: Math.max(1, height)
                readonly property real cellW: gridWidth / 5
                readonly property real cellH: gridHeight / 4
                readonly property int iconBox: canvas.appIconBox

                M3Text {
                    anchors.centerIn: parent
                    visible: pageContainer.modelData.length === 0
                    text: home.searchQuery.length > 0 ? qsTr("No matching apps") : qsTr("No apps installed")
                    color: Theme.fgSurfaceVariant
                    font.pixelSize: 18
                }

                Grid {
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        bottom: parent.bottom
                        leftMargin: canvas.sideMargin
                        rightMargin: canvas.sideMargin
                    }
                    columns: 5
                    rows: 4

                    Repeater {
                        model: pageContainer.modelData
                        delegate: Item {
                            id: cell
                            required property var modelData
                            readonly property bool isFolder: modelData.kind === "folder"
                            readonly property var appEntry: isFolder ? null : modelData.app
                            readonly property var folderEntry: isFolder ? modelData.folder : null
                            readonly property string displayName: isFolder
                                ? (folderEntry.name || qsTr("Folder"))
                                : (appEntry.name || appEntry.id)

                            width: pageContainer.cellW
                            height: pageContainer.cellH

                            T.AbstractButton {
                                id: tileBtn
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 8, 128)
                                height: Math.min(parent.height - 4, pageContainer.iconBox + 42)
                                focusPolicy: Qt.NoFocus
                                hoverEnabled: true
                                scale: down ? 0.92 : 1.0
                                Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

                                property bool held: false
                                onPressed: held = false
                                onClicked: {
                                    if (held) return;
                                    if (cell.isFolder) {
                                        Haptics.uiTick();
                                        home.openFolderId = cell.folderEntry.id;
                                    } else {
                                        home.launchOrFocus(cell.appEntry, false);
                                    }
                                }
                                onPressAndHold: {
                                    held = true;
                                    if (cell.isFolder) {
                                        Haptics.heavy();
                                        home.openFolderId = cell.folderEntry.id;
                                    } else {
                                        home.openAppOptions(cell.appEntry, false);
                                    }
                                }

                                TapHandler {
                                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                    acceptedButtons: Qt.RightButton
                                    onTapped: {
                                        if (cell.isFolder) home.openFolderId = cell.folderEntry.id;
                                        else home.openAppOptions(cell.appEntry, false);
                                    }
                                }

                                background: Rectangle {
                                    radius: 18
                                    color: tileBtn.down ? Theme.scrimFor(0.32)
                                         : tileBtn.hovered ? Theme.scrimFor(0.16) : "transparent"
                                }

                                contentItem: Column {
                                    anchors.centerIn: parent
                                    width: parent.width - 4
                                    spacing: 6

                                    // Clean app icon (no double-frame box) OR 2x2 Folder squircle
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: pageContainer.iconBox
                                        height: pageContainer.iconBox
                                        radius: Math.round(pageContainer.iconBox * 0.30)
                                        color: cell.isFolder ? Theme.surfaceContainer : "transparent"
                                        border.width: cell.isFolder ? 1.5 : 0
                                        border.color: Theme.primary

                                        IconImage {
                                            visible: !cell.isFolder
                                            anchors.centerIn: parent
                                            implicitSize: canvas.appIconSize
                                            asynchronous: true
                                            source: cell.isFolder ? "" : home.iconSource(cell.appEntry.icon)
                                        }

                                        Grid {
                                            visible: cell.isFolder
                                            anchors.centerIn: parent
                                            columns: 2
                                            spacing: 3
                                            Repeater {
                                                model: cell.isFolder ? (cell.folderEntry.apps || []).slice(0, 4) : []
                                                delegate: IconImage {
                                                    required property string modelData
                                                    readonly property var e: DesktopEntries.byId(modelData)
                                                    implicitSize: Math.round(pageContainer.iconBox * 0.36)
                                                    source: home.iconSource(e ? e.icon : modelData)
                                                }
                                            }
                                        }
                                    }

                                    // Clean Pixel-Launcher-style 2-line label with subtle outline contrast
                                    M3Text {
                                        width: parent.width
                                        text: cell.displayName
                                        color: Theme.fgSurface
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        style: Text.Outline
                                        styleColor: Theme.scrimFor(0.55)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Page indicator dots (above persistent dock)
        Row {
            id: pageDotsRow
            visible: pager.count > 1
            anchors { horizontalCenter: parent.horizontalCenter; bottom: persistentDock.top; bottomMargin: 10 }
            spacing: 8
            height: 10

            Repeater {
                model: pager.count
                delegate: Rectangle {
                    required property int index
                    readonly property bool active: index === pager.currentIndex
                    anchors.verticalCenter: parent.verticalCenter
                    width: active ? 22 : 8
                    height: 8
                    radius: 4
                    color: active ? Theme.primary : Theme.fgSurfaceVariant
                    opacity: active ? 1.0 : 0.45
                    Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    TapHandler {
                        onTapped: {
                            Haptics.uiTick();
                            pager.currentIndex = index;
                        }
                    }
                }
            }
        }

        // Persistent Non-Scrolling Dock (anchored above compact bottom pull-up indicator)
        Rectangle {
            id: persistentDock
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 24
            }
            width: Math.min(parent.width - 32, dockRow.implicitWidth + 44)
            height: canvas.appIconBox + 30
            radius: 30
            color: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, 0.90)
            border.width: 1
            border.color: Theme.outlineVariant

            Row {
                id: dockRow
                anchors.centerIn: parent
                spacing: 24

                Repeater {
                    model: home.effectiveDockIds
                    delegate: T.AbstractButton {
                        id: dockBtn
                        required property string modelData
                        readonly property var entry: {
                            DesktopEntries.applications.values;
                            return DesktopEntries.byId(modelData);
                        }
                        readonly property bool running: home.isAppRunning(modelData)
                        width: canvas.appIconBox + 14
                        height: canvas.appIconBox + 16
                        focusPolicy: Qt.NoFocus
                        hoverEnabled: true
                        Accessible.name: entry ? entry.name : modelData
                        scale: down ? 0.88 : 1.0
                        Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

                        property bool held: false
                        onPressed: held = false
                        onClicked: if (!held) home.launchOrFocus(entry, true)
                        onPressAndHold: {
                            held = true;
                            if (entry) home.openAppOptions(entry, true);
                        }

                        TapHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            acceptedButtons: Qt.RightButton
                            onTapped: if (dockBtn.entry) home.openAppOptions(dockBtn.entry, true)
                        }

                        background: Rectangle {
                            radius: 18
                            color: dockBtn.down ? Theme.primaryContainer
                                 : dockBtn.hovered ? Theme.surfaceContainerHigh
                                 : "transparent"
                        }

                        contentItem: Item {
                            IconImage {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -3
                                implicitSize: canvas.appIconSize
                                source: home.iconSource(dockBtn.entry ? dockBtn.entry.icon : dockBtn.modelData)
                            }
                            Rectangle {
                                visible: dockBtn.running
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                                width: 18
                                height: 3.5
                                radius: 1.75
                                color: Theme.primary
                            }
                        }
                    }
                }
            }
        }
        } // end desktopForeground

        // App Options Popup (Pin/Unpin Dock + Add to Folder + Open)
        Popup {
            id: appOptions
            property var app: null
            property bool fromDock: false
            readonly property bool inDock: !!app && home.effectiveDockIds.includes(app.id)
            x: Math.round((canvas.width - width) / 2)
            y: Math.round((canvas.height - height) / 2)
            width: Math.min(360, canvas.width - 36)
            padding: 20
            modal: true
            dim: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: { app = null; fromDock = false; }

            background: Rectangle {
                radius: 28
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant
            }
            Overlay.modal: Rectangle { color: Theme.scrimFor(0.42) }

            contentItem: ColumnLayout {
                spacing: 8

                M3Text {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    text: appOptions.app ? (appOptions.app.name || appOptions.app.id) : ""
                    font.pixelSize: 22
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                M3Button {
                    Layout.fillWidth: true
                    filled: true
                    text: qsTr("Open app")
                    onClicked: {
                        const a = appOptions.app;
                        appOptions.close();
                        home.launchOrFocus(a, false);
                    }
                }

                M3Button {
                    Layout.fillWidth: true
                    visible: !appOptions.inDock
                    text: qsTr("Pin to dock")
                    onClicked: {
                        Haptics.uiTick();
                        if (appOptions.app) {
                            // Materialize defaults into ShellState.dockApps before mutating
                            if (ShellState.dockApps.length === 0)
                                ShellState.dockApps = [...home.effectiveDockIds];
                            ShellState.pinToDock(appOptions.app.id);
                        }
                        appOptions.close();
                    }
                }

                M3Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    text: qsTr("Folders")
                    color: Theme.fgSurfaceVariant
                    font.pixelSize: 13
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: ShellState.homeFolders
                        delegate: M3Button {
                            required property var modelData
                            readonly property bool inFolder: !!appOptions.app && (modelData.apps || []).includes(appOptions.app.id)
                            text: (inFolder ? "✓ " : "+ ") + (modelData.name || qsTr("Folder"))
                            selected: inFolder
                            onClicked: {
                                Haptics.uiTick();
                                if (!appOptions.app) return;
                                if (inFolder) ShellState.removeAppFromFolder(modelData.id, appOptions.app.id);
                                else ShellState.addAppToFolder(modelData.id, appOptions.app.id);
                                appOptions.close();
                            }
                        }
                    }

                    M3Button {
                        text: qsTr("+ New folder")
                        onClicked: {
                            Haptics.uiTick();
                            if (appOptions.app) {
                                const name = appOptions.app.categories && appOptions.app.categories.length
                                    ? appOptions.app.categories[0] : qsTr("Apps");
                                ShellState.createFolder(name, appOptions.app.id);
                            }
                            appOptions.close();
                        }
                    }
                }
            }
        }

        // Expanded App Folder Popup
        Popup {
            id: folderPopup
            x: Math.round((canvas.width - width) / 2)
            y: Math.round((canvas.height - height) / 2)
            width: Math.min(440, canvas.width - 40)
            padding: 20
            modal: true
            dim: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: {
                if (ShellState.oskTarget === folderNameField) ShellState.hideOsk();
                home.openFolderId = "";
            }

            background: Rectangle {
                radius: 28
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant
            }
            Overlay.modal: Rectangle { color: Theme.scrimFor(0.45) }

            contentItem: ColumnLayout {
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Field {
                        id: folderNameField
                        Layout.fillWidth: true
                        placeholderText: qsTr("Folder name")
                        onFieldTapped: {
                            folderNameField.forceActiveFocus();
                            ShellState.openOsk(folderNameField);
                        }
                        onAccepted: {
                            if (home.activeFolder) ShellState.renameFolder(home.activeFolder.id, text);
                            if (ShellState.oskTarget === folderNameField) ShellState.hideOsk();
                        }
                    }
                    M3Button {
                        filled: true
                        text: qsTr("Done")
                        onClicked: {
                            Haptics.uiTick();
                            if (home.activeFolder && folderNameField.text.trim().length)
                                ShellState.renameFolder(home.activeFolder.id, folderNameField.text);
                            folderPopup.close();
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 10

                    Repeater {
                        model: home.activeFolder ? home.activeFolder.apps : []
                        delegate: Item {
                            required property string modelData
                            readonly property var entry: DesktopEntries.byId(modelData)
                            readonly property string appName: entry ? entry.name : modelData
                            width: 90
                            height: 100

                            Column {
                                anchors.fill: parent
                                spacing: 6

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 54; height: 54
                                    radius: 18
                                    color: Theme.surfaceContainer

                                    IconImage {
                                        anchors.centerIn: parent
                                        implicitSize: 34
                                        source: home.iconSource(entry ? entry.icon : modelData)
                                    }

                                    TapHandler {
                                        onTapped: {
                                            const e = entry;
                                            folderPopup.close();
                                            home.launchOrFocus(e, false);
                                        }
                                        onLongPressed: {
                                            Haptics.heavy();
                                            if (home.activeFolder)
                                                ShellState.removeAppFromFolder(home.activeFolder.id, modelData);
                                        }
                                    }
                                }

                                M3Text {
                                    width: parent.width
                                    text: appName
                                    font.pixelSize: 12
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                M3Text {
                    Layout.fillWidth: true
                    text: qsTr("Tap to launch · Hold an icon to remove from folder")
                    color: Theme.fgSurfaceVariant
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
