import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import QtCore
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../components"
import "../singletons"

Scope {
    id: root

    function close(): void {
        ShellState.settingsOpen = false
        ShellState.settingsWindow = false
    }

    Layer {
        id: overlay
        readonly property real progress: ShellState.clamp(ShellState.settingsProgress)
        readonly property real spatial: ShellState.settingsProgress
        visible: !ShellState.locked && ShellState.settingsProgress > 0.005 && !ShellState.settingsWindow
        anchors { top: true; bottom: true; left: true; right: true }
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: ShellState.settingsOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.namespace: "tablet-m3-settings"
        mask: Region {
            width: ShellState.settingsOpen ? overlay.width : 0
            height: ShellState.settingsOpen ? overlay.height : 0
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.scrimFor(0.55 * overlay.progress)
            MouseArea {
                anchors.fill: parent
                onClicked: mouse => {
                    if (mouse.x < sheet.x || mouse.x >= sheet.x + sheet.width || mouse.y < sheet.y || mouse.y >= sheet.y + sheet.height)
                        root.close()
                }
            }
        }

        Rectangle {
            id: sheet
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24 - Math.round(24 * (1 - overlay.spatial))
            width: Math.min(768, parent.width - 32)
            height: Math.min(840, parent.height - 52)
            scale: 0.96 + 0.04 * overlay.spatial
            opacity: ShellState.clamp(overlay.progress * 1.4)
            radius: 32
            color: Theme.surfaceContainer

            SettingsContent {
                anchors.fill: parent
                visible: overlay.visible && ShellState.settingsOpen
                outputName: overlay.screen ? overlay.screen.name : Compositor.outputName
                bottomInset: Math.max(0, Math.round((ShellState.oskHeight - 24) * ShellState.oskProgress))
                onDismiss: root.close()
            }
        }
    }

    FloatingWindow {
        id: standalone
        visible: !ShellState.locked && ShellState.settingsOpen && ShellState.settingsWindow
        title: "Tablet settings"
        color: Theme.surfaceContainer
        minimumSize: Qt.size(490, 500)
        implicitWidth: 724
        implicitHeight: 696
        onClosed: root.close()

        SettingsContent {
            anchors.fill: parent
            visible: standalone.visible
            outputName: standalone.screen ? standalone.screen.name : Compositor.outputName
            bottomInset: Math.round(ShellState.oskHeight * ShellState.oskProgress)
            onDismiss: root.close()
        }
    }

    component SectionTitle: M3Text {
        Layout.fillWidth: true
        font.pixelSize: Theme.sp(14)
        font.weight: Font.DemiBold
        color: Theme.primary
    }

    component SettingText: M3Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.pixelSize: Theme.sp(15)
        color: Theme.fgSurfaceVariant
    }

    component Divider: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 8
        Layout.bottomMargin: 8
        implicitHeight: 1
        color: Theme.outlineVariant
    }

    component SettingsContent: FocusScope {
        id: body
        required property string outputName
        property int bottomInset: 0
        readonly property real currentScale: outputName ? Compositor.outputScale(outputName) : 0
        readonly property real smallerScale: Compositor.nextScale(outputName, currentScale, false)
        readonly property real largerScale: Compositor.nextScale(outputName, currentScale, true)
        readonly property int currentHz: outputName ? Compositor.outputRefreshRate(outputName) : 0
        property bool addingDockApp: false
        readonly property var availableDockAdditions: {
            if (!addingDockApp) return []
            const entries = DesktopEntries.applications.values
            const dockList = ShellState.toList(ShellState.dockApps)
            const out = []
            for (let i = 0; i < entries.length; ++i) {
                const a = entries[i]
                if (!dockList.includes(a.id)) out.push(a)
            }
            return out.sort((a, b) => (a.name || a.id).localeCompare(b.name || b.id))
        }

        function iconSource(iconName) {
            if (!iconName) return Qt.resolvedUrl("../components/GenericApp.svg")
            return iconName.startsWith("/")
                ? "file://" + iconName.split("/").map(encodeURIComponent).join("/")
                : Quickshell.iconPath(iconName, true) || Qt.resolvedUrl("../components/GenericApp.svg")
        }

        signal dismiss()

        focus: true
        Keys.onEscapePressed: {
            if (ShellState.oskTarget === location) ShellState.hideOsk()
            else dismiss()
        }

        onVisibleChanged: {
            if (visible) {
                location.text = ShellState.weatherLocation
                body.addingDockApp = false
                scroller.contentY = 0
                Compositor.chargeLimitError = ""
                Compositor.refreshChargeLimit()
                body.forceActiveFocus()
            } else {
                if (ShellState.oskTarget === location) ShellState.hideOsk()
                if (picker.visible) picker.reject()
            }
        }

        function saveLocation(): void {
            const locationName = location.text.trim()
            ShellState.weatherLocation = locationName
            location.text = locationName
            if (ShellState.oskTarget === location) ShellState.hideOsk()
        }

        function openKeyboard(): void {
            location.forceActiveFocus()
            ShellState.openOsk(location)
        }

        Connections {
            target: ShellState
            function onLocalOskRequested() {
                if (body.visible && !picker.visible) body.openKeyboard()
            }
        }

        Dialogs.FileDialog {
            id: picker
            title: "Choose a wallpaper"
            acceptLabel: "Set wallpaper"
            fileMode: Dialogs.FileDialog.OpenFile
            options: Dialogs.FileDialog.ReadOnly | Dialogs.FileDialog.DontUseNativeDialog
            currentFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
            nameFilters: ["Images (*.jpg *.jpeg *.png *.webp *.avif *.bmp)"]
            Component.onCompleted: {
                if (Quickshell.hasQtVersion(6, 10)) picker["popupType"] = Controls.Popup.Item
            }
            onAccepted: {
                if (!body.visible || ShellState.locked) return
                const url = String(selectedFile)
                if (url.startsWith("file:///")) Compositor.setWallpaper(decodeURIComponent(url.slice(7)))
            }
        }

        RowLayout {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.topMargin: 12
            spacing: 12
            height: 56

            M3Text {
                Layout.fillWidth: true
                text: "Tablet settings"
                font.pixelSize: 28
            }
            M3Button {
                filled: true
                text: "Done"
                onClicked: {
                    Haptics.uiTick()
                    body.dismiss()
                }
            }
        }

        Flickable {
            id: scroller
            anchors.top: header.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: body.bottomInset + 16
            contentHeight: sections.implicitHeight + 16
            contentWidth: width
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            flickableDirection: Flickable.VerticalFlick
            Controls.ScrollBar.vertical: Controls.ScrollBar { interactive: false }

            onHeightChanged: {
                if (ShellState.oskTarget === location && ShellState.oskRequested) {
                    const bottom = weatherControls.mapToItem(contentItem, 0, weatherControls.height).y + 12
                    contentY = Math.min(Math.max(0, contentHeight - height), Math.max(contentY, bottom - height))
                }
            }

            ColumnLayout {
                id: sections
                x: 24
                y: 8
                width: scroller.width - 48
                spacing: 12

                SectionTitle { text: "Navigation and haptics" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Navigation mode" }
                    M3Button {
                        text: "Gestures"
                        selected: ShellState.navMode === "gesture"
                        onClicked: {
                            Haptics.uiTick()
                            ShellState.navMode = "gesture"
                        }
                    }
                    M3Button {
                        text: "3-Button"
                        selected: ShellState.navMode === "buttons"
                        onClicked: {
                            Haptics.uiTick()
                            ShellState.navMode = "buttons"
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Keyboard keystroke haptics" }
                    M3Switch {
                        text: "Keyboard keystroke haptics"
                        checked: ShellState.keyHaptics
                        onClicked: {
                            ShellState.keyHaptics = !ShellState.keyHaptics
                            if (ShellState.keyHaptics) Haptics.test()
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "UI and gesture haptics" }
                    M3Switch {
                        text: "UI and gesture haptics"
                        checked: ShellState.uiHaptics
                        onClicked: {
                            ShellState.uiHaptics = !ShellState.uiHaptics
                            if (ShellState.uiHaptics) Haptics.uiTick()
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Haptic strength" }
                    Repeater {
                        model: [
                            { label: "Off", value: 0 },
                            { label: "Light", value: 40 },
                            { label: "Medium", value: 70 },
                            { label: "Strong", value: 100 }
                        ]
                        delegate: M3Button {
                            required property var modelData
                            text: modelData.label
                            selected: ShellState.hapticStrength === modelData.value
                            onClicked: {
                                ShellState.hapticStrength = modelData.value
                                if (modelData.value > 0) Haptics.test()
                            }
                        }
                    }
                }

                Divider {}
                SectionTitle { text: "Display and windows" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Night light (warm blue-light filter)" }
                    M3Switch {
                        text: "Night light (warm blue-light filter)"
                        checked: Compositor.nightLightEnabled
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.toggleNightLight()
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Adaptive brightness" }
                    M3Switch {
                        text: "Adaptive brightness"
                        checked: Compositor.autoBrightnessEnabled
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.toggleAutoBrightness()
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Screen rotation" }
                    M3Button {
                        text: "Rotate 90°"
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.rotateStep()
                        }
                    }
                    M3Button {
                        text: ShellState.rotationLocked ? "Locked" : "Auto-rotate"
                        selected: ShellState.rotationLocked
                        Accessible.name: ShellState.rotationLocked ? "Enable automatic rotation" : "Lock screen rotation"
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.setRotationLocked(!ShellState.rotationLocked)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Screen timeout" }
                    Repeater {
                        model: [{ label: "30s", value: 30 }, { label: "1m", value: 60 }, { label: "2m", value: 120 }, { label: "5m", value: 300 }, { label: "10m", value: 600 }, { label: "Never", value: 0 }]
                        delegate: M3Button {
                            required property var modelData
                            text: modelData.label
                            selected: ShellState.screenTimeout === modelData.value
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.screenTimeout = modelData.value
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: body.outputName === "DSI-1"
                    SettingText { text: body.currentHz > 0 ? "Refresh rate · " + body.currentHz + " Hz" : "Refresh rate" }
                    Repeater {
                        model: [60, 90, 120, 144, 165]
                        delegate: M3Button {
                            required property int modelData
                            text: modelData + "Hz"
                            selected: Math.abs(body.currentHz - modelData) <= 2
                            onClicked: {
                                Haptics.uiTick()
                                Compositor.setRefreshRate(body.outputName, modelData)
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: body.currentScale > 0 ? "Display scale · " + Math.round(body.currentScale * 100) + "%" : "Display scale · Unavailable" }
                    M3Button {
                        text: "Smaller"
                        Accessible.name: "Decrease display scale"
                        enabled: body.smallerScale < body.currentScale
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.setScale(body.outputName, body.smallerScale)
                        }
                    }
                    M3Button {
                        text: "Larger"
                        Accessible.name: "Increase display scale"
                        enabled: body.largerScale > body.currentScale
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.setScale(body.outputName, body.largerScale)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Text size · " + Math.round(ShellState.fontScale * 100) + "%" }
                    Repeater {
                        model: [
                            { label: "Small", value: 0.9 },
                            { label: "Default", value: 1.0 },
                            { label: "Large", value: 1.15 },
                            { label: "XL", value: 1.3 }
                        ]
                        delegate: M3Button {
                            required property var modelData
                            text: modelData.label
                            selected: Math.abs(ShellState.fontScale - modelData.value) < 0.02
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.fontScale = modelData.value
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Window gaps · " + Compositor.decorationGaps + " dp" }
                    M3Button {
                        text: "Less"
                        Accessible.name: "Reduce window gaps"
                        enabled: Compositor.decorationGaps > 0
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.setDecoration(Math.max(0, Compositor.decorationGaps - 2), Compositor.decorationBlur)
                        }
                    }
                    M3Button {
                        text: "More"
                        Accessible.name: "Increase window gaps"
                        enabled: Compositor.decorationGaps < 24
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.setDecoration(Math.min(24, Compositor.decorationGaps + 2), Compositor.decorationBlur)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Reduce motion" }
                    M3Switch {
                        text: "Reduce motion"
                        checked: ShellState.reduceMotion
                        onClicked: {
                            Haptics.uiTick()
                            ShellState.reduceMotion = !ShellState.reduceMotion
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Window blur" }
                    M3Switch {
                        text: "Window blur"
                        checked: Compositor.decorationBlur
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.setDecoration(Compositor.decorationGaps, !Compositor.decorationBlur)
                        }
                    }
                }
                M3Text {
                    Layout.fillWidth: true
                    text: Compositor.settingsError
                    visible: text.length > 0
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.pixelSize: 14
                    color: Theme.error
                }

                Divider { visible: Compositor.chargeLimitSupported }
                SectionTitle {
                    text: "Battery"
                    visible: Compositor.chargeLimitSupported
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: Compositor.chargeLimitSupported
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        SettingText {
                            text: Compositor.chargeLimitStart > 0 && Compositor.chargeLimitEnd > 0 && Compositor.chargeLimitStart < Compositor.chargeLimitEnd
                                ? "Charge limit · " + Compositor.chargeLimitStart + "–" + Compositor.chargeLimitEnd + "%"
                                : Compositor.chargeLimitEnd > 0
                                    ? "Charge limit · " + Compositor.chargeLimitEnd + "%"
                                    : "Charge limit"
                        }
                        M3Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            font.pixelSize: 13
                            color: Theme.fgSurfaceVariant
                            opacity: 0.78
                            text: Compositor.chargeLimitStart > 0 && Compositor.chargeLimitEnd > 0 && Compositor.chargeLimitStart < Compositor.chargeLimitEnd
                                ? "Stop charging at " + Compositor.chargeLimitEnd + "%, resume below " + Compositor.chargeLimitStart + "%"
                                : Compositor.chargeLimitEnd > 0
                                    ? "Stop charging at " + Compositor.chargeLimitEnd + "% to protect battery health"
                                    : "Limit maximum charge to protect battery health"
                        }
                    }
                    M3Switch {
                        text: "Charge limit"
                        checked: Compositor.chargeLimitEnabled
                        enabled: !Compositor.chargeLimitBusy
                        onClicked: {
                            Haptics.uiTick()
                            Compositor.toggleChargeLimit()
                        }
                    }
                }
                M3Text {
                    Layout.fillWidth: true
                    text: Compositor.chargeLimitError
                    visible: Compositor.chargeLimitSupported && text.length > 0
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.pixelSize: 14
                    color: Theme.error
                }

                Divider {}
                SectionTitle { text: "Status bar" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Screen refresh rate" }
                    M3Button {
                        text: ShellState.showRefreshRate ? "Show" : "Hide"
                        selected: ShellState.showRefreshRate
                        onClicked: {
                            Haptics.uiTick()
                            ShellState.showRefreshRate = !ShellState.showRefreshRate
                        }
                    }
                }

                Divider {}
                SectionTitle { text: "Lock screen" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Lock screen notifications" }
                    M3Button {
                        text: ShellState.lockNotifications ? "Show" : "Hide"
                        selected: ShellState.lockNotifications
                        onClicked: {
                            Haptics.uiTick()
                            ShellState.lockNotifications = !ShellState.lockNotifications
                        }
                    }
                }

                Divider {}
                SectionTitle { text: "Appearance" }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 132
                    radius: 22
                    color: Theme.surfaceContainerHigh
                    clip: true

                    Image {
                        id: preview
                        anchors.fill: parent
                        source: body.visible && ShellState.wallpaper.startsWith("/") ? "file://" + ShellState.wallpaper.split("/").map(encodeURIComponent).join("/") : ""
                        sourceSize.width: Math.round(width)
                        sourceSize.height: Math.round(height)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                    M3Text {
                        anchors.centerIn: parent
                        visible: preview.status !== Image.Ready
                        text: preview.status === Image.Error ? "Wallpaper preview unavailable" : "Wallpaper preview"
                        font.pixelSize: 15
                        color: Theme.fgSurfaceVariant
                    }
                }
                M3Button {
                    text: "Choose wallpaper"
                    onClicked: {
                        Haptics.uiTick()
                        if (ShellState.oskTarget === location) ShellState.hideOsk()
                        picker.open()
                    }
                }

                Divider {}
                SectionTitle { text: "Pinned controls" }
                SettingText { text: "Choose which tiles appear in Quick Settings." }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { id: "wifi", label: "Wi-Fi" },
                            { id: "bluetooth", label: "Bluetooth" },
                            { id: "rotation", label: "Rotation" },
                            { id: "dnd", label: "Do not disturb" },
                            { id: "nightlight", label: "Night light" },
                            { id: "autobrightness", label: "Adaptive brightness" },
                            { id: "power", label: "Power mode" },
                            { id: "screenshot", label: "Screenshot" }
                        ]
                        delegate: M3Button {
                            required property var modelData
                            text: modelData.label
                            selected: ShellState.toList(ShellState.quickTiles).includes(modelData.id)
                            Accessible.name: (selected ? "Unpin " : "Pin ") + text
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.toggleTile(modelData.id)
                            }
                        }
                    }
                }
                Divider {}
                SectionTitle { text: "Home and dock" }
                SettingText { text: "Long-press and drag icons on Home or the dock to reorder, or drag apps between Home and the dock. Pinned dock apps do not duplicate on Home pages." }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    SettingText { text: "Dock apps · " + ShellState.dockApps.length + " / " + ShellState.maxDockApps }
                    M3Button {
                        text: body.addingDockApp ? "Done adding" : "Add app"
                        selected: body.addingDockApp
                        enabled: body.addingDockApp || ShellState.dockApps.length < ShellState.maxDockApps
                        onClicked: {
                            Haptics.uiTick()
                            body.addingDockApp = !body.addingDockApp
                        }
                    }
                    M3Button {
                        text: "Reset home order"
                        enabled: ShellState.toList(ShellState.homeOrder).length > 0
                        onClicked: {
                            Haptics.uiTick()
                            ShellState.resetHomeOrder()
                        }
                    }
                }
                SettingText {
                    text: "No apps pinned to the dock."
                    visible: ShellState.dockApps.length === 0
                }
                Repeater {
                    model: ShellState.dockApps
                    delegate: RowLayout {
                        required property string modelData
                        required property int index
                        readonly property var appEntry: DesktopEntries.byId(modelData)
                        readonly property string appName: appEntry?.name || modelData
                        Layout.fillWidth: true
                        spacing: 8
                        IconImage {
                            implicitSize: 28
                            asynchronous: true
                            source: body.iconSource(appEntry ? appEntry.icon : modelData)
                        }
                        M3Text {
                            Layout.fillWidth: true
                            text: appName
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: 15
                        }
                        M3Button {
                            text: "←"
                            Accessible.name: "Move " + appName + " left in Dock"
                            enabled: index > 0
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.moveDockApp(index, index - 1)
                            }
                        }
                        M3Button {
                            text: "→"
                            Accessible.name: "Move " + appName + " right in Dock"
                            enabled: index < ShellState.dockApps.length - 1
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.moveDockApp(index, index + 1)
                            }
                        }
                        M3Button {
                            text: "Remove"
                            Accessible.name: "Unpin " + appName + " from Dock"
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.unpinFromDock(modelData)
                            }
                        }
                    }
                }
                Flow {
                    visible: body.addingDockApp
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: body.availableDockAdditions
                        delegate: M3Button {
                            required property var modelData
                            text: "+ " + (modelData.name || modelData.id)
                            enabled: ShellState.dockApps.length < ShellState.maxDockApps
                            onClicked: {
                                Haptics.uiTick()
                                ShellState.pinToDock(modelData.id)
                                if (ShellState.dockApps.length >= ShellState.maxDockApps)
                                    body.addingDockApp = false
                            }
                        }
                    }
                }

                Divider {}
                SectionTitle { text: "Weather" }
                SettingText { text: "Enter a city to show local weather. Leave blank to turn it off." }
                RowLayout {
                    id: weatherControls
                    Layout.fillWidth: true
                    spacing: 8
                    M3Field {
                        id: location
                        Layout.fillWidth: true
                        Layout.minimumWidth: 96
                        text: ShellState.weatherLocation
                        placeholderText: "City name"
                        Accessible.name: "Weather location"
                        onAccepted: body.saveLocation()
                        onFieldTapped: body.openKeyboard()
                    }
                    M3Button {
                        text: ShellState.oskTarget === location && ShellState.oskRequested ? "Hide keys" : "Keyboard"
                        selected: ShellState.oskTarget === location && ShellState.oskRequested
                        onClicked: {
                            Haptics.uiTick()
                            if (selected) ShellState.hideOsk()
                            else body.openKeyboard()
                        }
                    }
                    M3Button {
                        text: "Save"
                        filled: true
                        enabled: location.text.trim() !== ShellState.weatherLocation
                        onClicked: {
                            Haptics.uiTick()
                            body.saveLocation()
                        }
                    }
                }

                Divider {}
                SectionTitle { text: "Shell mode" }
                SettingText { text: "Close the tablet shell and return to your Noctalia session." }
                M3Button {
                    text: "Switch to Noctalia"
                    onClicked: Compositor.modeNoctalia()
                }
            }
        }
    }
}
