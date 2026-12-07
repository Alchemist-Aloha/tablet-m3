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
    WlrLayershell.keyboardFocus: visible && (searchField.activeFocus || folderPopup.visible || appOptions.visible || dockEditor.visible)
        ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: Theme.surface

    property string openFolderId: ""
    readonly property var activeFolder: ShellState.toList(ShellState.homeFolders).find(f => f.id === openFolderId) ?? null
    readonly property string weatherCity: ShellState.weatherLocation.trim()
    property string weatherSummary: ""
    readonly property string searchQuery: searchField.text.trim().toLocaleLowerCase()

    // Android-style long-press & drag state
    property bool dragActive: false
    property bool dragMoved: false
    property string dragSourceKind: "" // "home" | "dock"
    property int dragSourceHomeIndex: -1
    property int dragSourceDockIndex: -1
    property int dragSourcePage: -1
    property var dragItem: null
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragX: 0
    property real dragY: 0
    property string dragTargetZone: "" // "home" | "dock"
    property int dragTargetHomeIndex: -1
    property int dragTargetDockIndex: -1
    property bool dragDockReplacing: false
    property int edgeFlipDir: 0 // -1 | 0 | 1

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

    readonly property var appById: {
        const map = {};
        for (let i = 0; i < allApps.length; ++i) {
            const a = allApps[i].app;
            map[a.id] = a;
        }
        return map;
    }

    readonly property var defaultDockIds: {
        const apps = allApps.map(e => e.app);
        const preferred = [
            /chromium|firefox|brave|vivaldi/i,
            /dolphin|thunar|nautilus|files/i,
            /ghostty|kitty|konsole|alacritty|foot|terminal/i,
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

    // Materialize smart defaults into ShellState once desktop entries are ready so Settings & Home stay in sync
    function maybeInitDock(): void {
        if (allApps.length > 0 && !ShellState.dockCustomized
            && (!ShellState.dockApps || ShellState.dockApps.length === 0)
            && defaultDockIds.length > 0) {
            ShellState.ensureDockInitialized(defaultDockIds);
        }
    }
    onAllAppsChanged: Qt.callLater(maybeInitDock)

    // Effective persistent dock app IDs: installed, deduplicated, respecting explicit empty dock
    readonly property var effectiveDockIds: {
        const raw = (ShellState.dockCustomized || (ShellState.dockApps && ShellState.dockApps.length > 0))
            ? (ShellState.dockApps || [])
            : defaultDockIds;
        const result = [];
        for (let i = 0; i < raw.length; ++i) {
            const id = raw[i];
            if (appById[id] && !result.includes(id)) result.push(id);
        }
        return result;
    }

    // Ordered home items (excluding dock items so dock apps never duplicate on the home grid)
    readonly property var orderedHomeItems: {
        const dockSet = {};
        for (let i = 0; i < effectiveDockIds.length; ++i) dockSet[effectiveDockIds[i]] = true;

        const folderAppSet = {};
        const availableByKey = {};
        const defaultFolderKeys = [];
        const folders = ShellState.toList(ShellState.homeFolders);
        for (let i = 0; i < folders.length; ++i) {
            const f = folders[i];
            const folderApps = ShellState.toList(f ? f.apps : null);
            if (!f || folderApps.length === 0) continue;
            const visibleApps = [];
            for (let j = 0; j < folderApps.length; ++j) {
                const aid = folderApps[j];
                if (appById[aid] && !dockSet[aid] && !visibleApps.includes(aid)) {
                    visibleApps.push(aid);
                    folderAppSet[aid] = true;
                }
            }
            if (visibleApps.length > 0) {
                const key = "folder:" + f.id;
                availableByKey[key] = {
                    kind: "folder",
                    folder: { id: f.id, name: f.name, apps: visibleApps },
                    app: null,
                    id: f.id,
                    key: key
                };
                defaultFolderKeys.push(key);
            }
        }

        const defaultAppKeys = [];
        for (let i = 0; i < allApps.length; ++i) {
            const app = allApps[i].app;
            if (!dockSet[app.id] && !folderAppSet[app.id]) {
                const key = "app:" + app.id;
                availableByKey[key] = { kind: "app", app: app, folder: null, id: app.id, key: key };
                defaultAppKeys.push(key);
            }
        }

        const items = [];
        const seen = {};
        const savedOrder = ShellState.toList(ShellState.homeOrder);
        for (let i = 0; i < savedOrder.length; ++i) {
            const key = savedOrder[i];
            if (availableByKey[key] && !seen[key]) {
                items.push(availableByKey[key]);
                seen[key] = true;
            }
        }
        for (let i = 0; i < defaultFolderKeys.length; ++i) {
            const key = defaultFolderKeys[i];
            if (!seen[key]) {
                items.push(availableByKey[key]);
                seen[key] = true;
            }
        }
        for (let i = 0; i < defaultAppKeys.length; ++i) {
            const key = defaultAppKeys[i];
            if (!seen[key]) {
                items.push(availableByKey[key]);
                seen[key] = true;
            }
        }
        return items;
    }

    // Search includes ALL installed apps (including dock & folders) so any app is reachable by search
    readonly property var searchResults: {
        if (searchQuery.length === 0) return [];
        const terms = searchQuery.split(/\s+/);
        const items = [];
        for (let i = 0; i < allApps.length; ++i) {
            const entry = allApps[i];
            if (terms.every(t => entry.searchText.includes(t))) {
                items.push({ kind: "app", app: entry.app, folder: null, id: entry.app.id, key: "app:" + entry.app.id });
            }
        }
        return items;
    }

    readonly property var visibleHomeItems: searchQuery.length > 0 ? searchResults : orderedHomeItems
    readonly property int pageCount: Math.max(1, Math.ceil(visibleHomeItems.length / 20))

    function currentHomeKeys() {
        const out = [];
        for (let i = 0; i < orderedHomeItems.length; ++i) out.push(orderedHomeItems[i].key);
        return out;
    }

    onPageCountChanged: {
        if (pager.currentIndex >= pageCount) {
            pager.currentIndex = Math.max(0, pageCount - 1);
            pager.positionViewAtIndex(pager.currentIndex, ListView.Center);
        }
    }

    Binding {
        target: ShellState
        property: "homePopupOpen"
        value: home.visible && (appOptions.visible || folderPopup.visible || dockEditor.visible)
    }

    Connections {
        target: ShellState
        function onDismissHomePopups() {
            if (dockEditor.visible) dockEditor.close();
            if (appOptions.visible) appOptions.close();
            if (folderPopup.visible) folderPopup.close();
        }
    }

    onVisibleChanged: {
        if (!visible) {
            cancelItemDrag();
            shadePull.finishPull(true);
            openFolderId = "";
            appOptions.close();
            dockEditor.close();
            if (ShellState.oskTarget === searchField || ShellState.oskTarget === folderNameField || ShellState.oskTarget === dockSearchField)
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
        cancelItemDrag();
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
        appOptions.app = app;
        appOptions.fromDock = !!fromDock;
        appOptions.open();
    }

    function openDockEditor(replaceIdx, preselectApp): void {
        maybeInitDock();
        dockEditor.replaceIndex = typeof replaceIdx === "number" ? replaceIdx : -1;
        dockEditor.preselectApp = preselectApp || null;
        dockSearchField.clear();
        dockEditor.open();
    }

    // --- Android-style Drag & Drop Controller ---
    function beginItemDrag(sourceKind, sourceIndex, item, sceneX, sceneY): void {
        if (!item || folderPopup.visible || appOptions.visible || dockEditor.visible) return;
        if (sourceKind === "home" && searchQuery.length > 0) return;
        maybeInitDock();
        Haptics.heavy();
        dragActive = true;
        dragMoved = false;
        dragSourceKind = sourceKind;
        dragSourceHomeIndex = sourceKind === "home" ? sourceIndex : -1;
        dragSourceDockIndex = sourceKind === "dock" ? sourceIndex : -1;
        dragSourcePage = sourceKind === "home" ? pager.currentIndex : -1;
        dragItem = item;
        dragStartX = sceneX;
        dragStartY = sceneY;
        dragX = sceneX;
        dragY = sceneY;
        dragTargetZone = sourceKind;
        dragTargetHomeIndex = sourceKind === "home" ? sourceIndex : -1;
        dragTargetDockIndex = sourceKind === "dock" ? sourceIndex : -1;
        dragDockReplacing = false;
        edgeFlipDir = 0;
        edgeFlipTimer.stop();
    }

    function computeDockDropTarget(sceneX) {
        const count = effectiveDockIds.length;
        const step = canvas.dockSlotW + canvas.dockSpacing;
        const dockLeft = persistentDock.x + Math.round((persistentDock.width - canvas.dockContentWidth) / 2);
        const relX = sceneX - dockLeft;

        if (dragSourceKind === "dock") {
            if (count <= 1) return { index: 0, replacing: false };
            const idx = Math.max(0, Math.min(count - 1, Math.floor((relX + canvas.dockSpacing * 0.5) / Math.max(1, step))));
            return { index: idx, replacing: false };
        }
        if (count === 0) return { index: 0, replacing: false };
        if (count < ShellState.maxDockApps) {
            const idx = Math.max(0, Math.min(count, Math.round(relX / Math.max(1, step))));
            return { index: idx, replacing: false };
        }
        const idx = Math.max(0, Math.min(count - 1, Math.floor((relX + canvas.dockSpacing * 0.5) / Math.max(1, step))));
        return { index: idx, replacing: true };
    }

    function computeHomeDropIndex(sceneX, sceneY) {
        const gridLeft = canvas.sideMargin;
        const gridW = Math.max(1, canvas.width - 2 * canvas.sideMargin);
        const gridTop = pager.y;
        const gridH = Math.max(1, pager.height);
        const col = Math.max(0, Math.min(4, Math.floor((sceneX - gridLeft) / (gridW / 5))));
        const row = Math.max(0, Math.min(3, Math.floor((sceneY - gridTop) / (gridH / 4))));
        const rawGlobal = pager.currentIndex * 20 + row * 5 + col;
        const maxIdx = dragSourceKind === "home"
            ? Math.max(0, orderedHomeItems.length - 1)
            : orderedHomeItems.length;
        return Math.max(0, Math.min(maxIdx, rawGlobal));
    }

    function updateItemDrag(sceneX, sceneY): void {
        if (!dragActive || !dragItem) return;
        dragX = sceneX;
        dragY = sceneY;
        if (!dragMoved) {
            if (Math.hypot(sceneX - dragStartX, sceneY - dragStartY) < 12) return;
            dragMoved = true;
        }

        const inDockZone = (dragItem.kind === "app") && (sceneY >= persistentDock.y - 26);
        if (inDockZone) {
            edgeFlipDir = 0;
            edgeFlipTimer.stop();
            const prevZone = dragTargetZone;
            const prevDockIdx = dragTargetDockIndex;
            const res = computeDockDropTarget(sceneX);
            dragTargetZone = "dock";
            dragTargetHomeIndex = -1;
            dragTargetDockIndex = res.index;
            dragDockReplacing = res.replacing;
            if (prevZone !== "dock" || prevDockIdx !== res.index) Haptics.uiTick();
            return;
        }

        // Home grid zone
        const prevZone = dragTargetZone;
        const prevHomeIdx = dragTargetHomeIndex;
        dragTargetZone = "home";
        dragTargetDockIndex = -1;
        dragDockReplacing = false;

        // Auto-flip pages when dragging near left/right screen edges
        let wantDir = 0;
        if (sceneX < 44 && pager.currentIndex > 0) wantDir = -1;
        else if (sceneX > canvas.width - 44 && pager.currentIndex < pageCount - 1) wantDir = 1;
        if (wantDir !== edgeFlipDir) {
            edgeFlipDir = wantDir;
            if (wantDir !== 0) edgeFlipTimer.restart();
            else edgeFlipTimer.stop();
        }

        const nextHomeIdx = computeHomeDropIndex(sceneX, sceneY);
        dragTargetHomeIndex = nextHomeIdx;
        if (prevZone !== "home" || prevHomeIdx !== nextHomeIdx) Haptics.uiTick();
    }

    function finishItemDrag(cancelled): void {
        if (!dragActive) return;
        const wasMoved = dragMoved;
        const srcKind = dragSourceKind;
        const srcHomeIdx = dragSourceHomeIndex;
        const srcDockIdx = dragSourceDockIndex;
        const item = dragItem;
        const tgtZone = dragTargetZone;
        const tgtHomeIdx = dragTargetHomeIndex;
        const tgtDockIdx = dragTargetDockIndex;
        const replacing = dragDockReplacing;

        cancelItemDrag();
        if (cancelled || !item) return;

        if (!wasMoved) {
            // Long-press released in place -> open options / folder
            if (item.kind === "folder") openFolderId = item.id;
            else openAppOptions(item.app, srcKind === "dock");
            return;
        }

        const keys = currentHomeKeys();
        if (srcKind === "home" && tgtZone === "home") {
            if (tgtHomeIdx >= 0 && tgtHomeIdx !== srcHomeIdx) {
                ShellState.reorderHomeItems(keys, srcHomeIdx, tgtHomeIdx);
                Haptics.uiTick();
            }
        } else if (srcKind === "home" && tgtZone === "dock" && item.kind === "app") {
            if (replacing && tgtDockIdx >= 0) {
                ShellState.replaceDockApp(tgtDockIdx, item.id, keys, srcHomeIdx);
                Haptics.uiTick();
            } else if (tgtDockIdx >= 0) {
                ShellState.pinToDock(item.id, tgtDockIdx);
                Haptics.uiTick();
            }
        } else if (srcKind === "dock" && tgtZone === "dock") {
            if (tgtDockIdx >= 0 && tgtDockIdx !== srcDockIdx) {
                ShellState.moveDockApp(srcDockIdx, tgtDockIdx);
                Haptics.uiTick();
            }
        } else if (srcKind === "dock" && tgtZone === "home" && item.kind === "app") {
            if (tgtHomeIdx >= 0) {
                ShellState.unpinFromDock(item.id, tgtHomeIdx, keys);
                Haptics.uiTick();
            }
        }
    }

    function cancelItemDrag(): void {
        edgeFlipTimer.stop();
        edgeFlipDir = 0;
        dragActive = false;
        dragMoved = false;
        dragSourceKind = "";
        dragSourceHomeIndex = -1;
        dragSourceDockIndex = -1;
        dragSourcePage = -1;
        dragItem = null;
        dragTargetZone = "";
        dragTargetHomeIndex = -1;
        dragTargetDockIndex = -1;
        dragDockReplacing = false;
    }

    Timer {
        id: edgeFlipTimer
        interval: 460
        repeat: true
        onTriggered: {
            if (!home.dragActive || !home.dragMoved || home.edgeFlipDir === 0) {
                stop();
                return;
            }
            const nextPage = pager.currentIndex + home.edgeFlipDir;
            if (nextPage < 0 || nextPage >= home.pageCount) {
                home.edgeFlipDir = 0;
                stop();
                return;
            }
            pager.currentIndex = nextPage;
            Haptics.uiTick();
            home.dragTargetHomeIndex = home.computeHomeDropIndex(home.dragX, home.dragY);
            if ((home.edgeFlipDir < 0 && pager.currentIndex === 0)
                || (home.edgeFlipDir > 0 && pager.currentIndex >= home.pageCount - 1)) {
                home.edgeFlipDir = 0;
                stop();
            }
        }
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
        Qt.callLater(maybeInitDock);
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
        onWidthChanged: home.cancelItemDrag()
        onHeightChanged: home.cancelItemDrag()

        readonly property bool landscape: width > height
        readonly property int sideMargin: landscape ? 36 : 16
        readonly property int appIconBox: Math.min(60, Math.max(46, Math.floor(Math.min(
            (Math.max(1, width - 2 * sideMargin) / 5) - 18,
            (Math.max(1, height - 232) / 4) - 42))))
        readonly property int appIconRadius: Math.round(appIconBox * 0.30)
        readonly property int appIconSize: Math.round(appIconBox * 0.66)
        readonly property int appLabelFontSize: Theme.sp(12)
        readonly property int appLabelSlotHeight: Math.ceil(appLabelFontSize * 1.55) * 2

        // Responsive dock slot metrics (never overflows even with 7 apps in portrait)
        readonly property bool dockInsertPreview: home.dragActive && home.dragMoved
            && home.dragSourceKind === "home" && home.dragTargetZone === "dock" && !home.dragDockReplacing
        readonly property int dockVisualSlots: Math.max(1, home.effectiveDockIds.length + (dockInsertPreview ? 1 : 0))
        readonly property int dockSlotW: Math.min(appIconBox + 14,
            Math.max(46, Math.floor((Math.max(160, width - 68) - Math.max(0, dockVisualSlots - 1) * 4) / dockVisualSlots)))
        readonly property int dockSpacing: dockVisualSlots <= 1 ? 0 : Math.min(20,
            Math.max(4, Math.floor((Math.max(160, width - 68) - dockVisualSlots * dockSlotW) / (dockVisualSlots - 1))))
        readonly property int dockContentWidth: home.effectiveDockIds.length === 0 && !dockInsertPreview
            ? 200
            : dockVisualSlots * dockSlotW + Math.max(0, dockVisualSlots - 1) * dockSpacing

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
            grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.ApprovesCancellation
            enabled: active || activePull || (!home.dragActive && !ShellState.shadeDragging && !ShellState.settingsOpen
                && !ShellState.recentsOpen && !folderPopup.visible && !appOptions.visible && !dockEditor.visible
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
                enabled: !home.dragActive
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
            scale: ShellState.reduceMotion ? 1.0 : 1.0 - 0.045 * canvas.overlayDepth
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
                opacity: home.dragActive ? 0.25 : 1.0
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }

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

                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: canvas.landscape || home.weatherSummary.length > 0
                        width: Math.min(220, weatherLbl.implicitWidth + 24)
                        height: 44
                        Accessible.role: Accessible.Button
                        Accessible.name: weatherLbl.text

                        Rectangle {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            height: 34
                            radius: 17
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
                        }

                        TapHandler {
                            id: weatherTap
                            enabled: !home.dragActive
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
                    enabled: !home.dragActive
                    Layout.preferredWidth: canvas.landscape ? 280 : Math.min(220, canvas.width * 0.42)
                    Layout.preferredHeight: 44
                    placeholderText: qsTr("Search apps")
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onFieldTapped: {
                        searchField.forceActiveFocus();
                        ShellState.openOsk(searchField);
                    }
                    onAccepted: {
                        const first = home.visibleHomeItems[0];
                        if (first && first.kind === "app") {
                            home.launchOrFocus(first.app, false);
                        }
                    }
                }

                M3Button {
                    visible: searchField.text.length > 0
                    enabled: !home.dragActive
                    implicitHeight: 44
                    text: qsTr("Clear")
                    onClicked: {
                        Haptics.uiTick();
                        searchField.clear();
                        if (ShellState.oskTarget === searchField) ShellState.hideOsk();
                    }
                }
            }

            // Contextual drag status pill (appears over top header while reordering or moving to/from dock)
            Rectangle {
                id: dragStatusPill
                visible: opacity > 0.01
                opacity: home.dragActive ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutQuad } }
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    verticalCenter: topHeader.verticalCenter
                }
                width: Math.min(canvas.width - 48, dragStatusText.implicitWidth + 32)
                height: 38
                radius: 19
                color: home.dragTargetZone === "dock" && home.dragMoved ? Theme.primaryContainer : Theme.surfaceContainerHigh
                border.width: 1
                border.color: home.dragTargetZone === "dock" && home.dragMoved ? Theme.primary : Theme.outlineVariant

                M3Text {
                    id: dragStatusText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 24)
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: home.dragTargetZone === "dock" && home.dragMoved ? Theme.fgPrimaryContainer : Theme.fgSurface
                    text: {
                        if (!home.dragActive || !home.dragItem) return "";
                        if (!home.dragMoved)
                            return home.dragSourceKind === "dock"
                                ? qsTr("Drag to move or unpin · Release for options")
                                : qsTr("Drag to reorder or dock · Release for options");
                        if (home.dragTargetZone === "dock") {
                            if (home.dragSourceKind === "dock") return qsTr("Drop to reorder dock");
                            if (home.dragDockReplacing && home.dragTargetDockIndex >= 0 && home.dragTargetDockIndex < home.effectiveDockIds.length) {
                                const tgtId = home.effectiveDockIds[home.dragTargetDockIndex];
                                const tgtApp = home.appById[tgtId];
                                return qsTr("Drop to replace %1").arg(tgtApp ? (tgtApp.name || tgtId) : tgtId);
                            }
                            return qsTr("Drop to pin to dock");
                        }
                        if (home.dragSourceKind === "dock") return qsTr("Drop on Home to remove from dock");
                        return home.pageCount > 1
                            ? qsTr("Drop on page %1").arg(pager.currentIndex + 1)
                            : qsTr("Drop to place here");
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
                // Keep pages materialized so cross-page drag MouseAreas are never unloaded mid-gesture
                cacheBuffer: Math.max(width * 2, width * home.pageCount)
                interactive: !home.dragActive && !folderPopup.visible && !appOptions.visible && !dockEditor.visible
                model: home.pageCount

                onWidthChanged: {
                    if (count > 0 && currentIndex >= 0)
                        Qt.callLater(() => { if (pager.count > 0) pager.positionViewAtIndex(pager.currentIndex, ListView.Center); });
                }

                delegate: Item {
                    id: pageContainer
                    required property int index
                    readonly property int pageIndex: index
                    readonly property var items: home.visibleHomeItems.slice(pageIndex * 20, (pageIndex + 1) * 20)
                    ListView.delayRemove: home.dragActive && home.dragSourcePage === pageIndex

                    width: pager.width
                    height: pager.height

                    readonly property real gridWidth: Math.max(1, width - 2 * canvas.sideMargin)
                    readonly property real gridHeight: Math.max(1, height)
                    readonly property real cellW: gridWidth / 5
                    readonly property real cellH: gridHeight / 4
                    readonly property int iconBox: canvas.appIconBox

                    M3Text {
                        anchors.centerIn: parent
                        visible: pageContainer.items.length === 0 && !home.dragActive
                        text: home.searchQuery.length > 0
                            ? qsTr("No matching apps")
                            : home.effectiveDockIds.length > 0
                                ? qsTr("All apps are pinned to the dock")
                                : qsTr("No apps installed")
                        color: Theme.fgSurfaceVariant
                        font.pixelSize: 17
                    }

                    // Drop slot highlight inside the 5x4 grid during drag
                    Item {
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            bottom: parent.bottom
                            leftMargin: canvas.sideMargin
                            rightMargin: canvas.sideMargin
                        }

                        readonly property bool showSlot: home.dragActive && home.dragMoved
                            && home.dragTargetZone === "home"
                            && home.dragTargetHomeIndex >= pageContainer.pageIndex * 20
                            && home.dragTargetHomeIndex < (pageContainer.pageIndex + 1) * 20
                        readonly property int targetSlot: showSlot ? (home.dragTargetHomeIndex - pageContainer.pageIndex * 20) : 0

                        Rectangle {
                            id: dropSlotHint
                            visible: parent.showSlot
                            x: Math.round((parent.targetSlot % 5) * pageContainer.cellW + (pageContainer.cellW - width) / 2)
                            y: Math.round(Math.floor(parent.targetSlot / 5) * pageContainer.cellH + (pageContainer.cellH - height) / 2)
                            width: Math.min(pageContainer.cellW - 10, 116)
                            height: Math.min(pageContainer.cellH - 8, pageContainer.iconBox + 40)
                            radius: 20
                            color: Qt.rgba(Theme.primaryContainer.r, Theme.primaryContainer.g, Theme.primaryContainer.b, 0.34)
                            border.width: 2
                            border.color: Theme.primary

                            Behavior on x { enabled: home.dragActive; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on y { enabled: home.dragActive; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }

                        Repeater {
                            model: pageContainer.items
                            delegate: Item {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property int globalIndex: pageContainer.pageIndex * 20 + index
                                readonly property bool isFolder: modelData.kind === "folder"
                                readonly property var appEntry: isFolder ? null : modelData.app
                                readonly property var folderEntry: isFolder ? modelData.folder : null
                                readonly property string displayName: isFolder
                                    ? (folderEntry.name || qsTr("Folder"))
                                    : (appEntry.name || appEntry.id)
                                readonly property bool isDraggedSelf: home.dragActive
                                    && home.dragSourceKind === "home"
                                    && home.dragSourceHomeIndex === globalIndex

                                // Live Android-style visual slot shifting during drag
                                readonly property int visualGlobalIndex: {
                                    if (!home.dragActive || !home.dragMoved) return globalIndex;
                                    if (home.dragSourceKind === "home") {
                                        const src = home.dragSourceHomeIndex;
                                        if (globalIndex === src) return globalIndex;
                                        if (home.dragTargetZone === "home" && home.dragTargetHomeIndex >= 0) {
                                            const dst = home.dragTargetHomeIndex;
                                            if (src < dst && globalIndex > src && globalIndex <= dst) return globalIndex - 1;
                                            if (src > dst && globalIndex >= dst && globalIndex < src) return globalIndex + 1;
                                        } else if (home.dragTargetZone === "dock" && !home.dragDockReplacing) {
                                            if (globalIndex > src) return globalIndex - 1;
                                        }
                                    } else if (home.dragSourceKind === "dock" && home.dragTargetZone === "home" && home.dragTargetHomeIndex >= 0) {
                                        if (globalIndex >= home.dragTargetHomeIndex) return globalIndex + 1;
                                    }
                                    return globalIndex;
                                }
                                readonly property int visualSlot: visualGlobalIndex - pageContainer.pageIndex * 20
                                readonly property bool onThisPageVisually: visualSlot >= 0 && visualSlot < 20

                                x: onThisPageVisually ? (visualSlot % 5) * pageContainer.cellW : (index % 5) * pageContainer.cellW
                                y: onThisPageVisually ? Math.floor(visualSlot / 5) * pageContainer.cellH : Math.floor(index / 5) * pageContainer.cellH
                                width: pageContainer.cellW
                                height: pageContainer.cellH
                                opacity: isDraggedSelf ? 0.0 : (onThisPageVisually ? 1.0 : 0.0)

                                Behavior on x { enabled: home.dragActive; NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                                Behavior on y { enabled: home.dragActive; NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                                Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }

                                Item {
                                    id: tileVisual
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width - 8, 128)
                                    height: Math.min(parent.height - 4, pageContainer.iconBox + canvas.appLabelSlotHeight + 18)
                                    scale: tileInput.pressed && !tileInput.draggingThis ? 0.92 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

                                    Accessible.role: Accessible.Button
                                    Accessible.name: cell.displayName

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 18
                                        color: tileInput.pressed ? Theme.scrimFor(0.28)
                                             : tileInput.containsMouse ? Theme.scrimFor(0.14) : "transparent"
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        width: parent.width - 4
                                        spacing: 7

                                        // Unified Material 3 squircle backdrop for both app icons and 2x2 folders
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: pageContainer.iconBox
                                            height: pageContainer.iconBox
                                            radius: canvas.appIconRadius
                                            color: tileInput.pressed
                                                ? Theme.primaryContainer
                                                : cell.isFolder
                                                    ? Qt.rgba(Theme.surfaceContainerHighest.r, Theme.surfaceContainerHighest.g, Theme.surfaceContainerHighest.b, 0.90)
                                                    : Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.84)
                                            border.width: 1
                                            border.color: tileInput.pressed
                                                ? Theme.primary
                                                : tileInput.containsMouse
                                                    ? Theme.outline
                                                    : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.55)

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
                                                        readonly property var e: home.appById[modelData] || DesktopEntries.byId(modelData)
                                                        implicitSize: Math.round(pageContainer.iconBox * 0.34)
                                                        asynchronous: true
                                                        source: home.iconSource(e ? e.icon : modelData)
                                                    }
                                                }
                                            }
                                        }

                                        // Fixed 2-line label slot keeps every icon aligned regardless of 1- vs 2-line names
                                        Item {
                                            width: parent.width
                                            height: canvas.appLabelSlotHeight

                                            M3Text {
                                                anchors { top: parent.top; left: parent.left; right: parent.right }
                                                text: cell.displayName
                                                color: Theme.fgSurface
                                                font.pixelSize: canvas.appLabelFontSize
                                                font.weight: Font.Medium
                                                horizontalAlignment: Text.AlignHCenter
                                                lineHeight: 1.18
                                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                                style: Text.Outline
                                                styleColor: Theme.scrimFor(0.55)
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: tileInput
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        pressAndHoldInterval: 340
                                        property bool draggingThis: false
                                        property bool handledHold: false
                                        preventStealing: draggingThis

                                        onPressed: mouse => {
                                            draggingThis = false;
                                            handledHold = false;
                                            if (mouse.button === Qt.RightButton) {
                                                mouse.accepted = true;
                                            }
                                        }
                                        onPressAndHold: mouse => {
                                            if (mouse.button === Qt.RightButton) return;
                                            handledHold = true;
                                            if (home.searchQuery.length > 0) {
                                                Haptics.heavy();
                                                if (cell.isFolder) home.openFolderId = cell.folderEntry.id;
                                                else home.openAppOptions(cell.appEntry, false);
                                                return;
                                            }
                                            draggingThis = true;
                                            const pt = mapToItem(canvas, mouse.x, mouse.y);
                                            home.beginItemDrag("home", cell.globalIndex, cell.modelData, pt.x, pt.y);
                                        }
                                        onPositionChanged: mouse => {
                                            if (!draggingThis) return;
                                            const pt = mapToItem(canvas, mouse.x, mouse.y);
                                            home.updateItemDrag(pt.x, pt.y);
                                        }
                                        onReleased: mouse => {
                                            if (draggingThis) {
                                                draggingThis = false;
                                                home.finishItemDrag(false);
                                            }
                                        }
                                        onCanceled: {
                                            if (draggingThis) {
                                                draggingThis = false;
                                                home.finishItemDrag(true);
                                            }
                                        }
                                        onClicked: mouse => {
                                            if (mouse.button === Qt.RightButton) {
                                                Haptics.heavy();
                                                if (cell.isFolder) home.openFolderId = cell.folderEntry.id;
                                                else home.openAppOptions(cell.appEntry, false);
                                                return;
                                            }
                                            if (handledHold) return;
                                            if (cell.isFolder) {
                                                Haptics.uiTick();
                                                home.openFolderId = cell.folderEntry.id;
                                            } else {
                                                home.launchOrFocus(cell.appEntry, false);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Left / Right edge indicators when hovering edge to flip page during drag
            Rectangle {
                visible: home.dragActive && home.dragMoved && home.pageCount > 1 && pager.currentIndex > 0
                anchors { left: parent.left; leftMargin: 6; verticalCenter: pager.verticalCenter }
                width: home.edgeFlipDir < 0 ? 14 : 6
                height: home.edgeFlipDir < 0 ? 112 : 72
                radius: width / 2
                color: home.edgeFlipDir < 0 ? Theme.primary : Theme.outlineVariant
                opacity: home.edgeFlipDir < 0 ? 0.92 : 0.45
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }
            Rectangle {
                visible: home.dragActive && home.dragMoved && home.pageCount > 1 && pager.currentIndex < home.pageCount - 1
                anchors { right: parent.right; rightMargin: 6; verticalCenter: pager.verticalCenter }
                width: home.edgeFlipDir > 0 ? 14 : 6
                height: home.edgeFlipDir > 0 ? 112 : 72
                radius: width / 2
                color: home.edgeFlipDir > 0 ? Theme.primary : Theme.outlineVariant
                opacity: home.edgeFlipDir > 0 ? 0.92 : 0.45
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            // Page indicator dots (generous touch targets above persistent dock)
            Row {
                id: pageDotsRow
                visible: pager.count > 1
                anchors { horizontalCenter: parent.horizontalCenter; bottom: persistentDock.top; bottomMargin: 6 }
                spacing: 2
                height: 28

                Repeater {
                    model: pager.count
                    delegate: Item {
                        required property int index
                        readonly property bool active: index === pager.currentIndex
                        width: active ? 34 : 24
                        height: 28
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Page %1 of %2").arg(index + 1).arg(pager.count)

                        Rectangle {
                            anchors.centerIn: parent
                            width: active ? 22 : 8
                            height: 8
                            radius: 4
                            color: active ? Theme.primary : Theme.fgSurfaceVariant
                            opacity: active ? 1.0 : 0.45
                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }

                        TapHandler {
                            enabled: !home.dragActive
                            onTapped: {
                                Haptics.uiTick();
                                pager.currentIndex = index;
                            }
                        }
                    }
                }
            }

            // Persistent Non-Scrolling Dock (anchored cleanly above the 34px bottom gesture strip)
            Rectangle {
                id: persistentDock
                readonly property bool isDropTarget: home.dragActive && home.dragMoved && home.dragTargetZone === "dock"
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                    bottomMargin: 34
                }
                width: Math.min(parent.width - 32, canvas.dockContentWidth + 36)
                height: canvas.appIconBox + 30
                radius: 30
                color: isDropTarget
                    ? Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.96)
                    : Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, 0.90)
                border.width: isDropTarget ? 2 : 1
                border.color: isDropTarget ? Theme.primary : Theme.outlineVariant
                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                // Long-press empty dock background -> Customize dock
                MouseArea {
                    anchors.fill: parent
                    enabled: !home.dragActive
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    pressAndHoldInterval: 340
                    onPressAndHold: {
                        Haptics.heavy();
                        home.openDockEditor(-1, null);
                    }
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton || home.effectiveDockIds.length === 0) {
                            Haptics.uiTick();
                            home.openDockEditor(-1, null);
                        }
                    }
                }

                // Empty dock affordance when user removes all dock icons
                M3Text {
                    anchors.centerIn: parent
                    visible: home.effectiveDockIds.length === 0 && !canvas.dockInsertPreview
                    text: qsTr("+ Add apps to dock")
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.fgSurfaceVariant
                }

                Item {
                    id: dockStrip
                    anchors.centerIn: parent
                    width: canvas.dockContentWidth
                    height: canvas.appIconBox + 16

                    // Insertion slot highlight when dragging a Home app into a non-full dock
                    Rectangle {
                        visible: canvas.dockInsertPreview && home.dragTargetDockIndex >= 0
                        x: Math.max(0, home.dragTargetDockIndex) * (canvas.dockSlotW + canvas.dockSpacing)
                        anchors.verticalCenter: parent.verticalCenter
                        width: canvas.dockSlotW
                        height: canvas.appIconBox + 16
                        radius: 18
                        color: Qt.rgba(Theme.primaryContainer.r, Theme.primaryContainer.g, Theme.primaryContainer.b, 0.42)
                        border.width: 2
                        border.color: Theme.primary
                        Behavior on x { enabled: home.dragActive; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }

                    Repeater {
                        model: home.effectiveDockIds
                        delegate: Item {
                            id: dockSlot
                            required property string modelData
                            required property int index
                            readonly property var entry: home.appById[modelData] || DesktopEntries.byId(modelData)
                            readonly property bool running: home.isAppRunning(modelData)
                            readonly property bool isDraggedSelf: home.dragActive
                                && home.dragSourceKind === "dock"
                                && home.dragSourceDockIndex === index
                            readonly property bool isReplaceTarget: home.dragActive && home.dragMoved
                                && home.dragTargetZone === "dock" && home.dragDockReplacing
                                && home.dragTargetDockIndex === index

                            readonly property int visualIndex: {
                                if (!home.dragActive || !home.dragMoved) return index;
                                if (home.dragSourceKind === "dock") {
                                    const src = home.dragSourceDockIndex;
                                    if (index === src) return index;
                                    if (home.dragTargetZone === "dock" && home.dragTargetDockIndex >= 0) {
                                        const dst = home.dragTargetDockIndex;
                                        if (src < dst && index > src && index <= dst) return index - 1;
                                        if (src > dst && index >= dst && index < src) return index + 1;
                                    }
                                } else if (home.dragSourceKind === "home" && canvas.dockInsertPreview && home.dragTargetDockIndex >= 0) {
                                    if (index >= home.dragTargetDockIndex) return index + 1;
                                }
                                return index;
                            }

                            x: visualIndex * (canvas.dockSlotW + canvas.dockSpacing)
                            y: 0
                            width: canvas.dockSlotW
                            height: canvas.appIconBox + 16
                            opacity: isDraggedSelf ? 0.0 : 1.0
                            scale: isReplaceTarget ? 0.90 : (dockInput.pressed && !dockInput.draggingThis ? 0.88 : 1.0)

                            Behavior on x { enabled: home.dragActive; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }
                            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }

                            Accessible.role: Accessible.Button
                            Accessible.name: entry ? entry.name : modelData

                            Rectangle {
                                id: dockIconBackdrop
                                readonly property int boxSize: Math.min(canvas.appIconBox - 4, dockSlot.width - 6)
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -3
                                width: boxSize
                                height: boxSize
                                radius: Math.round(boxSize * 0.30)
                                color: dockSlot.isReplaceTarget || dockInput.pressed
                                    ? Theme.primaryContainer
                                    : dockInput.containsMouse
                                        ? Theme.surfaceContainerHighest
                                        : Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.88)
                                border.width: dockSlot.isReplaceTarget ? 2 : 1
                                border.color: dockSlot.isReplaceTarget || dockInput.pressed
                                    ? Theme.primary
                                    : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.55)

                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: Math.round(dockIconBackdrop.boxSize * 0.66)
                                    asynchronous: true
                                    source: home.iconSource(dockSlot.entry ? dockSlot.entry.icon : dockSlot.modelData)
                                }
                            }

                            Rectangle {
                                visible: dockSlot.running
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                                width: 18
                                height: 3.5
                                radius: 1.75
                                color: Theme.primary
                            }

                            MouseArea {
                                id: dockInput
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                pressAndHoldInterval: 340
                                property bool draggingThis: false
                                property bool handledHold: false
                                preventStealing: draggingThis

                                onPressed: mouse => {
                                    draggingThis = false;
                                    handledHold = false;
                                }
                                onPressAndHold: mouse => {
                                    if (mouse.button === Qt.RightButton || !dockSlot.entry) return;
                                    handledHold = true;
                                    draggingThis = true;
                                    const pt = mapToItem(canvas, mouse.x, mouse.y);
                                    const dragObj = {
                                        kind: "app",
                                        app: dockSlot.entry,
                                        folder: null,
                                        id: dockSlot.entry.id,
                                        key: "app:" + dockSlot.entry.id
                                    };
                                    home.beginItemDrag("dock", dockSlot.index, dragObj, pt.x, pt.y);
                                }
                                onPositionChanged: mouse => {
                                    if (!draggingThis) return;
                                    const pt = mapToItem(canvas, mouse.x, mouse.y);
                                    home.updateItemDrag(pt.x, pt.y);
                                }
                                onReleased: {
                                    if (draggingThis) {
                                        draggingThis = false;
                                        home.finishItemDrag(false);
                                    }
                                }
                                onCanceled: {
                                    if (draggingThis) {
                                        draggingThis = false;
                                        home.finishItemDrag(true);
                                    }
                                }
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        Haptics.heavy();
                                        if (dockSlot.entry) home.openAppOptions(dockSlot.entry, true);
                                        return;
                                    }
                                    if (handledHold) return;
                                    home.launchOrFocus(dockSlot.entry, true);
                                }
                            }
                        }
                    }
                }
            }
        } // end desktopForeground

        // Floating Drag Ghost (1:1 finger tracking above grid and dock, tonal depth without drop shadow)
        Rectangle {
            id: dragGhost
            visible: home.dragActive && !!home.dragItem
            z: 50
            readonly property bool isFolder: !!home.dragItem && home.dragItem.kind === "folder"
            readonly property string labelText: {
                if (!home.dragItem) return "";
                if (isFolder) return home.dragItem.folder.name || qsTr("Folder");
                return home.dragItem.app ? (home.dragItem.app.name || home.dragItem.id) : home.dragItem.id;
            }
            width: Math.min(116, canvas.appIconBox + 48)
            height: home.dragTargetZone === "dock" && home.dragMoved ? (canvas.appIconBox + 24) : (canvas.appIconBox + 46)
            x: Math.round(home.dragX - width / 2)
            y: Math.round(home.dragY - height / 2 - 20)
            radius: 22
            scale: home.dragActive ? 1.08 : 0.96
            color: Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.94)
            border.width: 2
            border.color: Theme.primary
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            Column {
                anchors.centerIn: parent
                width: parent.width - 10
                spacing: 5

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: canvas.appIconBox
                    height: canvas.appIconBox
                    radius: canvas.appIconRadius
                    color: dragGhost.isFolder
                        ? Qt.rgba(Theme.surfaceContainerHighest.r, Theme.surfaceContainerHighest.g, Theme.surfaceContainerHighest.b, 0.92)
                        : Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.88)
                    border.width: 1
                    border.color: Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.65)

                    IconImage {
                        visible: !dragGhost.isFolder
                        anchors.centerIn: parent
                        implicitSize: canvas.appIconSize
                        asynchronous: true
                        source: dragGhost.isFolder || !home.dragItem || !home.dragItem.app
                            ? "" : home.iconSource(home.dragItem.app.icon)
                    }

                    Grid {
                        visible: dragGhost.isFolder
                        anchors.centerIn: parent
                        columns: 2
                        spacing: 3
                        Repeater {
                            model: dragGhost.isFolder && home.dragItem ? (home.dragItem.folder.apps || []).slice(0, 4) : []
                            delegate: IconImage {
                                required property string modelData
                                readonly property var e: home.appById[modelData] || DesktopEntries.byId(modelData)
                                implicitSize: Math.round(canvas.appIconBox * 0.36)
                                asynchronous: true
                                source: home.iconSource(e ? e.icon : modelData)
                            }
                        }
                    }
                }

                M3Text {
                    visible: !(home.dragTargetZone === "dock" && home.dragMoved)
                    width: parent.width
                    text: dragGhost.labelText
                    color: Theme.fgSurface
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }

        // App Options Popup (Open + Pin/Unpin/Replace/Reorder Dock + Folders)
        Popup {
            id: appOptions
            property var app: null
            property bool fromDock: false
            readonly property int dockIndex: app ? home.effectiveDockIds.indexOf(app.id) : -1
            readonly property bool inDock: dockIndex >= 0
            readonly property bool dockFull: home.effectiveDockIds.length >= ShellState.maxDockApps
            x: Math.round((canvas.width - width) / 2)
            y: Math.round((canvas.height - height) / 2)
            width: Math.min(380, canvas.width - 36)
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

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    spacing: 12

                    IconImage {
                        implicitSize: 36
                        asynchronous: true
                        source: appOptions.app ? home.iconSource(appOptions.app.icon) : ""
                    }

                    M3Text {
                        Layout.fillWidth: true
                        text: appOptions.app ? (appOptions.app.name || appOptions.app.id) : ""
                        font.pixelSize: Theme.sp(20)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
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

                // Dock controls for Home apps
                M3Button {
                    Layout.fillWidth: true
                    visible: !appOptions.inDock && !appOptions.dockFull
                    text: qsTr("Pin to dock")
                    onClicked: {
                        Haptics.uiTick();
                        if (appOptions.app) {
                            home.maybeInitDock();
                            ShellState.pinToDock(appOptions.app.id);
                        }
                        appOptions.close();
                    }
                }

                M3Button {
                    Layout.fillWidth: true
                    visible: !appOptions.inDock && appOptions.dockFull
                    text: qsTr("Replace a dock icon…")
                    onClicked: {
                        Haptics.uiTick();
                        const a = appOptions.app;
                        appOptions.close();
                        home.openDockEditor(-1, a);
                    }
                }

                // Dock controls for Dock apps
                RowLayout {
                    Layout.fillWidth: true
                    visible: appOptions.inDock && home.effectiveDockIds.length > 1
                    spacing: 8

                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Move left")
                        enabled: appOptions.dockIndex > 0
                        onClicked: {
                            Haptics.uiTick();
                            home.maybeInitDock();
                            ShellState.moveDockApp(appOptions.dockIndex, appOptions.dockIndex - 1);
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Move right")
                        enabled: appOptions.dockIndex >= 0 && appOptions.dockIndex < home.effectiveDockIds.length - 1
                        onClicked: {
                            Haptics.uiTick();
                            home.maybeInitDock();
                            ShellState.moveDockApp(appOptions.dockIndex, appOptions.dockIndex + 1);
                        }
                    }
                }

                M3Button {
                    Layout.fillWidth: true
                    visible: appOptions.inDock
                    text: qsTr("Replace dock icon…")
                    onClicked: {
                        Haptics.uiTick();
                        const idx = appOptions.dockIndex;
                        appOptions.close();
                        home.openDockEditor(idx, null);
                    }
                }

                M3Button {
                    Layout.fillWidth: true
                    visible: appOptions.inDock
                    text: qsTr("Remove from dock")
                    onClicked: {
                        Haptics.uiTick();
                        if (appOptions.app) {
                            home.maybeInitDock();
                            ShellState.unpinFromDock(appOptions.app.id);
                        }
                        appOptions.close();
                    }
                }

                M3Button {
                    Layout.fillWidth: true
                    visible: appOptions.inDock
                    text: qsTr("Customize dock…")
                    onClicked: {
                        Haptics.uiTick();
                        appOptions.close();
                        home.openDockEditor(-1, null);
                    }
                }

                // Folders section (for Home apps, or to move a docked app into a folder)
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
                            readonly property bool inFolder: !!appOptions.app && ShellState.toList(modelData.apps).includes(appOptions.app.id)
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

        // Customize Dock / Replace Dock Icon Popup
        Popup {
            id: dockEditor
            property int replaceIndex: -1
            property var preselectApp: null
            readonly property bool replaceMode: replaceIndex >= 0
            readonly property bool pickSlotForApp: !replaceMode && preselectApp !== null
            readonly property string filterText: dockSearchField.text.trim().toLocaleLowerCase()
            readonly property var addableApps: {
                const result = [];
                for (let i = 0; i < home.allApps.length; ++i) {
                    const entry = home.allApps[i];
                    if (home.effectiveDockIds.includes(entry.app.id)) continue;
                    if (filterText.length > 0 && !entry.searchText.includes(filterText)) continue;
                    result.push(entry.app);
                }
                return result;
            }

            x: Math.round((canvas.width - width) / 2)
            y: Math.max(36, Math.round((canvas.height - height) / 2 - (ShellState.oskRequested ? ShellState.oskHeight * 0.35 : 0)))
            width: Math.min(480, canvas.width - 32)
            height: dockEditor.pickSlotForApp
                ? Math.min(canvas.height - 112, Math.max(260, 140 + home.effectiveDockIds.length * 60))
                : Math.min(640, canvas.height - (ShellState.oskRequested ? ShellState.oskHeight + 68 : 112))
            padding: 20
            modal: true
            dim: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: {
                if (ShellState.oskTarget === dockSearchField) ShellState.hideOsk();
                dockSearchField.clear();
                replaceIndex = -1;
                preselectApp = null;
            }

            background: Rectangle {
                radius: 28
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant
            }
            Overlay.modal: Rectangle { color: Theme.scrimFor(0.45) }

            contentItem: ColumnLayout {
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    M3Text {
                        Layout.fillWidth: true
                        font.pixelSize: 22
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        text: {
                            if (dockEditor.replaceMode) {
                                const curId = home.effectiveDockIds[dockEditor.replaceIndex] || "";
                                const curApp = home.appById[curId];
                                return qsTr("Replace %1").arg(curApp ? (curApp.name || curId) : qsTr("icon"));
                            }
                            if (dockEditor.pickSlotForApp)
                                return qsTr("Replace a dock icon");
                            return qsTr("Customize dock");
                        }
                    }

                    Rectangle {
                        visible: !dockEditor.replaceMode && !dockEditor.pickSlotForApp
                        width: dockCountLbl.implicitWidth + 18
                        height: 26
                        radius: 13
                        color: Theme.surfaceContainer

                        M3Text {
                            id: dockCountLbl
                            anchors.centerIn: parent
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.fgSurfaceVariant
                            text: qsTr("%1 / %2").arg(home.effectiveDockIds.length).arg(ShellState.maxDockApps)
                        }
                    }

                    M3Button {
                        filled: true
                        text: dockEditor.replaceMode || dockEditor.pickSlotForApp ? qsTr("Cancel") : qsTr("Done")
                        onClicked: {
                            Haptics.uiTick();
                            dockEditor.close();
                        }
                    }
                }

                M3Text {
                    visible: dockEditor.pickSlotForApp
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: 14
                    color: Theme.fgSurfaceVariant
                    text: dockEditor.preselectApp
                        ? qsTr("Choose which dock icon to replace with %1.").arg(dockEditor.preselectApp.name || dockEditor.preselectApp.id)
                        : ""
                }

                // Current dock icons section (shown in full Customize mode OR pickSlotForApp mode)
                Flickable {
                    visible: !dockEditor.replaceMode
                    Layout.fillWidth: true
                    Layout.preferredHeight: dockEditor.pickSlotForApp
                        ? Math.min(contentHeight, dockEditor.height - 160)
                        : Math.min(contentHeight, 210)
                    contentWidth: width
                    contentHeight: currentDockCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: currentDockCol
                        width: parent.width
                        spacing: 6

                        M3Text {
                            visible: home.effectiveDockIds.length === 0
                            Layout.fillWidth: true
                            text: qsTr("No apps pinned yet. Pick any app below.")
                            font.pixelSize: 14
                            color: Theme.fgSurfaceVariant
                        }

                        Repeater {
                            model: home.effectiveDockIds
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                readonly property var entry: home.appById[modelData] || DesktopEntries.byId(modelData)
                                readonly property string appName: entry ? (entry.name || modelData) : modelData
                                Layout.fillWidth: true
                                implicitHeight: 54
                                radius: 18
                                color: Theme.surfaceContainer

                                RowLayout {
                                    anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                                    spacing: 10

                                    IconImage {
                                        implicitSize: 30
                                        asynchronous: true
                                        source: home.iconSource(entry ? entry.icon : modelData)
                                    }

                                    M3Text {
                                        Layout.fillWidth: true
                                        text: appName
                                        font.pixelSize: 15
                                        elide: Text.ElideRight
                                    }

                                    M3Button {
                                        visible: dockEditor.pickSlotForApp
                                        filled: true
                                        implicitHeight: 40
                                        text: qsTr("Replace")
                                        onClicked: {
                                            Haptics.uiTick();
                                            if (dockEditor.preselectApp) {
                                                ShellState.replaceDockApp(index, dockEditor.preselectApp.id, home.currentHomeKeys(), -1);
                                            }
                                            dockEditor.close();
                                        }
                                    }

                                    M3Button {
                                        visible: !dockEditor.pickSlotForApp
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        leftPadding: 8; rightPadding: 8
                                        text: "←"
                                        Accessible.name: qsTr("Move %1 left").arg(appName)
                                        enabled: index > 0
                                        onClicked: {
                                            Haptics.uiTick();
                                            ShellState.moveDockApp(index, index - 1);
                                        }
                                    }

                                    M3Button {
                                        visible: !dockEditor.pickSlotForApp
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        leftPadding: 8; rightPadding: 8
                                        text: "→"
                                        Accessible.name: qsTr("Move %1 right").arg(appName)
                                        enabled: index < home.effectiveDockIds.length - 1
                                        onClicked: {
                                            Haptics.uiTick();
                                            ShellState.moveDockApp(index, index + 1);
                                        }
                                    }

                                    M3Button {
                                        visible: !dockEditor.pickSlotForApp
                                        implicitHeight: 44
                                        leftPadding: 12; rightPadding: 12
                                        text: qsTr("Swap")
                                        Accessible.name: qsTr("Replace %1").arg(appName)
                                        onClicked: {
                                            Haptics.uiTick();
                                            dockEditor.replaceIndex = index;
                                            dockSearchField.clear();
                                        }
                                    }

                                    M3Button {
                                        visible: !dockEditor.pickSlotForApp
                                        implicitWidth: 44
                                        implicitHeight: 44
                                        leftPadding: 8; rightPadding: 8
                                        text: "×"
                                        Accessible.name: qsTr("Remove %1 from dock").arg(appName)
                                        onClicked: {
                                            Haptics.uiTick();
                                            ShellState.unpinFromDock(modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Divider + App Picker (shown when replacing a slot OR adding apps to dock)
                Rectangle {
                    visible: !dockEditor.replaceMode && !dockEditor.pickSlotForApp
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.outlineVariant
                }

                RowLayout {
                    visible: !dockEditor.pickSlotForApp
                    Layout.fillWidth: true
                    spacing: 8

                    M3Field {
                        id: dockSearchField
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        placeholderText: dockEditor.replaceMode ? qsTr("Search replacement app") : qsTr("Add app to dock…")
                        inputMethodHints: Qt.ImhNoPredictiveText
                        onFieldTapped: {
                            dockSearchField.forceActiveFocus();
                            ShellState.openOsk(dockSearchField);
                        }
                    }

                    M3Button {
                        visible: !dockEditor.replaceMode
                        implicitHeight: 44
                        text: qsTr("Defaults")
                        Accessible.name: qsTr("Reset dock to default apps")
                        onClicked: {
                            Haptics.uiTick();
                            ShellState.resetDockToDefaults(home.defaultDockIds);
                        }
                    }
                }

                ListView {
                    visible: !dockEditor.pickSlotForApp
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: dockEditor.addableApps

                    M3Text {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        visible: dockEditor.addableApps.length === 0
                        text: dockEditor.filterText.length > 0 ? qsTr("No matching apps") : qsTr("All installed apps are already in the dock")
                        font.pixelSize: 14
                        color: Theme.fgSurfaceVariant
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                    }

                    delegate: Rectangle {
                        required property var modelData
                        readonly property string appName: modelData.name || modelData.id
                        width: ListView.view.width
                        height: 54
                        radius: 16
                        color: Theme.surfaceContainer

                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                            spacing: 10

                            IconImage {
                                implicitSize: 28
                                asynchronous: true
                                source: home.iconSource(modelData.icon)
                            }

                            M3Text {
                                Layout.fillWidth: true
                                text: appName
                                font.pixelSize: 15
                                elide: Text.ElideRight
                            }

                            M3Button {
                                implicitHeight: 44
                                filled: dockEditor.replaceMode
                                enabled: dockEditor.replaceMode || home.effectiveDockIds.length < ShellState.maxDockApps
                                text: dockEditor.replaceMode ? qsTr("Use") : qsTr("Add")
                                onClicked: {
                                    Haptics.uiTick();
                                    if (dockEditor.replaceMode) {
                                        ShellState.replaceDockApp(dockEditor.replaceIndex, modelData.id, home.currentHomeKeys(), -1);
                                        dockEditor.close();
                                    } else {
                                        ShellState.pinToDock(modelData.id);
                                    }
                                }
                            }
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

                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(folderAppsFlow.implicitHeight, Math.max(180, canvas.height - 280))
                    contentWidth: width
                    contentHeight: folderAppsFlow.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Flow {
                        id: folderAppsFlow
                        width: parent.width
                        spacing: 10

                        Repeater {
                            model: home.activeFolder ? home.activeFolder.apps : []
                            delegate: Item {
                                required property string modelData
                                readonly property var entry: home.appById[modelData] || DesktopEntries.byId(modelData)
                                readonly property string appName: entry ? entry.name : modelData
                                width: 90
                                height: 100
                                scale: folderAppTap.pressed ? 0.90 : 1.0
                                Behavior on scale { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }
                                Accessible.role: Accessible.Button
                                Accessible.name: appName

                                Column {
                                    anchors.fill: parent
                                    spacing: 6

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 54; height: 54
                                        radius: 18
                                        color: folderAppTap.pressed ? Theme.primaryContainer : Theme.surfaceContainer

                                        IconImage {
                                            anchors.centerIn: parent
                                            implicitSize: 34
                                            asynchronous: true
                                            source: home.iconSource(entry ? entry.icon : modelData)
                                        }

                                        TapHandler {
                                            id: folderAppTap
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
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Text {
                        Layout.fillWidth: true
                        text: qsTr("Tap to launch · Hold an icon to remove")
                        color: Theme.fgSurfaceVariant
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }

                    M3Button {
                        implicitHeight: 40
                        text: qsTr("Delete folder")
                        onClicked: {
                            Haptics.uiTick();
                            if (home.activeFolder) ShellState.deleteFolder(home.activeFolder.id);
                            folderPopup.close();
                        }
                    }
                }
            }
        }
    }
}
