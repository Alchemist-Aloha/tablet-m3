import QtQuick
import QtQuick.Shapes
import QtQuick.Templates as T
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import "../components"
import "../singletons"

Layer {
    id: bar
    visible: true
    implicitHeight: 28
    anchors { top: true; left: true; right: true }
    // Reserve 27 logical px (exact 72.0 physical px at 8/3 scale, leaving 1832.0 exact
    // physical px for tiled windows) while painting 28px so no fractional-scale seam ever shows.
    exclusiveZone: 27
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "tablet-m3-status"
    color: Theme.surface
    mask: Region { item: leftTouchArea }

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.ready && battery.isPresent
    readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging
        || battery.state === UPowerDeviceState.PendingCharge)
    readonly property int charge: hasBattery ? Math.max(0, Math.min(100, Math.round(battery.percentage * 100))) : 0
    readonly property string network: Compositor.networkLabel.replace(/\r?\n/g, " · ")
        || (Compositor.wifiEnabled ? qsTr("Wi-Fi") : "")

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // Measured scanout rate (follows content with VRR); the helper runs only while shown.
    property string refreshRate: ""
    Process {
        running: ShellState.showRefreshRate
        command: ["python3", Quickshell.shellDir + "/bin/tablet-m3-refresh"]
        stdout: SplitParser { onRead: line => bar.refreshRate = line.trim() }
        onRunningChanged: if (!running) bar.refreshRate = ""
    }

    component StatusActionBtn: T.AbstractButton {
        id: sbtn
        property string svgPath: ""
        property bool activeState: false
        implicitWidth: 44
        implicitHeight: 28
        focusPolicy: Qt.NoFocus
        hoverEnabled: true

        onPressed: Haptics.uiTick()

        scale: sbtn.down ? 0.90 : 1.0
        Behavior on scale { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }

        background: Rectangle {
            anchors.centerIn: parent
            width: 40
            height: 24
            radius: 10
            color: sbtn.activeState ? Theme.primaryContainer
                 : sbtn.down ? Theme.surfaceContainerHigh
                 : sbtn.hovered ? Theme.surfaceContainer
                 : "transparent"
            border.width: sbtn.activeState ? 1 : 0
            border.color: Theme.primary
        }

        contentItem: Item {
            Shape {
                anchors.centerIn: parent
                width: 16; height: 16
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: sbtn.activeState ? Theme.fgPrimaryContainer : Theme.fgSurface
                    strokeWidth: 1.65
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: sbtn.svgPath }
                }
            }
        }
    }

    // Left status-bar actions (Multitask + On-screen keyboard), masked clickable
    Item {
        id: leftTouchArea
        visible: !ShellState.locked
        x: 0
        y: 0
        width: 108
        height: parent.height

        Row {
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 6

            StatusActionBtn {
                Accessible.name: qsTr("Recent apps")
                activeState: ShellState.recentsOpen
                svgPath: "M 3 5 L 11 5 L 11 13 L 3 13 Z M 5.5 2.5 L 13.5 2.5 L 13.5 10.5"
                onClicked: {
                    if (ShellState.recentsOpen) ShellState.closePanels();
                    else ShellState.showRecents();
                }
            }

            StatusActionBtn {
                Accessible.name: ShellState.oskRequested ? qsTr("Hide keyboard") : qsTr("Show keyboard")
                activeState: ShellState.oskRequested
                enabled: !ShellState.oskBlocked && !ShellState.recentsOpen && ShellState.shadeProgress <= 0.02
                opacity: enabled ? 1.0 : 0.35
                svgPath: "M 1.5 4 L 14.5 4 L 14.5 12 L 1.5 12 Z M 4 6.5 L 5 6.5 M 7 6.5 L 8 6.5 M 10 6.5 L 11 6.5 M 12 6.5 L 12.5 6.5 M 4 8.5 L 5 8.5 M 7 8.5 L 8 8.5 M 10 8.5 L 11 8.5 M 5.5 10.5 L 10.5 10.5"
                onClicked: ShellState.toggleOsk()
            }
        }
    }

    // Unread notification indicator pill (right beside the left action buttons, under topEdge pull zone)
    Rectangle {
        anchors { left: leftTouchArea.right; leftMargin: 4; verticalCenter: parent.verticalCenter }
        visible: !ShellState.locked && ShellState.notificationCount > 0
        width: notifRow.implicitWidth + 12
        height: 18
        radius: 9
        color: Theme.primaryContainer

        Row {
            id: notifRow
            anchors.centerIn: parent
            spacing: 4

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: Theme.primary
            }
            M3Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ShellState.notificationCount > 9 ? "9+" : String(ShellState.notificationCount)
                color: Theme.fgPrimaryContainer
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }

    // Centered clock
    M3Text {
        anchors.centerIn: parent
        color: Theme.fgSurface
        font.pixelSize: 13
        font.weight: Font.DemiBold
        text: Qt.formatTime(clock.date, "H:mm")
    }

    Row {
        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
        spacing: 9

        // Refresh rate
        M3Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: ShellState.showRefreshRate && bar.refreshRate.length > 0
            color: Theme.fgSurfaceVariant
            font.pixelSize: 12
            text: qsTr("%1 Hz").arg(bar.refreshRate)
            Accessible.name: qsTr("Refresh rate %1 hertz").arg(bar.refreshRate)
        }

        // Night Light indicator
        Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            visible: Compositor.nightLightEnabled
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.primary
                strokeWidth: 1.5
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M 9.5 2 A 5.5 5.5 0 1 0 12 9.5 A 4.2 4.2 0 0 1 9.5 2 Z" }
            }
        }

        // Do Not Disturb indicator
        Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            visible: ShellState.dnd
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.primary
                strokeWidth: 1.5
                capStyle: ShapePath.RoundCap
                PathSvg { path: "M 7 1 A 6 6 0 1 0 7 13 A 6 6 0 1 0 7 1 Z M 4 7 L 10 7" }
            }
        }

        // Power Saver badge
        Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            visible: Compositor.powerProfile === "power-saver"
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.primary
                strokeWidth: 1.5
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M 3 11 C 3 5 8 2 12 2 C 12 7 9 11 3 11 Z M 3 11 L 8 6" }
            }
        }

        // Bluetooth indicator
        Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            visible: Compositor.bluetoothEnabled
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.fgSurface
                strokeWidth: 1.4
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M 4 4.5 L 10 9.5 L 7 12.5 L 7 1.5 L 10 4.5 L 4 9.5" }
            }
        }

        // Wi-Fi icon
        Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16
            visible: Compositor.wifiEnabled
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.fgSurface
                strokeWidth: 1.6
                capStyle: ShapePath.RoundCap
                PathSvg { path: "M 1 6 Q 8 0 15 6 M 3.5 8.8 Q 8 5.4 12.5 8.8 M 6 11.3 Q 8 9.8 10 11.3 M 8 14 L 8.05 14" }
            }
        }

        M3Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, bar.width / 4)
            color: Theme.fgSurfaceVariant
            font.pixelSize: 12
            text: bar.network
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }

        // Battery with charging bolt indicator
        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: bar.hasBattery
            width: 21; height: 12

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 11; radius: 2.5
                color: "transparent"
                border.width: 1.2
                border.color: bar.charging ? Theme.primary : Theme.fgSurfaceVariant

                Rectangle {
                    x: 2; y: 2
                    width: Math.round((parent.width - 4) * bar.charge / 100)
                    height: parent.height - 4
                    radius: 1
                    color: bar.charge <= 15 && !bar.charging ? Theme.error
                         : bar.charging ? Theme.primary : Theme.fgSurface
                }

                Shape {
                    anchors.centerIn: parent
                    width: 8; height: 9
                    visible: bar.charging
                    ShapePath {
                        fillColor: Theme.surface
                        strokeColor: Theme.surface
                        strokeWidth: 0.6
                        PathSvg { path: "M 5 0 L 1 5 L 4 5 L 3 9 L 7 4 L 4 4 Z" }
                    }
                }
            }
            Rectangle {
                x: 19
                anchors.verticalCenter: parent.verticalCenter
                width: 2; height: 4; radius: 1
                color: bar.charging ? Theme.primary : Theme.fgSurfaceVariant
            }
        }

        M3Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: bar.hasBattery
            color: bar.charging ? Theme.primary : Theme.fgSurface
            font.pixelSize: 12
            font.weight: bar.charging ? Font.Medium : Font.Normal
            text: qsTr("%1%").arg(bar.charge)
            Accessible.name: qsTr("Battery %1 percent").arg(bar.charge)
        }
    }
}
