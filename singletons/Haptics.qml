pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool isolated: Quickshell.env("TABLET_M3_ISOLATED") === "1"
    readonly property string binary: {
        const dataHome = Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share");
        return dataHome + "/tablet-m3/runtime/usr/bin/tablet-m3-haptics";
    }
    readonly property int strength: ShellState.hapticStrength
    readonly property bool keyEnabled: ShellState.keyHaptics && strength > 0
    readonly property bool uiEnabled: ShellState.uiHaptics && strength > 0
    property int restartBackoffMs: 500

    function send(cmd: string): void {
        if (isolated || !cmd) return;
        if (!worker.running) {
            if (!restartTimer.running) worker.running = true;
            if (!worker.running) return;
            worker.write("strength " + strength + "\n");
        }
        worker.write(cmd + "\n");
    }

    function keyTap(): void { if (keyEnabled) send("key"); }
    function modTap(): void { if (keyEnabled) send("mod"); }
    function uiTick(): void { if (uiEnabled) send("tick"); }
    function heavy(): void { if (uiEnabled) send("heavy"); }
    function rescan(): void { if (!isolated && worker.running) worker.write("rescan\n"); }
    function test(): void {
        if (strength > 0) send("mod");
    }

    onStrengthChanged: {
        if (worker.running) worker.write("strength " + strength + "\n");
    }

    Connections {
        target: ShellState
        function onLockedChanged() {
            if (!ShellState.locked) root.rescan();
        }
    }

    Timer {
        id: restartTimer
        interval: root.restartBackoffMs
        onTriggered: {
            if (!root.isolated && !worker.running) worker.running = true;
        }
    }

    Process {
        id: worker
        command: [root.binary]
        stdinEnabled: true
        running: !root.isolated
        onStarted: {
            root.restartBackoffMs = 500;
            write("strength " + root.strength + "\n");
        }
        onExited: {
            if (!root.isolated) {
                restartTimer.interval = root.restartBackoffMs;
                root.restartBackoffMs = Math.min(5000, root.restartBackoffMs * 2);
                restartTimer.restart();
            }
        }
    }
}
