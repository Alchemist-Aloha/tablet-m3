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
    property alias homeFolders: saved.homeFolders
    property alias quickTiles: saved.quickTiles
    property alias keyHaptics: saved.keyHaptics
    property alias uiHaptics: saved.uiHaptics
    property alias hapticStrength: saved.hapticStrength
    property alias navMode: saved.navMode
    property alias lockNotifications: saved.lockNotifications

    property real backProgress: 0
    property real backDistance: 0
    property bool backDragging: false
    property bool backRight: false
    property real backY: 0.5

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
        recentsOpen = false;
        settingsOpen = false;
        settingsWindow = false;
        hideOsk();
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

    function back() {
        if (locked) return;
        if (oskRequested) hideOsk();
        else if (settingsOpen || shadeProgress > 0.02 || recentsOpen) closePanels();
        else Compositor.back();
    }

    function toggleTile(id) {
        if (!["wifi", "bluetooth", "rotation", "dnd", "nightlight", "autobrightness", "power", "screenshot"].includes(id)) return;
        quickTiles = quickTiles.includes(id) ? quickTiles.filter(tile => tile !== id) : [...quickTiles, id];
    }

    function pinToDock(id) {
        if (!id || dockApps.includes(id)) return;
        if (dockApps.length >= 7) return;
        dockApps = [...dockApps, id];
    }
    function unpinFromDock(id) {
        dockApps = dockApps.filter(appId => appId !== id);
    }

    function createFolder(name, appId) {
        const folderId = "folder-" + Date.now();
        const apps = appId ? [appId] : [];
        homeFolders = [...homeFolders, { id: folderId, name: (name || "Folder").trim(), apps }];
        return folderId;
    }
    function addAppToFolder(folderId, appId) {
        if (!folderId || !appId) return;
        homeFolders = homeFolders.map(f => {
            if (f.id !== folderId) return f;
            const apps = Array.isArray(f.apps) ? f.apps : [];
            if (apps.includes(appId)) return f;
            return { id: f.id, name: f.name, apps: [...apps, appId] };
        });
    }
    function removeAppFromFolder(folderId, appId) {
        homeFolders = homeFolders.map(f => {
            if (f.id !== folderId) return f;
            const apps = (Array.isArray(f.apps) ? f.apps : []).filter(a => a !== appId);
            return { id: f.id, name: f.name, apps };
        }).filter(f => f.apps.length > 0);
    }
    function renameFolder(folderId, newName) {
        const clean = (newName || "").trim();
        if (!clean) return;
        homeFolders = homeFolders.map(f => f.id === folderId
            ? { id: f.id, name: clean, apps: f.apps } : f);
    }
    function deleteFolder(folderId) {
        homeFolders = homeFolders.filter(f => f.id !== folderId);
    }

    onRecentsOpenChanged: recentsSpring.animateTo(recentsOpen && !locked ? 1 : 0, 0)
    onSettingsOpenChanged: settingsSpring.animateTo(settingsOpen && !settingsWindow && !locked ? 1 : 0, 0)
    onLockedChanged: if (locked) {
        closePanels();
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
            property var homeFolders: []
            property var quickTiles: ["wifi", "bluetooth", "rotation", "dnd", "nightlight", "autobrightness", "power", "screenshot"]
            property bool keyHaptics: true
            property bool uiHaptics: true
            property int hapticStrength: 70
            property string navMode: "gesture"
            property bool lockNotifications: true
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
