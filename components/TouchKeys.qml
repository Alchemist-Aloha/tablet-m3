import QtQuick
import QtQuick.Shapes
import QtQuick.Templates as T
import "../singletons"

Column {
    id: keys

    property bool auxiliaryHide: false
    property bool showUtilityRow: false
    property string enterLabel: "Enter"
    property bool shifted: false
    property bool capsLock: false
    property bool ctrlActive: false
    property bool altActive: false
    property int page: 0 // 0=ABC, 1=123, 2=symbols, 3=emoji, 4=clipboard, 5=Fn
    property int pageBeforeFn: 0
    property int emojiCategory: 0
    property var altPopupChoices: []
    property double lastShiftTap: 0

    signal keyPressed(string keysym, string value, string modifiers)
    signal hideRequested()

    spacing: 6
    width: 664

    readonly property var utilityGroups: [
        ["Escape", "Tab", "ctrl", "alt", "fn"],
        ["Left", "Up", "Down", "Right"],
        ["clip", "im", "layout"]
    ]
    readonly property var functionRows: [
        ["F1", "F2", "F3", "F4"],
        ["F5", "F6", "F7", "F8"],
        ["F9", "F10", "F11", "F12"],
        ["shift", "Home", "End", "Prior", "Next", "Insert", "Delete"]
    ]

    onShowUtilityRowChanged: resetState()

    readonly property var altMap: ({
        "q": ["1"], "w": ["2"], "e": ["3", "é", "è", "ê", "ë", "€"],
        "r": ["4"], "t": ["5"], "y": ["6"],
        "u": ["7", "ú", "ù", "û", "ü"], "i": ["8", "í", "ì", "î", "ï"],
        "o": ["9", "ó", "ò", "ô", "ö", "ø"], "p": ["0"],
        "a": ["@", "á", "à", "â", "ä", "æ"], "s": ["$", "ß", "#"],
        "c": ["ç", "©"], "n": ["ñ"],
        ",": [";", "<", "("], ".": ["?", "!", ":", "/", "-", "_", "…"]
    })

    readonly property var emojiGroups: [
        { label: "Faces", items: ["😀","😁","😂","🤣","😊","😍","🥰","😘","😎","🤔","🤩","🥳","😅","😭","😤","🤯","😴","🫠","🤫","🫡","😇","🥺","😬","🙄"] },
        { label: "Hands", items: ["👍","👎","👏","🙌","🙏","🤝","✌️","👌","🤙","💪","🫶","👋","✍️","👆","👇","👈","👉","🤞","🤟","🎉","✨","🔥","💯","⚡"] },
        { label: "Hearts", items: ["❤️","🧡","💛","💚","💙","💜","🖤","🤍","🩷","💔","💖","💘","⭐","🌟","☀️","🌙","🌈","☁️","❄️","🌸","🍀","☕","🍕","🎵"] },
        { label: "Tech", items: ["📱","💻","⌨️","🖥️","🖱️","🔋","🔌","📡","🔒","🔓","🔑","🛠️","⚙️","📌","📎","📝","📁","🔍","📷","🎬","🎮","🎧","🚀","🏠"] }
    ]

    readonly property var rows: [
        (page === 0 ? "qwertyuiop" : page === 1 ? "1234567890" : "[]{}<>\\|~`").split(""),
        (page === 0 ? "asdfghjkl" : page === 1
            ? (showUtilityRow ? "@#$&_|~%=" : "@#$%&-+()") : "!^*_=:;?/").split(""),
        [page === 0 ? "shift" : "more"].concat(
            (page === 0 ? "zxcvbnm" : page === 1
                ? (showUtilityRow ? "!?+()'\"" : "!?/;'\"*") : "@#$%&'\"").split(""), ["BackSpace"]),
        showUtilityRow ? ["mode", "emoji", "-", ",", "space", ".", "/", "hide", "Return"]
            : auxiliaryHide ? ["mode", "emoji", ",", "space", ".", "hide", "Return"]
            : ["mode", "Left", ",", "space", ".", "Right", "Return"]
    ]

    function resetState(): void {
        page = 0
        pageBeforeFn = 0
        shifted = false
        capsLock = false
        ctrlActive = false
        altActive = false
        altPopupChoices = []
        lastShiftTap = 0
    }

    function keyUnits(token: string): real {
        switch (token) {
        case "space": return showUtilityRow ? 2.8 : auxiliaryHide ? 3.5 : 3.7
        case "Return": return 1.65
        case "mode": return 1.25
        case "emoji": return 1.0
        case "hide": return 1.1
        case "shift": case "more": case "BackSpace": return 1.5
        default: return 1
        }
    }

    function isModifierOrAction(token: string): bool {
        return token === "shift" || token === "more" || token === "mode" || token === "BackSpace"
            || token === "Return" || token === "space" || token === "hide" || token === "emoji"
            || token === "ctrl" || token === "alt" || token === "Escape" || token === "Tab"
            || token === "Left" || token === "Right" || token === "Up" || token === "Down"
            || token === "clip" || token === "im" || token === "layout" || token === "fn"
            || token === "Home" || token === "End" || token === "Prior" || token === "Next"
            || token === "Insert" || token === "Delete" || /^F\d+$/.test(token)
    }

    function isRepeatable(token: string): bool {
        return token === "BackSpace" || token === "Left" || token === "Right"
            || token === "Up" || token === "Down" || token === "space"
            || token === "Delete" || token === "Prior" || token === "Next"
    }

    function shortcutModifiers(): string {
        const mods = []
        if (ctrlActive) mods.push("ctrl")
        if (altActive) mods.push("alt")
        if (shifted) mods.push("shift")
        return mods.join("+")
    }

    function consumeModifiers(): void {
        ctrlActive = false
        altActive = false
        shifted = false
    }

    function hintFor(token: string): string {
        if (page !== 0 || ctrlActive || altActive) return ""
        const list = altMap[token]
        return list && list.length > 0 ? list[0] : ""
    }

    function labelFor(token: string): string {
        switch (token) {
        case "shift": return capsLock ? "CAPS" : "Shift"
        case "more": return page === 1 ? "#+=" : "123"
        case "mode": return page === 0 ? "?123" : "ABC"
        case "emoji": return "☺"
        case "Return": return enterLabel
        case "space": return ""
        case "hide": return ""
        case "BackSpace": return ""
        case "Escape": return "Esc"
        case "Tab": return "Tab"
        case "ctrl": return "Ctrl"
        case "alt": return "Alt"
        case "fn": return "Fn"
        case "Prior": return "PgUp"
        case "Next": return "PgDn"
        case "Insert": return "Ins"
        case "Delete": return "Del"
        case "clip": return "Clip"
        case "im": return "IM"
        case "layout": return ShellState.oskSplitMode ? "Split" : "Float"
        default: return token.length === 1 && (shifted || capsLock) && page === 0 ? token.toUpperCase() : token
        }
    }

    function accessibleNameFor(token: string): string {
        switch (token) {
        case "BackSpace": return "Backspace"
        case "hide": return "Hide keyboard"
        case "space": return "Space"
        case "emoji": return "Emoji picker"
        case "clip": return "Clipboard history"
        case "fn": return page === 5 ? "Return to typing" : "Show function and navigation keys"
        case "mode": return page === 0 ? "Show numbers and symbols" : "Show letters"
        case "more": return page === 1 ? "Show more symbols" : "Show numbers"
        case "Escape": return "Escape"
        case "Prior": return "Page up"
        case "Next": return "Page down"
        case "Insert": return "Insert"
        case "Delete": return "Delete"
        case "ctrl": return ctrlActive ? "Control on" : "Control"
        case "alt": return altActive ? "Alt on" : "Alt"
        case "im": return "Switch input method"
        case "layout": return ShellState.oskSplitMode ? "Switch keyboard to floating overlay" : "Switch keyboard to split layout"
        case "shift": return shifted ? "Shift on" : (capsLock ? "Caps lock on" : "Shift")
        case "Left": return "Left arrow"
        case "Right": return "Right arrow"
        case "Up": return "Up arrow"
        case "Down": return "Down arrow"
        default: return labelFor(token)
        }
    }

    function triggerHaptic(token: string, repeating: bool): void {
        if (repeating) {
            Haptics.uiTick()
        } else if (token === "hide") {
            Haptics.uiTick()
        } else if (isModifierOrAction(token)) {
            Haptics.modTap()
        } else {
            Haptics.keyTap()
        }
    }

    function emitToken(token: string): void {
        altPopupChoices = []
        if (token === "hide") {
            hideRequested()
            return
        }
        if (token === "mode") {
            page = page === 0 ? 1 : 0
            shifted = false
            capsLock = false
            return
        }
        if (token === "emoji") {
            page = page === 3 ? 0 : 3
            return
        }
        if (token === "clip") {
            page = page === 4 ? 0 : 4
            return
        }
        if (token === "fn") {
            if (page === 5) {
                page = pageBeforeFn
            } else {
                pageBeforeFn = page <= 2 ? page : 0
                page = 5
            }
            return
        }
        if (token === "im") {
            Compositor.toggleInputMethod()
            return
        }
        if (token === "layout") {
            ShellState.oskSplitMode = !ShellState.oskSplitMode
            return
        }
        if (token === "more") {
            page = page === 1 ? 2 : 1
            return
        }
        if (token === "shift") {
            const now = Date.now()
            if (shifted && now - lastShiftTap <= 380 && page === 0) {
                capsLock = !capsLock
                shifted = false
            } else if (capsLock && page === 0 && !ctrlActive && !altActive) {
                capsLock = false
                shifted = false
            } else {
                shifted = !shifted
            }
            lastShiftTap = now
            return
        }
        if (token === "ctrl") {
            ctrlActive = !ctrlActive
            return
        }
        if (token === "alt") {
            altActive = !altActive
            return
        }

        if (token.length === 1 || token === "space") {
            if (ctrlActive || altActive) {
                // wtype accepts XKB names rather than literal punctuation after -k.
                const sym = token === "space" ? token : "U" + token.charCodeAt(0).toString(16).padStart(4, "0")
                keyPressed(sym, "", shortcutModifiers())
            } else {
                keyPressed("", token === "space" ? " " : labelFor(token), "")
            }
        } else {
            keyPressed(token, "", showUtilityRow ? shortcutModifiers() : "")
            if (!showUtilityRow) return
        }
        consumeModifiers()
    }

    function triggerLongPress(token: string): bool {
        if (page !== 0 || ctrlActive || altActive) return false
        const choices = altMap[token]
        if (!choices || choices.length === 0) return false
        Haptics.modTap()
        if (choices.length === 1) {
            keyPressed("", choices[0], "")
            shifted = false
            return true
        }
        altPopupChoices = choices
        return true
    }

    function previousIndex(value: string, index: int): int {
        if (index === 0) return 0
        const last = value.charCodeAt(index - 1)
        return last >= 0xdc00 && last <= 0xdfff ? Math.max(0, index - 2) : index - 1
    }

    function edit(field: var, keysym: string, value: string): void {
        if (!field || field.readOnly) return
        const start = field.selectionStart
        const end = field.selectionEnd
        const cursor = field.cursorPosition
        if (keysym === "BackSpace") {
            if (start !== end) field.remove(start, end)
            else if (cursor > 0) field.remove(previousIndex(field.text, cursor), cursor)
        } else if (keysym === "Left") {
            field.cursorPosition = start !== end ? start : previousIndex(field.text, cursor)
        } else if (keysym === "Right") {
            const next = field.text.charCodeAt(cursor)
            field.cursorPosition = end !== start ? end : Math.min(field.length,
                cursor + (next >= 0xd800 && next <= 0xdbff ? 2 : 1))
        } else if (keysym === "Return") {
            if (field.acceptableInput) field.accepted()
        } else if (value.length) {
            if (start !== end) field.remove(start, end)
            field.insert(start !== end ? start : cursor, value)
        }
    }

    // Floating alternate character choice strip (for multi-alt keys like e, a, .)
    Rectangle {
        visible: keys.altPopupChoices.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(keys.width, altRow.implicitWidth + 16)
        height: 44
        radius: 16
        color: Theme.primaryContainer
        border.width: 1
        border.color: Theme.primary

        Row {
            id: altRow
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: keys.altPopupChoices
                delegate: T.AbstractButton {
                    id: altBtn
                    required property string modelData
                    width: 42; height: 34
                    focusPolicy: Qt.NoFocus
                    onPressed: Haptics.keyTap()
                    onClicked: {
                        keys.keyPressed("", modelData, "")
                        keys.altPopupChoices = []
                        keys.consumeModifiers()
                    }
                    background: Rectangle {
                        radius: 10
                        color: altBtn.down ? Theme.primary : Theme.surfaceContainerHigh
                    }
                    contentItem: M3Text {
                        text: altBtn.modelData
                        color: altBtn.down ? Theme.fgPrimary : Theme.fgSurface
                        font.pixelSize: 18
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            T.AbstractButton {
                width: 34; height: 34
                focusPolicy: Qt.NoFocus
                onClicked: keys.altPopupChoices = []
                background: Rectangle { radius: 10; color: "transparent" }
                contentItem: M3Text {
                    text: "×"
                    color: Theme.fgPrimaryContainer
                    font.pixelSize: 18
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    Row {
        id: utilityRow
        visible: keys.showUtilityRow
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10
        readonly property int keyGap: 4
        readonly property real keyWidth: {
            const count = keys.utilityGroups.reduce((total, group) => total + group.length, 0)
            const groups = keys.utilityGroups.length
            return (keys.width - (count - groups) * keyGap - (groups - 1) * spacing) / count
        }

        Repeater {
            model: utilityRow.visible ? keys.utilityGroups : []
            delegate: Row {
                id: utilityGroup
                required property var modelData
                spacing: utilityRow.keyGap

                Repeater {
                    model: utilityGroup.modelData
                    delegate: KeyCap {
                        required property string modelData
                        token: modelData
                        width: utilityRow.keyWidth
                        height: 40
                        tonal: true
                        quiet: modelData === "clip" || modelData === "im" || modelData === "layout"
                        selected: (modelData === "ctrl" && keys.ctrlActive)
                            || (modelData === "alt" && keys.altActive)
                            || (modelData === "fn" && keys.page === 5)
                            || (modelData === "clip" && keys.page === 4)
                            || (modelData === "layout" && ShellState.oskSplitMode)
                        compact: true
                    }
                }
            }
        }
    }

    // ===== EMOJI PICKER PANEL (page === 3) =====
    Item {
        visible: keys.page === 3
        width: keys.width
        height: 4 * 48 + 3 * 6

        Column {
            anchors.fill: parent
            spacing: 8

            Row {
                width: parent.width
                spacing: 6

                Repeater {
                    model: keys.emojiGroups
                    delegate: T.AbstractButton {
                        id: tabBtn
                        required property int index
                        required property var modelData
                        height: 36
                        width: (keys.width - 6 * 4 - 84) / keys.emojiGroups.length
                        focusPolicy: Qt.NoFocus
                        onPressed: Haptics.uiTick()
                        onClicked: keys.emojiCategory = index
                        background: Rectangle {
                            radius: 12
                            color: keys.emojiCategory === tabBtn.index ? Theme.primaryContainer : Theme.surfaceContainerHigh
                        }
                        contentItem: M3Text {
                            text: tabBtn.modelData.label
                            color: keys.emojiCategory === tabBtn.index ? Theme.fgPrimaryContainer : Theme.fgSurface
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }

                T.AbstractButton {
                    height: 36; width: 84
                    focusPolicy: Qt.NoFocus
                    onPressed: Haptics.modTap()
                    onClicked: keys.page = 0
                    background: Rectangle { radius: 12; color: Theme.primary }
                    contentItem: M3Text {
                        text: "ABC"
                        color: Theme.fgPrimary
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            GridView {
                width: parent.width
                height: parent.height - 44
                clip: true
                cellWidth: width / (keys.width >= 960 ? 12 : 8)
                cellHeight: 52
                model: keys.emojiGroups[keys.emojiCategory].items
                delegate: T.AbstractButton {
                    id: emBtn
                    required property string modelData
                    width: GridView.view.cellWidth - 4
                    height: GridView.view.cellHeight - 4
                    focusPolicy: Qt.NoFocus
                    onPressed: Haptics.keyTap()
                    onClicked: {
                        keys.keyPressed("", modelData, "")
                        keys.consumeModifiers()
                    }
                    scale: down ? 0.88 : 1.0
                    Behavior on scale { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
                    background: Rectangle {
                        radius: 12
                        color: emBtn.down ? Theme.primaryContainer : Theme.surfaceContainerHigh
                    }
                    contentItem: Text {
                        text: emBtn.modelData
                        font.pixelSize: 24
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    // ===== CLIPBOARD HISTORY PANEL (page === 4) =====
    Item {
        visible: keys.page === 4
        width: keys.width
        height: 4 * 48 + 3 * 6

        Column {
            anchors.fill: parent
            spacing: 8

            Row {
                width: parent.width
                spacing: 8

                M3Text {
                    width: parent.width - 180
                    height: 36
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Clipboard history (%1)").arg(ShellState.clipboardHistory.length)
                    font.pixelSize: 15
                    font.weight: Font.Medium
                }

                T.AbstractButton {
                    height: 36; width: 80
                    focusPolicy: Qt.NoFocus
                    enabled: ShellState.clipboardHistory.length > 0
                    opacity: enabled ? 1 : 0.4
                    onPressed: Haptics.uiTick()
                    onClicked: ShellState.clearClipboardHistory()
                    background: Rectangle { radius: 12; color: Theme.surfaceContainerHigh }
                    contentItem: M3Text {
                        text: "Clear"
                        font.pixelSize: 13
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                T.AbstractButton {
                    height: 36; width: 84
                    focusPolicy: Qt.NoFocus
                    onPressed: Haptics.modTap()
                    onClicked: keys.page = 0
                    background: Rectangle { radius: 12; color: Theme.primary }
                    contentItem: M3Text {
                        text: "ABC"
                        color: Theme.fgPrimary
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Item {
                width: parent.width
                height: parent.height - 44

                M3Text {
                    anchors.centerIn: parent
                    visible: ShellState.clipboardHistory.length === 0
                    text: qsTr("Copied text appears here for 1-tap paste.")
                    color: Theme.fgSurfaceVariant
                    font.pixelSize: 14
                }

                GridView {
                    anchors.fill: parent
                    visible: ShellState.clipboardHistory.length > 0
                    clip: true
                    cellWidth: width / (keys.width >= 960 ? 3 : 2)
                    cellHeight: 54
                    model: ShellState.clipboardHistory
                    delegate: T.AbstractButton {
                        id: clipBtn
                        required property string modelData
                        width: GridView.view.cellWidth - 6
                        height: GridView.view.cellHeight - 6
                        focusPolicy: Qt.NoFocus
                        onPressed: Haptics.keyTap()
                        onClicked: {
                            keys.keyPressed("", modelData, "")
                            keys.consumeModifiers()
                            keys.page = 0
                        }
                        background: Rectangle {
                            radius: 14
                            color: clipBtn.down ? Theme.primaryContainer : Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outlineVariant
                        }
                        contentItem: M3Text {
                            leftPadding: 12; rightPadding: 12
                            text: clipBtn.modelData.replace(/\s+/g, " ")
                            color: clipBtn.down ? Theme.fgPrimaryContainer : Theme.fgSurface
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }

    // The Fn layer replaces the typing grid without changing the reserved height.
    Repeater {
        model: keys.page === 5 ? keys.functionRows : keys.page <= 2 ? keys.rows : []
        delegate: Row {
            id: keyRow
            required property var modelData
            readonly property real unit: {
                const sum = modelData.reduce((total, token) => total + keys.keyUnits(token), 0)
                const units = keys.page === 5 ? sum : Math.max(10, sum)
                const gaps = sum < units ? 9 : modelData.length - 1
                return (keys.width - gaps * spacing) / units
            }
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Repeater {
                model: keyRow.modelData
                delegate: KeyCap {
                    required property string modelData
                    token: modelData
                    width: keyRow.unit * keys.keyUnits(modelData)
                    height: Theme.touch
                    filled: modelData === "Return" || (modelData === "shift" && keys.page === 0 && keys.capsLock)
                    selected: modelData === "shift" && keys.shifted && !filled
                    tonal: modelData === "shift" || modelData === "more" || modelData === "mode"
                        || modelData === "BackSpace" || modelData === "hide" || modelData === "emoji"
                }
            }
        }
    }

    component KeyCap: T.AbstractButton {
        id: cap
        required property string token
        property bool filled: false
        property bool selected: false
        property bool tonal: false
        property bool quiet: false
        property bool compact: false
        property bool didRepeatOrHold: false

        readonly property string hint: keys.hintFor(token)
        readonly property bool arrow: token === "Left" || token === "Up" || token === "Down" || token === "Right"
        readonly property color fg: filled ? Theme.fgPrimary
            : selected ? Theme.fgPrimaryContainer : quiet ? Theme.fgSurfaceVariant : Theme.fgSurface
        readonly property color bg: filled ? Theme.primary
            : selected ? Theme.primaryContainer
            : quiet || (tonal && !compact) ? Theme.surfaceContainer
            : Theme.surfaceContainerHigh

        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        opacity: enabled ? 1 : 0.45
        Accessible.name: keys.accessibleNameFor(token)

        onPressed: {
            didRepeatOrHold = false
            keys.triggerHaptic(token, false)
            if (keys.isRepeatable(token) && !(keys.ctrlActive || keys.altActive
                    || (keys.shifted && keys.showUtilityRow && token !== "space"))) {
                repeatDelay.restart()
            } else if (hint.length > 0) {
                longPressTimer.restart()
            }
        }
        onReleased: {
            repeatDelay.stop()
            repeatTick.stop()
            longPressTimer.stop()
        }
        onCanceled: {
            repeatDelay.stop()
            repeatTick.stop()
            longPressTimer.stop()
        }
        onClicked: {
            if (!didRepeatOrHold) keys.emitToken(token)
        }

        Timer {
            id: longPressTimer
            interval: 340
            onTriggered: {
                if (cap.down && keys.enabled) {
                    if (keys.triggerLongPress(cap.token)) {
                        cap.didRepeatOrHold = true
                    }
                }
            }
        }
        Timer {
            id: repeatDelay
            interval: 360
            onTriggered: {
                if (cap.down && keys.enabled) {
                    cap.didRepeatOrHold = true
                    keys.triggerHaptic(cap.token, true)
                    keys.emitToken(cap.token)
                    repeatTick.start()
                }
            }
        }
        Timer {
            id: repeatTick
            interval: 55
            repeat: true
            onTriggered: {
                if (cap.down && keys.enabled) {
                    keys.triggerHaptic(cap.token, true)
                    keys.emitToken(cap.token)
                } else {
                    stop()
                }
            }
        }

        scale: cap.down && !keys.showUtilityRow ? 0.94 : 1.0
        z: cap.down ? 10 : 0
        Behavior on scale { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }

        // Gboard-style elevated key preview bubble when pressing character keys
        Rectangle {
            visible: cap.down && !keys.showUtilityRow && cap.token.length === 1 && !cap.didRepeatOrHold
            anchors.horizontalCenter: parent.horizontalCenter
            y: -52
            width: Math.min(84, Math.max(48, parent.width * 0.85))
            height: 48
            radius: 14
            color: Theme.primaryContainer
            border.width: 1
            border.color: Theme.primary

            M3Text {
                anchors.centerIn: parent
                text: keys.labelFor(cap.token)
                color: Theme.fgPrimaryContainer
                font.pixelSize: 24
                font.weight: Font.Medium
            }
        }

        background: Rectangle {
            radius: height / 4
            color: cap.bg
            border.width: cap.selected || (cap.tonal && !cap.compact && !cap.filled) ? 1 : 0
            border.color: cap.selected ? Theme.primary : Theme.outlineVariant

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: cap.fg
                opacity: cap.down ? 0.14 : cap.hovered ? 0.08 : 0
            }
        }

        contentItem: Item {
            // Subtle top-right long-press hint (digits 1-0 & symbols like Gboard)
            M3Text {
                anchors { top: parent.top; right: parent.right; topMargin: 2; rightMargin: 5 }
                visible: cap.hint.length > 0
                text: cap.hint
                color: Theme.fgSurfaceVariant
                opacity: 0.8
                font.pixelSize: 11
            }

            Shape {
                anchors.centerIn: parent
                width: 22; height: 22
                visible: cap.arrow || cap.token === "BackSpace" || cap.token === "shift"
                    || cap.token === "hide" || cap.token === "Return"
                ShapePath {
                    fillColor: cap.token === "shift" && (cap.selected || cap.filled) ? cap.fg : "transparent"
                    strokeColor: cap.fg
                    strokeWidth: 1.9
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: cap.token === "BackSpace"
                            ? "M 8 5 L 20 5 L 20 17 L 8 17 L 2 11 Z M 11 8.5 L 16 13.5 M 16 8.5 L 11 13.5"
                            : cap.token === "shift"
                            ? (cap.filled
                                ? "M 11 3 L 4 11 L 8 11 L 8 16 L 14 16 L 14 11 L 18 11 Z M 7 19 L 15 19"
                                : "M 11 4 L 4 12 L 8 12 L 8 18 L 14 18 L 14 12 L 18 12 Z")
                            : cap.token === "hide"
                            ? "M 5 8 L 11 14 L 17 8 M 6 17 L 16 17"
                            : cap.token === "Left" ? "M 17 11 L 5 11 M 10 6 L 5 11 L 10 16"
                            : cap.token === "Right" ? "M 5 11 L 17 11 M 12 6 L 17 11 L 12 16"
                            : cap.token === "Up" ? "M 11 17 L 11 5 M 6 10 L 11 5 L 16 10"
                            : cap.token === "Down" ? "M 11 5 L 11 17 M 6 12 L 11 17 L 16 12"
                            : "M 17 6 L 17 12 L 5 12 M 9 8 L 5 12 L 9 16"
                    }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                visible: cap.token === "space"
                width: Math.min(72, parent.width * 0.42)
                height: 3
                radius: 1.5
                color: Theme.fgSurfaceVariant
                opacity: 0.45
            }

            M3Text {
                anchors.centerIn: parent
                visible: !cap.arrow && cap.token !== "BackSpace" && cap.token !== "shift"
                    && cap.token !== "hide" && cap.token !== "Return" && cap.token !== "space"
                text: keys.labelFor(cap.token)
                color: cap.fg
                font.pixelSize: cap.compact ? 12 : (cap.token.length === 1 || cap.token === "emoji" ? 18 : 14)
                font.weight: cap.token.length === 1 || cap.quiet && !cap.selected ? Font.Normal : Font.Medium
            }
        }
    }
}
