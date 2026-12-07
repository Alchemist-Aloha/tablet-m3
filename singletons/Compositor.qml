pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire

Singleton {
    id: root
    readonly property var workspace: Hyprland.focusedWorkspace
    readonly property bool onHome: !workspace || workspace.toplevels.values.length === 0
    readonly property string outputName: Hyprland.focusedMonitor?.name ?? ""
    readonly property string panelOutput: Quickshell.env("TABLET_M3_ROTATION_OUTPUT") ||
        Hyprland.monitors.values.find(output => /^(DSI|eDP)/i.test(output.name))?.name || root.outputName || "DSI-1"
    readonly property int panelTransform: {
        const mon = Hyprland.monitors.values.find(m => m.name === panelOutput);
        return mon && mon.lastIpcObject && mon.lastIpcObject.transform !== undefined
            ? Number(mon.lastIpcObject.transform) : -1;
    }
    readonly property var sinkAudio: Pipewire.defaultAudioSink?.audio ?? null
    readonly property bool audioReady: sinkAudio !== null
    readonly property real volume: sinkAudio?.volume ?? 0
    readonly property bool muted: sinkAudio?.muted ?? false
    property real brightness: -1
    property bool wifiEnabled: false
    property bool bluetoothEnabled: false
    property string networkLabel: ""
    property string powerProfile: ""
    property bool chargeLimitSupported: false
    property bool chargeLimitEnabled: false
    property int chargeLimitStart: 0
    property int chargeLimitEnd: 0
    property bool chargeLimitBusy: false
    property string chargeLimitError: ""
    property bool nightLightEnabled: false
    property bool autoBrightnessEnabled: true
    property var wifiNetworks: []
    property bool wifiScanning: false
    property string wifiError: ""
    property var bluetoothDevices: []
    property bool btScanning: false
    property string btError: ""
    property int decorationGaps: 0
    property bool decorationBlur: true
    property string settingsError: ""
    property string pendingWallpaper: ""
    readonly property string helper: Quickshell.shellDir + "/bin/tablet-m3-control"
    readonly property string rotateWatcher: Quickshell.shellDir + "/bin/tablet-m3-rotate"
    readonly property string sleepWatcher: Quickshell.shellDir + "/bin/tablet-m3-sleep-watch"
    property var keyQueue: []
    property int rotationBackoffMs: 1000

    function goHome() {
        ShellState.closePanels();
        goHomeFromSwipe();
    }

    function goHomeFromSwipe() {
        if (onHome) return;
        if (Hyprland.usingLua)
            Hyprland.dispatch('hl.dsp.focus({workspace = "empty"})');
        else
            Hyprland.dispatch("workspace empty");
    }

    function back() { key("Left", "alt"); }
    function key(keysym, modifiers) {
        if (ShellState.locked || typeof keysym !== "string" || !keysym) return;
        const command = ["wtype"];
        const mods = typeof modifiers === "string" && modifiers.length ? modifiers.split("+").filter(Boolean) : [];
        for (let i = 0; i < mods.length; ++i) command.push("-M", mods[i]);
        command.push("-k", keysym);
        for (let i = mods.length - 1; i >= 0; --i) command.push("-m", mods[i]);
        enqueueKey(command);
    }
    function typeText(text) {
        if (ShellState.locked || typeof text !== "string" || !text) return;
        enqueueKey(["wtype", "--", text]);
    }
    function toggleInputMethod() {
        if (ShellState.locked) return;
        Quickshell.execDetached(["bash", helper, "im-toggle"]);
    }
    function enqueueKey(command) {
        if (keys.running || keyQueue.length) {
            if (keyQueue.length >= 64) keyQueue.shift();
            keyQueue.push(command);
        } else {
            keysWatchdog.restart();
            keys.exec(command);
        }
    }

    onOutputNameChanged: {
        if (rotation.running || outputName) syncRotation();
        syncTouchOrientation();
    }
    onPanelTransformChanged: {
        if (panelTransform >= 0) syncTouchOrientation();
    }

    function syncTouchOrientation() {
        if (Quickshell.env("TABLET_M3_ISOLATED") === "1" || touchSync.running) return;
        touchSync.exec(["bash", helper, "sync-touch", panelOutput]);
    }

    function rotateStep() {
        if (ShellState.locked || config.running) return;
        settingsError = "";
        configWatchdog.restart();
        config.exec(["bash", helper, "rotate-step", panelOutput]);
    }

    function requestLock() {
        keyQueue = [];
        ShellState.locked = true;
    }

    function setVolume(level) {
        if (sinkAudio) sinkAudio.volume = Math.max(0, Math.min(1, level));
    }
    function toggleMute() { if (sinkAudio) sinkAudio.muted = !sinkAudio.muted; }

    function setBrightness(level) {
        if (brightness < 0) return;
        const clamped = Math.max(0.01, Math.min(1, level));
        brightness = clamped;
        brightnessWatchdog.restart();
        brightnessSet.exec(["bash", helper, "brightness", String(Math.max(1, Math.min(100, Math.round(clamped * 100))))]);
    }
    function toggleWifi() {
        if (radio.running) return;
        radioWatchdog.restart();
        radio.exec(["nmcli", "radio", "wifi", wifiEnabled ? "off" : "on"]);
    }
    function toggleBluetooth() {
        if (radio.running) return;
        radioWatchdog.restart();
        radio.exec(["bluetoothctl", "power", bluetoothEnabled ? "off" : "on"]);
    }

    function refreshWifiList(rescan = false) {
        if (wifiListProc.running) return;
        wifiError = "";
        wifiScanning = true;
        wifiListProc.exec(["bash", helper, "wifi-list", rescan ? "yes" : "no"]);
    }
    function connectWifi(ssid, password = "") {
        if (!ssid || wifiActionProc.running) return;
        wifiError = "";
        wifiScanning = true;
        const cmd = ["bash", helper, "wifi-connect", ssid];
        if (password && password.length) cmd.push(password);
        wifiActionWatchdog.restart();
        wifiActionProc.exec(cmd);
    }
    function disconnectWifi() {
        if (wifiActionProc.running) return;
        wifiError = "";
        wifiActionWatchdog.restart();
        wifiActionProc.exec(["bash", helper, "wifi-disconnect"]);
    }

    function refreshBluetoothList() {
        if (btListProc.running) return;
        btError = "";
        btListProc.exec(["bash", helper, "bt-list"]);
    }
    function scanBluetooth() {
        if (btScanProc.running) return;
        btError = "";
        btScanning = true;
        btScanProc.exec(["bash", helper, "bt-scan"]);
    }
    function toggleBluetoothDevice(mac, currentlyConnected) {
        if (!mac || btActionProc.running) return;
        btError = "";
        btActionWatchdog.restart();
        btActionProc.exec(["bash", helper, currentlyConnected ? "bt-disconnect" : "bt-connect", mac]);
    }

    function toggleNightLight() {
        const next = !nightLightEnabled;
        nightLightEnabled = next;
        nightLightProc.exec(["bash", helper, "nightlight", next ? "on" : "off"]);
    }
    function toggleAutoBrightness() {
        const next = !autoBrightnessEnabled;
        autoBrightnessEnabled = next;
        autoBrightProc.exec(["bash", helper, "autobrightness", "toggle"]);
    }

    function cyclePowerProfile() {
        const order = ["power-saver", "balanced", "performance"];
        const idx = order.indexOf(powerProfile);
        const next = order[(idx + 1) % order.length];
        powerProfile = next;
        powerProfileProc.exec(["bash", helper, "power-profile", next]);
    }

    function applyChargeLimitOutput(raw) {
        const parts = raw.trim().split(/\s+/);
        if (parts.length < 1) return;
        const state = parts[0];
        if (state === "on" || state === "off") {
            chargeLimitSupported = true;
            chargeLimitEnabled = (state === "on");
            chargeLimitStart = parseInt(parts[1], 10) || 0;
            chargeLimitEnd = parseInt(parts[2], 10) || 0;
        } else if (state === "unsupported") {
            chargeLimitSupported = false;
            chargeLimitEnabled = false;
            chargeLimitStart = 0;
            chargeLimitEnd = 0;
        }
    }
    function refreshChargeLimit() {
        if (chargeLimitSetProc.running || chargeLimitStatusProc.running) return;
        chargeLimitStatusProc.exec(["bash", helper, "charge-limit", "status"]);
    }
    function setChargeLimit(enabled) {
        if (!chargeLimitSupported || chargeLimitSetProc.running) return;
        const next = !!enabled;
        chargeLimitError = "";
        chargeLimitBusy = true;
        chargeLimitEnabled = next;
        chargeLimitWatchdog.restart();
        chargeLimitSetProc.exec(["bash", helper, "charge-limit", next ? "on" : "off"]);
    }
    function toggleChargeLimit() {
        setChargeLimit(!chargeLimitEnabled);
    }

    function takeScreenshot() {
        ShellState.closePanels();
        Quickshell.execDetached(["bash", helper, "screenshot"]);
    }

    function powerAction(action) {
        if (ShellState.locked) return;
        ShellState.closePanels();
        if (action === "screen-off")
            Quickshell.execDetached(["bash", helper, "dpms", "off", panelOutput]);
        else
            Quickshell.execDetached(["bash", helper, "power", action]);
    }

    function hyprToplevelFor(toplevel) {
        if (!toplevel) return null;
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; ++i) {
            if (list[i].wayland === toplevel) return list[i];
        }
        return null;
    }
    function currentActiveToplevel() {
        if (ToplevelManager.activeToplevel) return ToplevelManager.activeToplevel;
        if (Hyprland.activeToplevel && Hyprland.activeToplevel.wayland) return Hyprland.activeToplevel.wayland;
        const ws = Hyprland.focusedWorkspace;
        if (ws && ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0) {
            const last = ws.toplevels.values[ws.toplevels.values.length - 1];
            if (last && last.wayland) return last.wayland;
        }
        return null;
    }
    function addressForToplevel(toplevel) {
        const ht = hyprToplevelFor(toplevel);
        if (!ht || !ht.address) return "";
        return ht.address.startsWith("0x") ? ht.address : ("0x" + ht.address);
    }
    function isToplevelFloating(toplevel) {
        const ht = hyprToplevelFor(toplevel);
        return !!(ht && ht.lastIpcObject && ht.lastIpcObject.floating);
    }
    function splitPairToplevels(tlA, tlB) {
        const a = addressForToplevel(tlA);
        const b = addressForToplevel(tlB);
        if (!a || !b || a === b) return;
        ShellState.closePanels();
        Quickshell.execDetached(["bash", helper, "split-pair", a, b]);
    }
    function toggleFloatToplevel(tl) {
        const a = addressForToplevel(tl);
        if (!a) return;
        Quickshell.execDetached(["bash", helper, "toggle-float", a]);
    }
    function activateToplevel(tl) {
        if (!tl) return;
        const ht = hyprToplevelFor(tl);
        const wsName = ht && ht.workspace ? (ht.workspace.name || "") : "";
        if (wsName.startsWith("special:")) {
            const addr = addressForToplevel(tl);
            if (addr) {
                Quickshell.execDetached(["bash", helper, "focus-window", addr]);
                return;
            }
        }
        tl.activate();
    }
    function launchApp(entry) {
        if (!entry) return;
        if (entry.runInTerminal) {
            const args = entry.command;
            if (!args || args.length === 0) return;
            const command = ["bash", helper, "run-terminal", entry.name || "", entry.workingDirectory || "", "--"];
            for (let i = 0; i < args.length; i++) command.push(args[i]);
            Quickshell.execDetached({ command, workingDirectory: entry.workingDirectory });
        } else {
            entry.execute();
        }
    }

    function setRotationLocked(locked) { ShellState.rotationLocked = locked; }
    function syncRotation() {
        rotationRestart.stop();
        if (Quickshell.env("TABLET_M3_ISOLATED") === "1") return;
        const shouldRun = !ShellState.rotationLocked && rotation.command.length > 0;
        if (shouldRun) {
            rotationLockProc.exec(["bash", helper, "rotation-lock", "off"]);
        } else {
            if (rotation.running) rotation.running = false;
            rotationLockProc.exec(["bash", helper, "rotation-lock", "on"]);
            syncTouchOrientation();
        }
    }

    function outputScale(screenName) {
        return Hyprland.monitors.values.find(monitor => monitor.name === screenName)?.scale ?? 1;
    }
    function outputRefreshRate(screenName) {
        const mon = Hyprland.monitors.values.find(monitor => monitor.name === screenName);
        return mon && mon.lastIpcObject && mon.lastIpcObject.refreshRate ? Math.round(mon.lastIpcObject.refreshRate) : 0;
    }
    function setRefreshRate(screenName, hz) {
        if (!screenName || !Number.isFinite(hz) || hz < 24 || hz > 240 || config.running) return;
        settingsError = "";
        configWatchdog.restart();
        config.exec(["bash", helper, "refresh", screenName, String(hz)]);
    }
    function nextScale(screenName, current, larger) {
        if (!screenName || current <= 0) return current;
        if (screenName === "DSI-1") {
            const steps = [1, 4 / 3, 1.6, 2, 16 / 7, 8 / 3];
            if (larger) return steps.find(step => step > current + 0.005) ?? current;
            for (let i = steps.length - 1; i >= 0; --i)
                if (steps[i] < current - 0.005) return steps[i];
            return current;
        }
        return larger ? Math.min(2.5, (Math.floor(current * 4) + 1) / 4)
                      : Math.max(1, (Math.ceil(current * 4) - 1) / 4);
    }
    function setScale(screenName, scale) {
        if (!screenName || !Number.isFinite(scale) || scale < 1 || scale > 4 || config.running) return;
        settingsError = "";
        configWatchdog.restart();
        config.exec(["bash", helper, "scale", screenName, String(scale)]);
    }
    function setDecoration(gaps, blur) {
        if (!Number.isInteger(gaps) || gaps < 0 || gaps > 32 || config.running) return;
        settingsError = "";
        configWatchdog.restart();
        config.exec(["bash", helper, "decoration", String(gaps), blur ? "true" : "false"]);
    }
    function setWallpaper(path) {
        if (!path || palette.running) return;
        settingsError = "";
        pendingWallpaper = path;
        palette.exec(["bash", helper, "palette", path, Quickshell.stateDir]);
    }
    function modeNoctalia() {
        if (!ShellState.locked) {
            settingsError = "";
            Quickshell.execDetached(["bash", Quickshell.shellDir + "/bin/tablet-m3-mode", "noctalia"]);
        }
    }

    PwObjectTracker { objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : [] }

    Connections {
        target: ShellState
        function onRotationLockedChanged() { root.syncRotation(); }
        function onLockedChanged() {
            if (!ShellState.locked) {
                Hyprland.refreshMonitors();
                root.syncTouchOrientation();
            }
        }
    }

    // Synchronizes $state_dir/rotation-locked and cleans up any orphaned rotate watcher
    Process {
        id: rotationLockProc
        onExited: {
            if (!ShellState.rotationLocked && Quickshell.env("TABLET_M3_ISOLATED") !== "1" && rotation.command.length > 0) {
                if (!rotation.running) rotation.running = true;
            }
        }
    }

    // Verified, retry-safe accelerometer watcher (replaces unverified iio-hyprland)
    Process {
        id: rotation
        command: Quickshell.env("TABLET_M3_ISOLATED") !== "1" && root.panelOutput
            ? ["bash", root.rotateWatcher, root.panelOutput] : []
        onStarted: root.rotationBackoffMs = 1000
        onExited: {
            if (!ShellState.rotationLocked && Quickshell.env("TABLET_M3_ISOLATED") !== "1" && command.length > 0) {
                rotationRestart.interval = root.rotationBackoffMs;
                root.rotationBackoffMs = Math.min(8000, root.rotationBackoffMs * 2);
                rotationRestart.restart();
            }
        }
        onCommandChanged: {
            if (running) running = false;
            root.syncRotation();
        }
    }
    Timer {
        id: rotationRestart
        interval: 1000
        onTriggered: if (!ShellState.rotationLocked && !rotation.running && rotation.command.length > 0) rotation.running = true
    }

    // Resume watcher: wakes DSI-1 DPMS, re-syncs touch orientation, and rescans haptics after s2idle
    Process {
        id: sleepWatch
        command: Quickshell.env("TABLET_M3_ISOLATED") !== "1" && root.panelOutput
            ? ["bash", root.sleepWatcher, root.panelOutput] : []
        running: command.length > 0
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() === "resumed") {
                    Hyprland.refreshMonitors();
                    root.syncTouchOrientation();
                    Haptics.rescan();
                }
            }
        }
        onExited: {
            if (Quickshell.env("TABLET_M3_ISOLATED") !== "1" && command.length > 0)
                sleepWatchRestart.restart();
        }
    }
    Timer {
        id: sleepWatchRestart
        interval: 2000
        onTriggered: if (!sleepWatch.running && sleepWatch.command.length > 0) sleepWatch.running = true
    }

    // Hold logind's handle-power-key inhibitor while Tablet M3 is active so Hyprland receives
    // both press and release of XF86PowerOff (enabling short-press sleep/DPMS and long-press
    // power menu on both battery and charger). Released automatically when Tablet M3 exits.
    Process {
        id: powerKeyInhibit
        command: Quickshell.env("TABLET_M3_ISOLATED") !== "1"
            ? ["systemd-inhibit", "--what=handle-power-key", "--who=tablet-m3", "--mode=block",
               "--why=Tablet M3 handles short and long press of the power button", "sleep", "infinity"]
            : []
        running: command.length > 0
        onExited: {
            if (Quickshell.env("TABLET_M3_ISOLATED") !== "1" && command.length > 0)
                powerKeyInhibitRestart.restart();
        }
    }
    Timer {
        id: powerKeyInhibitRestart
        interval: 2000
        onTriggered: if (!powerKeyInhibit.running && powerKeyInhibit.command.length > 0) powerKeyInhibit.running = true
    }

    Process { id: touchSync }

    // Key injection process with 2.2s hang watchdog
    Process {
        id: keys
        onExited: {
            keysWatchdog.stop();
            if (!ShellState.locked && root.keyQueue.length) {
                keysWatchdog.restart();
                exec(root.keyQueue.shift());
            }
        }
    }
    Timer {
        id: keysWatchdog
        interval: 2200
        onTriggered: {
            if (keys.running) {
                keys.running = false;
            }
        }
    }

    Process {
        id: palette
        stderr: StdioCollector { id: paletteError }
        onExited: (code) => {
            if (code === 0) ShellState.wallpaper = root.pendingWallpaper;
            else root.settingsError = paletteError.text.trim() || "Matugen could not read the wallpaper.";
            root.pendingWallpaper = "";
        }
    }
    Process {
        id: config
        stdout: StdioCollector { id: configOutput }
        stderr: StdioCollector { id: configError }
        onExited: (code) => {
            configWatchdog.stop();
            if (code !== 0) root.settingsError = configError.text.trim() || "Hyprland rejected the change.";
            else {
                Hyprland.refreshMonitors();
                const values = configOutput.text.trim().split(" ");
                if (values.length === 2) {
                    root.decorationGaps = Number(values[0]);
                    root.decorationBlur = values[1] === "true";
                }
            }
        }
    }
    Timer {
        id: configWatchdog
        interval: 8000
        onTriggered: if (config.running) { config.running = false; root.settingsError = "Display change timed out."; }
    }

    Process {
        id: radio
        onExited: { radioWatchdog.stop(); radios.running = true; }
    }
    Timer {
        id: radioWatchdog
        interval: 8000
        onTriggered: if (radio.running) radio.running = false
    }

    Process {
        id: brightnessSet
        onExited: { brightnessWatchdog.stop(); backlight.running = true; }
    }
    Timer {
        id: brightnessWatchdog
        interval: 5000
        onTriggered: if (brightnessSet.running) brightnessSet.running = false
    }

    Process {
        id: powerProfileProc
        stdout: StdioCollector {
            onStreamFinished: {
                const value = text.trim();
                if (value) root.powerProfile = value;
            }
        }
    }
    Process {
        id: chargeLimitStatusProc
        stdout: StdioCollector {
            onStreamFinished: root.applyChargeLimitOutput(text)
        }
    }
    Process {
        id: chargeLimitSetProc
        stdout: StdioCollector { id: chargeLimitSetOut }
        stderr: StdioCollector { id: chargeLimitSetErr }
        onExited: (code) => {
            chargeLimitWatchdog.stop();
            root.chargeLimitBusy = false;
            if (code === 0) {
                root.applyChargeLimitOutput(chargeLimitSetOut.text);
            } else {
                root.chargeLimitError = chargeLimitSetErr.text.trim() || "Could not update charge limit.";
                root.refreshChargeLimit();
            }
        }
    }
    Timer {
        id: chargeLimitWatchdog
        interval: 6000
        onTriggered: {
            if (chargeLimitSetProc.running) {
                chargeLimitSetProc.running = false;
                root.chargeLimitBusy = false;
                root.chargeLimitError = "Charge limit request timed out.";
                root.refreshChargeLimit();
            }
        }
    }
    Process {
        id: nightLightProc
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v === "on" || v === "off") root.nightLightEnabled = (v === "on");
            }
        }
    }
    Process {
        id: autoBrightProc
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v === "on" || v === "off") root.autoBrightnessEnabled = (v === "on");
            }
        }
    }
    Process {
        id: wifiListProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(Boolean);
                const list = [];
                for (const line of lines) {
                    const parts = line.split("\t");
                    if (parts.length >= 5) {
                        list.push({
                            connected: parts[0] === "1",
                            signal: parseInt(parts[1], 10) || 0,
                            security: parts[2] || "",
                            saved: parts[3] === "1",
                            ssid: parts.slice(4).join("\t")
                        });
                    } else if (parts.length >= 4) {
                        list.push({
                            connected: parts[0] === "1",
                            signal: parseInt(parts[1], 10) || 0,
                            security: parts[2] || "",
                            saved: false,
                            ssid: parts.slice(3).join("\t")
                        });
                    }
                }
                root.wifiNetworks = list;
            }
        }
        onExited: root.wifiScanning = false
    }
    Process {
        id: wifiActionProc
        stderr: StdioCollector { id: wifiActErr }
        onExited: (code) => {
            wifiActionWatchdog.stop();
            root.wifiScanning = false;
            if (code !== 0) root.wifiError = wifiActErr.text.trim() || "Could not connect to Wi-Fi network.";
            radios.running = true;
            root.refreshWifiList(false);
        }
    }
    Timer {
        id: wifiActionWatchdog
        interval: 15000
        onTriggered: if (wifiActionProc.running) { wifiActionProc.running = false; root.wifiScanning = false; root.wifiError = "Wi-Fi connection timed out."; }
    }

    Process {
        id: btListProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(Boolean);
                const list = [];
                for (const line of lines) {
                    const parts = line.split("\t");
                    if (parts.length >= 3) {
                        list.push({
                            connected: parts[0] === "1",
                            mac: parts[1],
                            name: parts.slice(2).join("\t")
                        });
                    }
                }
                root.bluetoothDevices = list;
            }
        }
    }
    Process {
        id: btScanProc
        onExited: {
            root.btScanning = false;
            root.refreshBluetoothList();
        }
    }
    Process {
        id: btActionProc
        stderr: StdioCollector { id: btActErr }
        onExited: (code) => {
            btActionWatchdog.stop();
            if (code !== 0) root.btError = btActErr.text.trim() || "Bluetooth action failed.";
            root.refreshBluetoothList();
        }
    }
    Timer {
        id: btActionWatchdog
        interval: 12000
        onTriggered: if (btActionProc.running) { btActionProc.running = false; root.btError = "Bluetooth request timed out."; }
    }

    Process {
        id: backlight
        command: ["brightnessctl", "-m", "-c", "backlight", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const percent = text.split(",")[3];
                root.brightness = percent?.endsWith("%") ? parseFloat(percent) / 100 : -1;
            }
        }
    }
    Process {
        id: radios
        command: ["bash", root.helper, "radios"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [wifi, bluetooth, ...label] = text.trim().split("\n");
                root.wifiEnabled = wifi === "enabled";
                root.bluetoothEnabled = bluetooth === "on";
                root.networkLabel = label.join("\n") || (root.wifiEnabled ? "Wi-Fi disconnected" : "Offline");
            }
        }
    }
    Timer {
        interval: 1500; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!brightnessSet.running) backlight.running = true
    }
    Timer {
        interval: 6000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            if (!radio.running) radios.running = true;
            if (!powerProfileProc.running) powerProfileProc.exec(["bash", root.helper, "power-profile"]);
            if (!autoBrightProc.running) autoBrightProc.exec(["bash", root.helper, "autobrightness", "status"]);
            root.refreshChargeLimit();
        }
    }
    // Lightweight self-healing display <-> touch transform integrity check (every 10s)
    Timer {
        interval: 10000; repeat: true; running: true
        onTriggered: root.syncTouchOrientation()
    }
    Component.onCompleted: {
        config.exec(["bash", helper, "read-decoration"]);
        nightLightProc.exec(["bash", helper, "nightlight", "status"]);
        autoBrightProc.exec(["bash", helper, "autobrightness", "status"]);
        refreshChargeLimit();
        syncTouchOrientation();
        syncRotation();
    }
}
