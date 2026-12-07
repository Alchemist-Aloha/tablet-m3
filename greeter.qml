import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import Quickshell.Services.UPower
import Quickshell.Wayland
import "components"
import "singletons"

Scope {
    id: root

    property var users: []
    property int selectedUserIndex: 0
    property var sessions: []
    property int selectedSessionIndex: 0

    property bool showKeys: true
    property bool showPassword: false
    property bool echoResponse: false
    property bool awaitingResponse: false
    property bool busy: false
    property string promptText: qsTr("Password")
    property string errorMessage: ""
    property string statusMessage: ""
    property string pendingPassword: ""
    property string passwordText: ""
    signal passwordCleared()

    readonly property string selectedUser: {
        if (selectedUserIndex >= 0 && selectedUserIndex < users.length)
            return users[selectedUserIndex].name || "";
        return "";
    }
    readonly property string selectedUserFullName: {
        if (selectedUserIndex >= 0 && selectedUserIndex < users.length)
            return users[selectedUserIndex].fullName || users[selectedUserIndex].name || "";
        return "";
    }
    readonly property var selectedSession: {
        if (selectedSessionIndex >= 0 && selectedSessionIndex < sessions.length)
            return sessions[selectedSessionIndex];
        return null;
    }

    readonly property int batteryPercent: {
        const dev = UPower.displayDevice;
        if (!dev || !dev.ready || !dev.isPresent) return -1;
        return Math.round(dev.percentage * 100);
    }
    readonly property bool batteryCharging: {
        const dev = UPower.displayDevice;
        return !!dev && dev.state === UPowerDeviceState.Charging;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // Discover regular login users (/etc/passwd) and Wayland/X11 sessions (/usr/share/wayland-sessions).
    Process {
        id: discoverProc
        running: true
        command: [
            "bash", "-c",
            "jq -cn " +
            "--argjson users \"$(awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ { " +
            "  g = $5; sub(/,.*/, \"\", g); if (g == \"\") g = $1; " +
            "  printf \"%s\\t%s\\n\", $1, g " +
            "}' /etc/passwd | jq -Rsc 'split(\"\\n\") | map(select(length > 0) | split(\"\\t\") | {name: .[0], fullName: .[1]})')\" " +
            "--argjson sessions \"$(" +
            "  for dir_type in '/usr/share/wayland-sessions:wayland' '/usr/share/xsessions:x11'; do " +
            "    dir=${dir_type%%:*}; stype=${dir_type##*:}; " +
            "    [[ -d $dir ]] || continue; " +
            "    for f in \"$dir\"/*.desktop; do " +
            "      [[ -r $f ]] || continue; " +
            "      name=''; exec_cmd=''; try_exec=''; desktop_names=''; hidden=''; nodisplay=''; in_entry=0; " +
            "      while IFS= read -r line; do " +
            "        case $line in " +
            "          '[Desktop Entry]') in_entry=1; continue ;; " +
            "          '['*) in_entry=0; continue ;; " +
            "        esac; " +
            "        ((in_entry)) || continue; " +
            "        case $line in " +
            "          Name=*) [[ -z $name ]] && name=${line#Name=} ;; " +
            "          Exec=*) [[ -z $exec_cmd ]] && exec_cmd=${line#Exec=} ;; " +
            "          TryExec=*) [[ -z $try_exec ]] && try_exec=${line#TryExec=} ;; " +
            "          DesktopNames=*) [[ -z $desktop_names ]] && desktop_names=${line#DesktopNames=} ;; " +
            "          Hidden=true) hidden=1 ;; " +
            "          NoDisplay=true) nodisplay=1 ;; " +
            "        esac; " +
            "      done < \"$f\"; " +
            "      [[ -z $hidden && -z $nodisplay && -n $name && -n $exec_cmd ]] || continue; " +
            "      if [[ -n $try_exec ]] && ! command -v \"$try_exec\" >/dev/null 2>&1; then continue; fi; " +
            "      id=$(basename \"$f\" .desktop); " +
            "      printf '%s\\t%s\\t%s\\t%s\\t%s\\n' \"$id\" \"$name\" \"$exec_cmd\" \"$desktop_names\" \"$stype\"; " +
            "    done; " +
            "  done | jq -Rsc 'split(\"\\n\") | map(select(length > 0) | split(\"\\t\") | {" +
            "    id: .[0], name: .[1], exec: .[2], desktopNames: .[3], type: .[4], " +
            "    rank: (if (.[0] | test(\"^hyprland$\"; \"i\")) then 0 elif (.[0] | test(\"plasma\"; \"i\")) then 1 else 2 end)" +
            "  }) | sort_by(.rank, .name)'" +
            ")\" '{users: $users, sessions: $sessions}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text.trim());
                    if (Array.isArray(parsed.users) && parsed.users.length > 0) {
                        root.users = parsed.users;
                    } else {
                        root.users = [{ name: "alarm", fullName: "alarm" }];
                    }
                    if (Array.isArray(parsed.sessions) && parsed.sessions.length > 0) {
                        root.sessions = parsed.sessions;
                    } else {
                        root.sessions = [{
                            id: "hyprland",
                            name: "Hyprland",
                            exec: "/usr/bin/start-hyprland",
                            desktopNames: "Hyprland",
                            type: "wayland"
                        }];
                    }
                    root.selectedUserIndex = 0;
                    root.selectedSessionIndex = 0;
                } catch (err) {
                    console.warn("Greeter discovery failed:", err);
                    root.users = [{ name: "alarm", fullName: "alarm" }];
                    root.sessions = [{
                        id: "hyprland",
                        name: "Hyprland",
                        exec: "/usr/bin/start-hyprland",
                        desktopNames: "Hyprland",
                        type: "wayland"
                    }];
                }
            }
        }
    }

    function parseExecArgv(cmd: string): var {
        const out = [];
        let cur = "";
        let quote = "";
        for (let i = 0; i < cmd.length; ++i) {
            const ch = cmd[i];
            if (quote) {
                if (ch === quote) quote = "";
                else if (ch === "\\" && quote === "\"" && i + 1 < cmd.length) cur += cmd[++i];
                else cur += ch;
            } else if (ch === "\"" || ch === "'") {
                quote = ch;
            } else if (/\s/.test(ch)) {
                if (cur.length > 0) { out.push(cur); cur = ""; }
            } else if (ch === "\\" && i + 1 < cmd.length) {
                cur += cmd[++i];
            } else {
                cur += ch;
            }
        }
        if (cur.length > 0) out.push(cur);
        return out;
    }

    function launchSelectedSession(): void {
        const sess = selectedSession;
        if (!sess) {
            errorMessage = qsTr("No session available to launch.");
            busy = false;
            return;
        }
        const argv = parseExecArgv(sess.exec || "");
        if (argv.length === 0) {
            errorMessage = qsTr("Selected session has an empty command.");
            busy = false;
            return;
        }
        const env = [];
        const stype = sess.type || "wayland";
        env.push("XDG_SESSION_TYPE=" + stype);
        if (sess.desktopNames && sess.desktopNames.length > 0) {
            const normalized = sess.desktopNames.replace(/;+$/, "").replace(/;/g, ":");
            env.push("XDG_CURRENT_DESKTOP=" + normalized);
            env.push("XDG_SESSION_DESKTOP=" + normalized.split(":")[0]);
        } else if (sess.id) {
            env.push("XDG_SESSION_DESKTOP=" + sess.id);
        }
        statusMessage = qsTr("Starting %1…").arg(sess.name || sess.id);
        errorMessage = "";
        Greetd.launch(argv, env, true);
    }

    function selectUser(index: int): void {
        if (index < 0 || index >= users.length || index === selectedUserIndex) return;
        selectedUserIndex = index;
        errorMessage = "";
        statusMessage = "";
        passwordText = "";
        passwordCleared();
        pendingPassword = "";
        awaitingResponse = false;
        echoResponse = false;
        promptText = qsTr("Password");
        if (Greetd.available && Greetd.state !== GreetdState.Inactive) {
            Greetd.cancelSession();
        }
        busy = false;
    }

    function submitLogin(): void {
        if (busy) return;
        if (!selectedUser) {
            errorMessage = qsTr("Select a user first.");
            return;
        }
        if (!Greetd.available) {
            errorMessage = qsTr("Preview mode: greetd socket is not connected.");
            return;
        }
        errorMessage = "";
        busy = true;
        const secret = passwordText;
        passwordText = "";
        passwordCleared();

        if (Greetd.state === GreetdState.ReadyToLaunch) {
            launchSelectedSession();
            return;
        }
        if (Greetd.state === GreetdState.Authenticating && awaitingResponse) {
            awaitingResponse = false;
            statusMessage = qsTr("Verifying…");
            Greetd.respond(secret);
            return;
        }
        if (Greetd.state !== GreetdState.Inactive) {
            Greetd.cancelSession();
        }
        pendingPassword = secret;
        statusMessage = qsTr("Signing in…");
        Greetd.createSession(selectedUser);
    }

    function powerAction(action: string): void {
        if (action === "suspend") Quickshell.execDetached(["systemctl", "suspend"]);
        else if (action === "reboot") Quickshell.execDetached(["systemctl", "reboot"]);
        else if (action === "poweroff") Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool) {
            if (responseRequired) {
                root.echoResponse = echoResponse;
                if (message && message.trim().length > 0) {
                    root.promptText = message.trim().replace(/:$/, "");
                }
                if (root.pendingPassword.length > 0 || root.busy) {
                    const response = root.pendingPassword;
                    root.pendingPassword = "";
                    root.awaitingResponse = false;
                    root.statusMessage = qsTr("Verifying…");
                    Greetd.respond(response);
                } else {
                    root.awaitingResponse = true;
                    root.busy = false;
                    root.statusMessage = "";
                }
            } else {
                if (error) root.errorMessage = message || qsTr("Authentication error.");
                else if (message) root.statusMessage = message;
                Greetd.respond("");
            }
        }

        function onReadyToLaunch() {
            root.pendingPassword = "";
            root.awaitingResponse = false;
            root.launchSelectedSession();
        }

        function onLaunched() {
            root.statusMessage = qsTr("Session started.");
        }

        function onAuthFailure(message: string) {
            root.pendingPassword = "";
            root.awaitingResponse = false;
            root.echoResponse = false;
            root.busy = false;
            root.statusMessage = "";
            root.promptText = qsTr("Password");
            root.errorMessage = message && message.trim().length > 0
                ? message.trim()
                : qsTr("Incorrect password. Try again.");
            if (Greetd.state !== GreetdState.Inactive) {
                Greetd.cancelSession();
            }
        }

        function onError(err: string) {
            root.pendingPassword = "";
            root.awaitingResponse = false;
            root.busy = false;
            root.statusMessage = "";
            root.errorMessage = err && err.trim().length > 0
                ? err.trim()
                : qsTr("Login service error.");
        }
    }

    Variants {
        model: Quickshell.screens

        Layer {
            id: surface
            required property var modelData
            screen: modelData
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "tablet-m3-greeter"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            FocusScope {
                id: scene
                anchors.fill: parent
                focus: true

                Component.onCompleted: passwordField.forceActiveFocus()

                // Material 3 dark tonal backdrop
                Rectangle {
                    anchors.fill: parent
                    color: Theme.surface

                    Rectangle {
                        width: Math.max(parent.width, parent.height) * 0.7
                        height: width
                        radius: width / 2
                        x: -width * 0.25
                        y: -width * 0.3
                        color: Theme.primaryContainer
                        opacity: 0.22
                    }
                    Rectangle {
                        width: Math.max(parent.width, parent.height) * 0.55
                        height: width
                        radius: width / 2
                        x: parent.width - width * 0.72
                        y: parent.height - width * 0.65
                        color: Theme.primary
                        opacity: 0.1
                    }
                }

                // Top status & power bar
                RowLayout {
                    id: topBar
                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16 }
                    height: 48
                    spacing: 12

                    RowLayout {
                        spacing: 10
                        M3Text {
                            visible: root.showKeys
                            text: Qt.formatTime(clock.date, "H:mm")
                            font.pixelSize: Theme.sp(18)
                            font.weight: Font.DemiBold
                        }
                        M3Text {
                            visible: root.showKeys
                            text: Qt.formatDate(clock.date, "ddd, MMM d")
                            color: Theme.fgSurfaceVariant
                            font.pixelSize: Theme.sp(14)
                        }
                        Rectangle {
                            visible: root.batteryPercent >= 0
                            implicitWidth: batLabel.implicitWidth + 20
                            implicitHeight: 32
                            radius: 16
                            color: Theme.surfaceContainer

                            M3Text {
                                id: batLabel
                                anchors.centerIn: parent
                                text: (root.batteryCharging ? "⚡ " : "") + root.batteryPercent + "%"
                                color: Theme.fgSurfaceVariant
                                font.pixelSize: Theme.sp(13)
                                font.weight: Font.Medium
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    RowLayout {
                        spacing: 8
                        M3Button {
                            implicitHeight: 44
                            text: qsTr("Sleep")
                            onClicked: root.powerAction("suspend")
                        }
                        M3Button {
                            implicitHeight: 44
                            text: qsTr("Restart")
                            onClicked: root.powerAction("reboot")
                        }
                        M3Button {
                            implicitHeight: 44
                            text: qsTr("Power off")
                            onClicked: root.powerAction("poweroff")
                        }
                    }
                }

                // Center region: clock (when OSK hidden) + login card
                Item {
                    id: centerStage
                    anchors {
                        top: topBar.bottom
                        left: parent.left
                        right: parent.right
                        bottom: root.showKeys ? oskDock.top : parent.bottom
                        leftMargin: 20
                        rightMargin: 20
                        topMargin: 8
                        bottomMargin: 12
                    }

                    Column {
                        id: stageCol
                        anchors.centerIn: parent
                        width: Math.min(500, parent.width)
                        spacing: 16

                        Column {
                            visible: !root.showKeys
                            width: parent.width
                            spacing: 2

                            M3Text {
                                width: parent.width
                                text: Qt.formatTime(clock.date, "H:mm")
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: 76
                                font.weight: Font.Normal
                                color: Theme.fgSurface
                            }
                            M3Text {
                                width: parent.width
                                text: Qt.formatDate(clock.date, "dddd, MMMM d")
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: 17
                                color: Theme.fgSurfaceVariant
                            }
                        }

                        Rectangle {
                            id: loginCard
                            width: parent.width
                            height: Math.min(cardCol.implicitHeight + 40, centerStage.height - (root.showKeys ? 4 : 132))
                            radius: 28
                            color: Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outlineVariant
                            clip: true

                            Flickable {
                                anchors { fill: parent; margins: 20 }
                                contentWidth: width
                                contentHeight: cardCol.implicitHeight
                                interactive: contentHeight > height + 2
                                boundsBehavior: Flickable.StopAtBounds
                                clip: true

                                ColumnLayout {
                                    id: cardCol
                                    width: parent.width
                                    spacing: 12

                                    // User identity / picker
                                    RowLayout {
                                        Layout.fillWidth: true
                                        visible: root.users.length <= 1
                                        spacing: 12

                                        Rectangle {
                                            Layout.preferredWidth: 44
                                            Layout.preferredHeight: 44
                                            radius: 22
                                            color: Theme.primaryContainer

                                            M3Text {
                                                anchors.centerIn: parent
                                                text: (root.selectedUserFullName || "?").charAt(0).toUpperCase()
                                                color: Theme.fgPrimaryContainer
                                                font.pixelSize: Theme.sp(18)
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            M3Text {
                                                Layout.fillWidth: true
                                                text: root.selectedUserFullName || root.selectedUser
                                                font.pixelSize: Theme.sp(18)
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }
                                            M3Text {
                                                Layout.fillWidth: true
                                                visible: root.selectedUserFullName !== root.selectedUser
                                                text: root.selectedUser
                                                color: Theme.fgSurfaceVariant
                                                font.pixelSize: Theme.sp(13)
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        visible: root.users.length > 1
                                        spacing: 8

                                        Repeater {
                                            model: root.users
                                            delegate: M3Button {
                                                required property int index
                                                required property var modelData
                                                implicitHeight: 44
                                                text: modelData.fullName || modelData.name
                                                selected: index === root.selectedUserIndex
                                                enabled: !root.busy
                                                onClicked: {
                                                    root.selectUser(index);
                                                    passwordField.forceActiveFocus();
                                                }
                                            }
                                        }
                                    }

                                    // Session chips (Hyprland, Plasma, ...)
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Repeater {
                                            model: root.sessions
                                            delegate: M3Button {
                                                required property int index
                                                required property var modelData
                                                implicitHeight: 42
                                                text: modelData.name || modelData.id
                                                selected: index === root.selectedSessionIndex
                                                enabled: !root.busy
                                                onClicked: {
                                                    root.selectedSessionIndex = index;
                                                    passwordField.forceActiveFocus();
                                                }
                                            }
                                        }
                                    }

                                    // Password input + show/hide toggle
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        M3Field {
                                            id: passwordField
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 52
                                            onTextEdited: root.passwordText = text
                                            placeholderText: root.promptText || qsTr("Password")
                                            Accessible.name: placeholderText
                                            echoMode: (root.showPassword || root.echoResponse) ? TextInput.Normal : TextInput.Password
                                            passwordMaskDelay: 0
                                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                                            readOnly: root.busy
                                            focus: true
                                            onAccepted: root.submitLogin()
                                            onFieldTapped: {
                                                root.showKeys = true;
                                                passwordField.forceActiveFocus();
                                            }
                                            Connections {
                                                target: root
                                                function onPasswordCleared() { passwordField.clear(); }
                                            }
                                        }

                                        M3Button {
                                            Layout.preferredHeight: 52
                                            text: root.showPassword ? qsTr("Hide") : qsTr("Show")
                                            selected: root.showPassword
                                            enabled: !root.busy && !root.echoResponse
                                            onClicked: {
                                                root.showPassword = !root.showPassword;
                                                passwordField.forceActiveFocus();
                                            }
                                        }
                                    }

                                    // Status / error feedback
                                    M3Text {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        text: root.errorMessage || root.statusMessage
                                            || (!Greetd.available ? qsTr("Preview mode (no greetd socket)") : "")
                                        color: root.errorMessage.length > 0 ? Theme.error : Theme.fgSurfaceVariant
                                        font.pixelSize: Theme.sp(13)
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                    }

                                    // Actions
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        M3Button {
                                            Layout.preferredHeight: 48
                                            text: root.showKeys ? qsTr("Hide keys") : qsTr("Keyboard")
                                            selected: root.showKeys
                                            onClicked: {
                                                root.showKeys = !root.showKeys;
                                                passwordField.forceActiveFocus();
                                            }
                                        }

                                        Item { Layout.fillWidth: true }

                                        M3Button {
                                            Layout.preferredHeight: 48
                                            leftPadding: 24
                                            rightPadding: 24
                                            filled: true
                                            text: root.busy ? qsTr("Signing in…") : qsTr("Sign in")
                                            enabled: !root.busy && root.selectedUser.length > 0 && root.sessions.length > 0
                                            onClicked: {
                                                root.submitLogin();
                                                passwordField.forceActiveFocus();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom on-screen keyboard dock
                Rectangle {
                    id: oskDock
                    visible: root.showKeys
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        bottom: parent.bottom
                        bottomMargin: 12
                    }
                    width: Math.min(820, parent.width - 24)
                    height: greeterKeys.implicitHeight + 20
                    radius: 28
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant

                    TouchKeys {
                        id: greeterKeys
                        x: 10
                        y: 10
                        width: parent.width - 20
                        auxiliaryHide: true
                        showUtilityRow: false
                        enterLabel: qsTr("Sign in")
                        enabled: !root.busy
                        onHideRequested: root.showKeys = false
                        onKeyPressed: (keysym, value) => {
                            if (root.busy) return;
                            if (keysym === "Return") {
                                root.submitLogin();
                            } else {
                                edit(passwordField, keysym, value);
                                root.passwordText = passwordField.text;
                            }
                            passwordField.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
}
