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
    property int page: 0 // 0=ABC, 1=123, 2=symbols, 3=emoji, 4=clipboard
    property int emojiCategory: 0
    property var altPopupChoices: []
    property double lastShiftTap: 0

    signal keyPressed(string keysym, string value, string modifiers)
    signal hideRequested()

    spacing: 6
    width: 664

    readonly property var utilityTokens: ["Escape", "Tab", "ctrl", "alt", "Up", "Down", "Left", "Right", "clip", "im", "layout"]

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
        (page === 0 ? "asdfghjkl" : page === 1 ? "@#$%&-+()" : "!^*_=:;?/").split(""),
        [page === 0 ? "shift" : "more"].concat(
            (page === 0 ? "zxcvbnm" : page === 1 ? "!?/;'\"*" : "@#$%&'\"").split(""), ["BackSpace"]),
        auxiliaryHide ? ["mode", "emoji", ",", "space", ".", "hide", "Return"]
                      : ["mode", "Left", ",", "space", ".", "Right", "Return"]
    ]

    function resetState(): void {
        page = 0
        shifted = false
        capsLock = false
        ctrlActive = false
        altActive = false
        altPopupChoices = []
    }

    function keyUnits(token: string): real {
        switch (token) {
        case "space": return auxiliaryHide ? 3.5 : 3.7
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
            || token === "clip" || token === "im" || token === "layout"
    }

    function isRepeatable(token: string): bool {
        return token === "BackSpace" || token === "Left" || token === "Right"
            || token === "Up" || token === "Down" || token === "space"
    }

    function activeModifiers(): string {
        const mods = []
        if (ctrlActive) mods.push("ctrl")
        if (altActive) mods.push("alt")
        return mods.join("+")
    }

    function clearStickyModifiers(): void {
        ctrlActive = false
        altActive = false
    }

    function hintFor(token: string): string {
        if (page !== 0) return ""
        const list = altMap[token]
        return list && list.length > 0 ? list[0] : ""
    }

    function labelFor(token: string): string {
        switch (token) {
        case "shift": return capsLock ? "CAPS" : "Shift"
        case "more": return page === 1 ? "=\\<" : "123"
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
        case "clip": return "Clip"
        case "im": return "IM"
        case "layout": return ShellState.oskSplitMode ? "Split" : "Float"
        case "Left": return "←"
        case "Right": return "→"
        case "Up": return "↑"
        case "Down": return "↓"
        default: return (shifted || capsLock) && page === 0 ? token.toUpperCase() : token
        }
    }

    function accessibleNameFor(token: string): string {
        switch (token) {
        case "BackSpace": return "Backspace"
        case "hide": return "Hide keyboard"
        case "space": return "Space"
        case "emoji": return "Emoji picker"
        case "clip": return "Clipboard history"
        case "im": return "Switch input method"
        case "layout": return ShellState.oskSplitMode ? "Switch keyboard to floating overlay" : "Switch keyboard to split layout"
        case "shift": return capsLock ? "Caps lock on" : (shifted ? "Shift on" : "Shift")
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
            if (capsLock) {
                capsLock = false
                shifted = false
            } else if (shifted && now - lastShiftTap <= 380) {
                capsLock = true
                shifted = true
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

        const mods = activeModifiers()
        if (token === "space") {
            keyPressed("space", mods.length ? "" : " ", mods)
            if (mods.length) clearStickyModifiers()
            return
        }
        if (token.length === 1) {
            const upper = (shifted || capsLock) && page === 0
            const value = upper ? token.toUpperCase() : token
            if (mods.length) {
                keyPressed(value, "", mods)
                clearStickyModifiers()
            } else {
                keyPressed("", value, "")
            }
            if (!capsLock) shifted = false
            return
        }

        keyPressed(token, "", mods)
        if (mods.length) clearStickyModifiers()
    }

    function triggerLongPress(token: string): bool {
        if (page !== 0) return false
        const choices = altMap[token]
        if (!choices || choices.length === 0) return false
        Haptics.modTap()
        if (choices.length === 1) {
            keyPressed("", choices[0], "")
            if (!capsLock) shifted = false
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
                        if (!keys.capsLock) keys.shifted = false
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

    // Compact Linux/tablet utility bar (Esc, Tab, Ctrl, Alt, arrows, Clipboard, IM switch)
    Row {
        id: utilityRow
        visible: keys.showUtilityRow
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 5

        readonly property real btnWidth: (keys.width - (keys.utilityTokens.length - 1) * spacing) / keys.utilityTokens.length

        Repeater {
            model: keys.showUtilityRow ? keys.utilityTokens : []
            delegate: KeyCap {
                required property string modelData
                token: modelData
                width: utilityRow.btnWidth
                height: 36
                tonal: true
                selected: (modelData === "ctrl" && keys.ctrlActive)
                    || (modelData === "alt" && keys.altActive)
                    || (modelData === "clip" && keys.page === 4)
                    || (modelData === "layout" && ShellState.oskSplitMode)
                compact: true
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
                    onClicked: keys.keyPressed("", modelData, "")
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

    // ===== STANDARD KEYBOARD ROWS (page 0, 1, 2) =====
    Repeater {
        model: keys.page <= 2 ? keys.rows : []
        delegate: Row {
            id: keyRow
            required property var modelData
            readonly property real unit: {
                const sum = modelData.reduce((total, token) => total + keys.keyUnits(token), 0)
                const gaps = sum < 10 ? 9 : Math.max(0, modelData.length - 1)
                return (keys.width - gaps * spacing) / Math.max(10, sum)
            }
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Repeater {
                model: keyRow.modelData
                delegate: KeyCap {
                    required property string modelData
                    token: modelData
                    width: keyRow.unit * keys.keyUnits(modelData)
                    height: 48
                    filled: modelData === "Return" || (modelData === "shift" && keys.capsLock)
                    selected: modelData === "shift" && keys.shifted && !keys.capsLock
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
        property bool compact: false
        property bool didRepeatOrHold: false

        readonly property string hint: keys.hintFor(token)
        readonly property color fg: filled ? Theme.fgPrimary
            : selected ? Theme.fgPrimaryContainer : Theme.fgSurface
        readonly property color bg: filled ? Theme.primary
            : selected ? Theme.primaryContainer
            : tonal ? Theme.surfaceContainer
            : Theme.surfaceContainerHigh

        focusPolicy: Qt.NoFocus
        Accessible.name: keys.accessibleNameFor(token)

        onPressed: {
            didRepeatOrHold = false
            keys.triggerHaptic(token, false)
            if (keys.isRepeatable(token)) {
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

        scale: cap.down ? 0.94 : 1.0
        z: cap.down ? 10 : 0
        Behavior on scale { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }

        // Gboard-style elevated key preview bubble when pressing character keys
        Rectangle {
            visible: cap.down && !cap.compact && cap.token.length === 1 && !cap.didRepeatOrHold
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
            radius: cap.compact ? 10 : 12
            color: cap.bg
            border.width: cap.tonal && !cap.selected && !cap.filled ? 1 : 0
            border.color: Theme.outlineVariant

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: cap.fg
                opacity: cap.down ? 0.18 : 0
            }
        }

        contentItem: Item {
            // Subtle top-right long-press hint (digits 1-0 & symbols like Gboard)
            M3Text {
                anchors { top: parent.top; right: parent.right; topMargin: 2; rightMargin: 5 }
                visible: cap.hint.length > 0
                text: cap.hint
                color: Theme.fgSurfaceVariant
                opacity: 0.65
                font.pixelSize: 10
            }

            Shape {
                anchors.centerIn: parent
                width: 22; height: 22
                visible: cap.token === "BackSpace" || cap.token === "shift" || cap.token === "hide" || cap.token === "Return"
                ShapePath {
                    fillColor: cap.token === "shift" && (keys.shifted || keys.capsLock) ? cap.fg : "transparent"
                    strokeColor: cap.fg
                    strokeWidth: 1.9
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: cap.token === "BackSpace"
                            ? "M 8 5 L 20 5 L 20 17 L 8 17 L 2 11 Z M 11 8.5 L 16 13.5 M 16 8.5 L 11 13.5"
                            : cap.token === "shift"
                            ? (keys.capsLock
                                ? "M 11 3 L 4 11 L 8 11 L 8 16 L 14 16 L 14 11 L 18 11 Z M 7 19 L 15 19"
                                : "M 11 4 L 4 12 L 8 12 L 8 18 L 14 18 L 14 12 L 18 12 Z")
                            : cap.token === "hide"
                            ? "M 5 8 L 11 14 L 17 8 M 6 17 L 16 17"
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
                visible: cap.token !== "BackSpace" && cap.token !== "shift"
                    && cap.token !== "hide" && cap.token !== "Return" && cap.token !== "space"
                text: keys.labelFor(cap.token)
                color: cap.fg
                font.pixelSize: cap.compact ? 12 : (cap.token.length === 1 || cap.token === "emoji" ? 18 : 14)
                font.weight: cap.token.length === 1 ? Font.Normal : Font.Medium
            }
        }
    }
}
