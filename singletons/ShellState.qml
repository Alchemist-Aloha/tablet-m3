pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../components"
import "../layers"

Singleton {
    id: root
    readonly property alias shadeProgress: shadeSpring.value
    readonly property alias shadeTarget: shadeSpring.target
    readonly property alias recentsProgress: recentsSpring.value
    readonly property alias oskProgress: oskSpring.value
    readonly property alias settingsProgress: settingsSpring.value
    readonly property alias shadeOvershoot: shadeOvershootSpring.value
    property bool shadeDragging: false
    property double lastShadeDragMs: 0
    property bool recentsOpen: false
    property bool settingsOpen: false
    property bool settingsWindow: false
    property bool powerMenuOpen: false
    property alias locked: lockState.locked
    readonly property bool lockSecure: locker.secure
    property bool oskRequested: false
    property var oskTarget: null
    property bool oskFromExternalFocus: false
    property bool oskBlocked: false
    property double lastOskHideMs: 0
    signal localOskRequested()
    property int oskHeight: 288
    property int notificationCount: 0
    property var notificationServer: null
    property bool dnd: false
    property var clipboardHistory: []

    property alias wallpaper: saved.wallpaper
    property alias rotationLocked: saved.rotationLocked
    property alias weatherLocation: saved.weatherLocation
    property alias dockApps: saved.dockApps
    property alias dockCustomized: saved.dockCustomized
    property alias homeOrder: saved.homeOrder
    property alias homeFolders: saved.homeFolders
    property alias quickTiles: saved.quickTiles
    readonly property int maxDockApps: 7
    property bool homePopupOpen: false
    signal dismissHomePopups()
    property alias keyHaptics: saved.keyHaptics
    property alias uiHaptics: saved.uiHaptics
    property alias hapticStrength: saved.hapticStrength
    property alias navMode: saved.navMode
    property alias lockNotifications: saved.lockNotifications
    property alias oskSplitMode: saved.oskSplitMode
    property alias showRefreshRate: saved.showRefreshRate
    property alias screenTimeout: saved.screenTimeout
    property alias reduceMotion: saved.reduceMotion
    property alias fontScale: saved.fontScale

    property real backProgress: 0
    property real backDistance: 0
    property bool backDragging: false
    property bool backRight: false
    property real backY: 0.5

    // Shared AOSP Quickstep swipe-up Home / Multitask interactive zoom state
    property bool appSwipeActive: false
    property string appSwipePhase: "idle" // idle | dragging | overview_peek | settling_home | settling_recents | settling_cancel
    property var appSwipeToplevel: null
    property var recentsTargetToplevel: null
    property double lastAppSwipeMs: 0
    readonly property alias appSwipeScale: appSwipeScaleSpring.value
    readonly property alias appSwipeX: appSwipeXSpring.value
    readonly property alias appSwipeY: appSwipeYSpring.value
    readonly property alias appSwipeAlpha: appSwipeAlphaSpring.value
    readonly property alias appSwipePeek: appSwipePeekSpring.value
    readonly property alias appSwipeBackdrop: appSwipeBackdropSpring.value
    readonly property bool appSwipeVisible: appSwipePhase !== "idle"
    readonly property real homeRevealDepth: appSwipePhase === "settling_home" ? clamp(appSwipeAlpha * 0.9) : 0

    function clamp(progress) { return Math.max(0, Math.min(1, progress)); }

    function recordClipboard(text) {
        if (locked || typeof text !== "string") return;
        const trimmed = text.trim();
        if (!trimmed || trimmed.length > 500) return;
        const filtered = clipboardHistory.filter(entry => entry !== trimmed);
        clipboardHistory = [trimmed, ...filtered].slice(0, 14);
    }

    function clearClipboardHistory() {
        clipboardHistory = [];
    }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() {
            root.recordClipboard(Quickshell.clipboardText);
        }
    }

    function hideOsk(initialVel = 0) {
        if (oskRequested) lastOskHideMs = Date.now();
        oskRequested = false;
        oskTarget = null;
        oskFromExternalFocus = false;
        oskSpring.animateTo(0, initialVel);
    }

    function openOsk(target = null, fromExternalFocus = false) {
        if (locked || oskBlocked) return;
        if (!target) {
            if (recentsOpen || shadeDragging || shadeProgress > 0.02) return;
            if (settingsOpen) {
                if (!fromExternalFocus) localOskRequested();
                return;
            }
        }
        oskTarget = target;
        oskFromExternalFocus = fromExternalFocus;
        oskRequested = true;
        oskSpring.animateTo(1, 0);
    }

    function toggleOsk() {
        if (oskRequested) hideOsk();
        else openOsk();
    }

    function closePanels() {
        endShade(0, false);
        resetAppSwipe();
        recentsOpen = false;
        settingsOpen = false;
        settingsWindow = false;
        powerMenuOpen = false;
        hideOsk();
    }

    function resetAppSwipe() {
        appSwipeActive = false;
        appSwipePhase = "idle";
        appSwipeToplevel = null;
        appSwipeWatchdog.stop();
        appSwipeSettleTimer.stop();
        appSwipeScaleSpring.snapTo(1);
        appSwipeXSpring.snapTo(0);
        appSwipeYSpring.snapTo(0);
        appSwipeAlphaSpring.snapTo(0);
        appSwipePeekSpring.snapTo(0);
        appSwipeBackdropSpring.snapTo(0);
    }

    function beginAppSwipe(toplevel) {
        if (locked) return;
        endShade(0, false);
        settingsOpen = false;
        settingsWindow = false;
        hideOsk();
        appSwipeSettleTimer.stop();
        appSwipeToplevel = toplevel || null;
        recentsTargetToplevel = appSwipeToplevel;
        appSwipeActive = true;
        appSwipePhase = "dragging";
        lastAppSwipeMs = Date.now();
        appSwipeScaleSpring.snapTo(1);
        appSwipeXSpring.snapTo(0);
        appSwipeYSpring.snapTo(0);
        appSwipeAlphaSpring.snapTo(1);
        appSwipePeekSpring.snapTo(0);
        appSwipeBackdropSpring.snapTo(1);
        appSwipeWatchdog.restart();
    }

    function updateAppSwipe(dx, dy, screenH) {
        if (!appSwipeActive) return;
        lastAppSwipeMs = Date.now();
        appSwipeWatchdog.restart();
        const up = Math.max(0, -dy);
        const h = Math.max(1, screenH || 714);
        const p = up / (h * 0.52);
        const effP = p <= 1.0 ? p : 1.0 + Theme.rubberBand(p - 1.0, 0.35, 0.55);
        const scale = Math.max(0.44, 1.0 - 0.38 * effP);
        const liftY = -Theme.rubberBand(up, h * 0.36, 0.78);
        const shiftX = Theme.rubberBand(dx * 0.42, 160, 0.75);
        appSwipeScaleSpring.snapTo(scale);
        appSwipeYSpring.snapTo(liftY);
        appSwipeXSpring.snapTo(shiftX);
    }

    function enterAppSwipeOverviewPeek() {
        if (!appSwipeActive || appSwipePhase !== "dragging") return;
        appSwipePhase = "overview_peek";
        appSwipePeekSpring.animateTo(1, 0);
    }

    function leaveAppSwipeOverviewPeek() {
        if (!appSwipeActive || appSwipePhase !== "overview_peek") return;
        appSwipePhase = "dragging";
        appSwipePeekSpring.animateTo(0, 0);
    }

    function settleAppSwipe(outcome, vx, vy, recentsTargetScale, recentsTargetY) {
        if (appSwipePhase === "idle") return;
        appSwipeActive = false;
        appSwipeWatchdog.stop();
        const vX = Number.isFinite(vx) ? vx : 0;
        const vY = Number.isFinite(vy) ? vy : 0;

        if (outcome === "home") {
            appSwipePhase = "settling_home";
            recentsOpen = false;
            recentsSpring.snapTo(0);
            appSwipePeekSpring.animateTo(0, 0);
            appSwipeBackdropSpring.animateTo(0, 0);
            appSwipeScaleSpring.stiffness = 540;
            appSwipeScaleSpring.dampingRatio = 0.92;
            appSwipeScaleSpring.animateTo(0.28, Math.max(-4.5, Math.min(-0.8, vY / 480)));
            appSwipeYSpring.stiffness = 460;
            appSwipeYSpring.dampingRatio = 0.94;
            appSwipeYSpring.animateTo(Math.min(appSwipeY - 88, -140), Math.max(-1800, Math.min(-240, vY * 0.42)));
            appSwipeXSpring.animateTo(0, Math.max(-600, Math.min(600, vX * 0.25)));
            appSwipeAlphaSpring.stiffness = 520;
            appSwipeAlphaSpring.dampingRatio = 1.0;
            appSwipeAlphaSpring.animateTo(0, 0);
            appSwipeSettleTimer.interval = 280;
            appSwipeSettleTimer.restart();
        } else if (outcome === "recents") {
            appSwipePhase = "settling_recents";
            const startRecents = Math.max(recentsSpring.value, appSwipePeekSpring.value);
            recentsSpring.snapTo(startRecents);
            recentsOpen = true;
            recentsSpring.animateTo(1, 0);
            appSwipePeekSpring.animateTo(1, 0);
            appSwipeBackdropSpring.animateTo(1, 0);
            appSwipeScaleSpring.stiffness = 540;
            appSwipeScaleSpring.dampingRatio = 0.84;
            appSwipeScaleSpring.animateTo(recentsTargetScale || 0.62, Math.max(-2.5, Math.min(2.5, vY / 900)));
            appSwipeYSpring.stiffness = 520;
            appSwipeYSpring.dampingRatio = 0.84;
            appSwipeYSpring.animateTo(recentsTargetY || 12, Math.max(-900, Math.min(900, vY * 0.22)));
            appSwipeXSpring.animateTo(0, Math.max(-600, Math.min(600, vX * 0.25)));
            appSwipeAlphaSpring.animateTo(1, 0);
            appSwipeSettleTimer.interval = 240;
            appSwipeSettleTimer.restart();
        } else {
            appSwipePhase = "settling_cancel";
            appSwipePeekSpring.animateTo(0, 0);
            appSwipeBackdropSpring.animateTo(1, 0);
            appSwipeScaleSpring.stiffness = 620;
            appSwipeScaleSpring.dampingRatio = 0.86;
            appSwipeScaleSpring.animateTo(1, Math.max(-2.0, Math.min(3.5, vY / 650)));
            appSwipeYSpring.stiffness = 600;
            appSwipeYSpring.dampingRatio = 0.86;
            appSwipeYSpring.animateTo(0, Math.max(-600, Math.min(1200, vY * 0.35)));
            appSwipeXSpring.animateTo(0, 0);
            appSwipeAlphaSpring.animateTo(1, 0);
            appSwipeSettleTimer.interval = 240;
            appSwipeSettleTimer.restart();
        }
    }

    Timer {
        id: appSwipeWatchdog
        interval: 3000
        onTriggered: {
            if (root.appSwipeActive && Date.now() - root.lastAppSwipeMs >= 2800) {
                root.settleAppSwipe("cancel", 0, 0, 0.62, 12);
            }
        }
    }

    Timer {
        id: appSwipeSettleTimer
        interval: 260
        onTriggered: root.resetAppSwipe()
    }

    function beginShade() {
        if (locked) return;
        recentsOpen = false;
        settingsOpen = false;
        settingsWindow = false;
        hideOsk();
        shadeSpring.stop();
        shadeOvershootSpring.stop();
        shadeDragging = true;
        lastShadeDragMs = Date.now();
        shadeDragWatchdog.restart();
    }

    function dragShade(rawProgress) {
        if (!shadeDragging) return;
        lastShadeDragMs = Date.now();
        shadeDragWatchdog.restart();
        if (rawProgress > 1) {
            shadeSpring.snapTo(1);
            shadeOvershootSpring.snapTo(Theme.rubberBand((rawProgress - 1) * 320, 42, 0.55));
        } else {
            shadeSpring.snapTo(clamp(rawProgress));
            shadeOvershootSpring.snapTo(0);
        }
    }

    function endShade(velocityY, open) {
        shadeDragging = false;
        shadeDragWatchdog.stop();
        shadeOvershootSpring.animateTo(0, 0);
        const target = open && !locked ? 1 : 0;
        const vNorm = Math.max(-5.5, Math.min(5.5, (velocityY || 0) / 650));
        shadeSpring.animateTo(target, vNorm);
    }

    // Safety net: if a touch release/cancel event is ever dropped by Wayland while
    // dragging the shade, automatically settle after 2.5s of zero touch movement.
    Timer {
        id: shadeDragWatchdog
        interval: 2500
        onTriggered: {
            if (root.shadeDragging && Date.now() - root.lastShadeDragMs >= 2400) {
                root.endShade(0, root.shadeProgress >= 0.5);
            }
        }
    }

    function showShade() {
        if (locked) return;
        recentsOpen = false;
        settingsOpen = false;
        settingsWindow = false;
        hideOsk();
        shadeDragging = false;
        shadeDragWatchdog.stop();
        shadeOvershootSpring.snapTo(0);
        shadeSpring.animateTo(1, 0);
    }

    function showRecents() {
        if (locked) return;
        closePanels();
        recentsOpen = true;
    }

    function openSettings(standalone) {
        if (locked) return;
        closePanels();
        settingsWindow = standalone;
        settingsOpen = true;
    }

    function openPowerMenu() {
        if (locked) return;
        Haptics.heavy();
        hideOsk();
        powerMenuOpen = true;
    }

    function closePowerMenu() {
        powerMenuOpen = false;
    }

    function back() {
        if (locked) return;
        if (powerMenuOpen) closePowerMenu();
        else if (oskRequested) hideOsk();
        else if (settingsOpen || shadeProgress > 0.02 || recentsOpen) closePanels();
        else if (homePopupOpen) dismissHomePopups();
        else Compositor.back();
    }

    function toggleTile(id) {
        if (!["wifi", "bluetooth", "rotation", "dnd", "nightlight", "autobrightness", "power", "screenshot"].includes(id)) return;
        quickTiles = quickTiles.includes(id) ? quickTiles.filter(tile => tile !== id) : [...quickTiles, id];
    }

    function toList(v) {
        if (!v || typeof v.length !== "number") return [];
        const out = [];
        for (let i = 0; i < v.length; ++i) out.push(v[i]);
        return out;
    }

    function ensureDockInitialized(defaultIds) {
        if (dockCustomized || toList(dockApps).length > 0) return;
        const defaults = toList(defaultIds);
        if (defaults.length === 0) return;
        dockCustomized = true;
        dockApps = defaults.slice(0, maxDockApps);
    }

    function removeAppFromAllFolders(appId) {
        const folders = toList(homeFolders);
        if (!appId || folders.length === 0) return;
        let changed = false;
        const next = [];
        for (let i = 0; i < folders.length; ++i) {
            const f = folders[i];
            const apps = toList(f ? f.apps : null);
            if (apps.includes(appId)) {
                changed = true;
                const filtered = apps.filter(a => a !== appId);
                if (filtered.length > 0) next.push({ id: f.id, name: f.name, apps: filtered });
            } else if (f) {
                next.push(f);
            }
        }
        if (changed) homeFolders = next;
    }

    function pinToDock(id, insertIndex) {
        if (!id) return false;
        const current = toList(dockApps);
        if (current.includes(id)) return false;
        if (current.length >= maxDockApps) return false;
        dockCustomized = true;
        removeAppFromAllFolders(id);
        const order = toList(homeOrder);
        if (order.length > 0) {
            const appKey = "app:" + id;
            if (order.includes(appKey))
                homeOrder = order.filter(k => k !== appKey);
        }
        if (typeof insertIndex === "number" && insertIndex >= 0 && insertIndex <= current.length)
            current.splice(insertIndex, 0, id);
        else
            current.push(id);
        dockApps = current;
        return true;
    }

    function unpinFromDock(id, targetHomeIndex, currentHomeKeys) {
        if (!id) return;
        dockCustomized = true;
        const current = toList(dockApps);
        if (!current.includes(id)) return;
        dockApps = current.filter(appId => appId !== id);
        const keyList = toList(currentHomeKeys);
        if (currentHomeKeys && typeof targetHomeIndex === "number" && targetHomeIndex >= 0) {
            const appKey = "app:" + id;
            const keys = keyList.filter(k => k !== appKey);
            const idx = Math.max(0, Math.min(keys.length, targetHomeIndex));
            keys.splice(idx, 0, appKey);
            homeOrder = keys;
        }
    }

    function moveDockApp(fromIndex, toIndex) {
        const current = toList(dockApps);
        if (fromIndex < 0 || fromIndex >= current.length) return;
        const clampedTo = Math.max(0, Math.min(current.length - 1, toIndex));
        if (fromIndex === clampedTo) return;
        dockCustomized = true;
        const item = current.splice(fromIndex, 1)[0];
        current.splice(clampedTo, 0, item);
        dockApps = current;
    }

    function replaceDockApp(dockIndex, newAppId, currentHomeKeys, sourceHomeIndex) {
        const current = toList(dockApps);
        if (!newAppId || dockIndex < 0 || dockIndex >= current.length) return false;
        const oldId = current[dockIndex];
        if (oldId === newAppId) return true;
        dockCustomized = true;
        removeAppFromAllFolders(newAppId);
        const existingIdx = current.indexOf(newAppId);
        if (existingIdx >= 0) {
            current[dockIndex] = newAppId;
            current[existingIdx] = oldId;
            dockApps = current;
            return true;
        }
        current[dockIndex] = newAppId;
        dockApps = current;
        if (currentHomeKeys) {
            const newKey = "app:" + newAppId;
            const oldKey = "app:" + oldId;
            const keys = toList(currentHomeKeys);
            const pos = (typeof sourceHomeIndex === "number" && sourceHomeIndex >= 0 && sourceHomeIndex < keys.length && keys[sourceHomeIndex] === newKey)
                ? sourceHomeIndex : keys.indexOf(newKey);
            if (pos >= 0) {
                keys[pos] = oldKey;
            } else {
                const filtered = keys.filter(k => k !== newKey && k !== oldKey);
                filtered.push(oldKey);
                homeOrder = filtered;
                return true;
            }
            homeOrder = keys.filter((k, i) => keys.indexOf(k) === i);
        }
        return true;
    }

    function resetDockToDefaults(defaultIds) {
        const next = toList(defaultIds).slice(0, maxDockApps);
        for (let i = 0; i < next.length; ++i) removeAppFromAllFolders(next[i]);
        dockCustomized = true;
        dockApps = next;
    }

    function reorderHomeItems(currentKeys, fromIndex, toIndex) {
        const keys = toList(currentKeys);
        if (keys.length === 0) return;
        if (fromIndex < 0 || fromIndex >= keys.length) return;
        const clampedTo = Math.max(0, Math.min(keys.length - 1, toIndex));
        if (fromIndex === clampedTo) return;
        const item = keys.splice(fromIndex, 1)[0];
        keys.splice(clampedTo, 0, item);
        homeOrder = keys;
    }

    function resetHomeOrder() {
        homeOrder = [];
    }

    function createFolder(name, appId) {
        const folderId = "folder-" + Date.now();
        const curDock = toList(dockApps);
        if (appId && curDock.includes(appId)) {
            dockCustomized = true;
            dockApps = curDock.filter(a => a !== appId);
        }
        const apps = appId ? [appId] : [];
        homeFolders = [...toList(homeFolders), { id: folderId, name: (name || "Folder").trim(), apps }];
        const order = toList(homeOrder);
        if (appId && order.length > 0) {
            const idx = order.indexOf("app:" + appId);
            if (idx >= 0) {
                order[idx] = "folder:" + folderId;
                homeOrder = order;
            }
        }
        return folderId;
    }
    function addAppToFolder(folderId, appId) {
        if (!folderId || !appId) return;
        const curDock = toList(dockApps);
        if (curDock.includes(appId)) {
            dockCustomized = true;
            dockApps = curDock.filter(a => a !== appId);
        }
        homeFolders = toList(homeFolders).map(f => {
            if (f.id !== folderId) return f;
            const apps = toList(f.apps);
            if (apps.includes(appId)) return f;
            return { id: f.id, name: f.name, apps: [...apps, appId] };
        });
    }
    function removeAppFromFolder(folderId, appId) {
        homeFolders = toList(homeFolders).map(f => {
            if (f.id !== folderId) return f;
            const apps = toList(f.apps).filter(a => a !== appId);
            return { id: f.id, name: f.name, apps };
        }).filter(f => f.apps.length > 0);
    }
    function renameFolder(folderId, newName) {
        const clean = (newName || "").trim();
        if (!clean) return;
        homeFolders = toList(homeFolders).map(f => f.id === folderId
            ? { id: f.id, name: clean, apps: toList(f.apps) } : f);
    }
    function deleteFolder(folderId) {
        homeFolders = toList(homeFolders).filter(f => f.id !== folderId);
        const order = toList(homeOrder);
        if (order.length > 0) {
            const key = "folder:" + folderId;
            if (order.includes(key))
                homeOrder = order.filter(k => k !== key);
        }
    }

    onRecentsOpenChanged: recentsSpring.animateTo(recentsOpen && !locked ? 1 : 0, 0)
    onSettingsOpenChanged: settingsSpring.animateTo(settingsOpen && !settingsWindow && !locked ? 1 : 0, 0)
    onLockedChanged: if (locked) {
        closePanels();
        resetAppSwipe();
        shadeSpring.snapTo(0);
        shadeOvershootSpring.snapTo(0);
        recentsSpring.snapTo(0);
        oskSpring.snapTo(0);
        settingsSpring.snapTo(0);
        backDragging = false;
        backProgress = 0;
        backDistance = 0;
    }

    // Material 3 Expressive / AOSP SpringForce drivers
    AndroidSpring {
        id: shadeSpring
        stiffness: Theme.springDefaultSpatialK
        dampingRatio: Theme.springDefaultSpatialD
        minValue: 0
        maxValue: 1.04
    }
    AndroidSpring {
        id: shadeOvershootSpring
        stiffness: 520
        dampingRatio: 0.72
        minValue: 0
        maxValue: 64
        epsilon: 0.25
        velocityEpsilon: 1.5
    }
    AndroidSpring {
        id: recentsSpring
        stiffness: 460
        dampingRatio: 0.84
        minValue: 0
        maxValue: 1.05
    }
    AndroidSpring {
        id: oskSpring
        stiffness: 780
        dampingRatio: 1.0
        epsilon: 0.008
        velocityEpsilon: 0.05
        minValue: 0
        maxValue: 1.02
    }
    AndroidSpring {
        id: settingsSpring
        stiffness: 480
        dampingRatio: 0.86
        minValue: 0
        maxValue: 1.04
    }
    AndroidSpring {
        id: appSwipeScaleSpring
        value: 1
        target: 1
        stiffness: 560
        dampingRatio: 0.86
        minValue: 0.20
        maxValue: 1.06
        epsilon: 0.004
        velocityEpsilon: 0.03
        onFinished: {
            if (root.appSwipePhase === "settling_cancel" || root.appSwipePhase === "settling_recents")
                root.resetAppSwipe();
        }
    }
    AndroidSpring {
        id: appSwipeXSpring
        stiffness: 520
        dampingRatio: 0.86
        epsilon: 0.5
        velocityEpsilon: 4
    }
    AndroidSpring {
        id: appSwipeYSpring
        stiffness: 520
        dampingRatio: 0.86
        epsilon: 0.5
        velocityEpsilon: 4
    }
    AndroidSpring {
        id: appSwipeAlphaSpring
        stiffness: 520
        dampingRatio: 1.0
        minValue: 0
        maxValue: 1
        epsilon: 0.01
        velocityEpsilon: 0.05
        onFinished: {
            if (root.appSwipePhase === "settling_home")
                root.resetAppSwipe();
        }
    }
    AndroidSpring {
        id: appSwipePeekSpring
        stiffness: 480
        dampingRatio: 0.84
        minValue: 0
        maxValue: 1.04
    }
    AndroidSpring {
        id: appSwipeBackdropSpring
        stiffness: 680
        dampingRatio: 1.0
        minValue: 0
        maxValue: 1
    }

    FileView {
        path: Quickshell.statePath("state.json")
        printErrors: false
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: saved
            property string wallpaper: ""
            property string weatherLocation: ""
            property bool rotationLocked: false
            property var dockApps: []
            property bool dockCustomized: false
            property var homeOrder: []
            property var homeFolders: []
            property var quickTiles: ["wifi", "bluetooth", "rotation", "dnd", "nightlight", "autobrightness", "power", "screenshot"]
            property bool keyHaptics: true
            property bool uiHaptics: true
            property int hapticStrength: 70
            property string navMode: "gesture"
            property bool lockNotifications: true
            property bool oskSplitMode: false
            property bool showRefreshRate: false
            property int screenTimeout: 120 // seconds, 0 = never
            property bool reduceMotion: false
            property real fontScale: 1.0
        }
    }

    PersistentProperties {
        id: lockState
        reloadableId: "tablet-lock"
        property bool locked: false
    }
    LockScreen {
        id: locker
        state: root
    }
}
