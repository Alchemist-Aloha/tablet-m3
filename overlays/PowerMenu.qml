import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../components"
import "../singletons"

Layer {
    id: root
    visible: !ShellState.locked && revealSpring.value > 0.005
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "tablet-m3-power-menu"
    WlrLayershell.keyboardFocus: ShellState.powerMenuOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region {
        width: ShellState.powerMenuOpen ? root.width : 0
        height: ShellState.powerMenuOpen ? root.height : 0
    }

    readonly property real progress: ShellState.clamp(revealSpring.value)

    AndroidSpring {
        id: revealSpring
        stiffness: 520
        dampingRatio: 0.86
        minValue: 0
        maxValue: 1.04
    }

    Connections {
        target: ShellState
        function onPowerMenuOpenChanged() {
            revealSpring.animateTo(ShellState.powerMenuOpen && !ShellState.locked ? 1 : 0, 0);
            if (ShellState.powerMenuOpen) scene.forceActiveFocus();
        }
        function onLockedChanged() {
            if (ShellState.locked) revealSpring.snapTo(0);
        }
    }

    FocusScope {
        id: scene
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: ShellState.closePowerMenu()

        Rectangle {
            anchors.fill: parent
            color: Theme.scrimFor(0.48 * root.progress)
            TapHandler {
                enabled: ShellState.powerMenuOpen
                onTapped: {
                    Haptics.uiTick();
                    ShellState.closePowerMenu();
                }
            }
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(340, parent.width - 40)
            height: Math.min(contentCol.implicitHeight + 40, parent.height - 40)
            scale: Theme.reduceMotion ? 1.0 : 0.94 + 0.06 * revealSpring.value
            opacity: ShellState.clamp(root.progress * 1.4)
            radius: 28
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true

            TapHandler {}

            Flickable {
                anchors { fill: parent; margins: 20 }
                contentWidth: width
                contentHeight: contentCol.implicitHeight
                interactive: contentHeight > height
                clip: true

                ColumnLayout {
                    id: contentCol
                    width: parent.width
                    spacing: 10

                    M3Text {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 4
                        text: qsTr("Power options")
                        font.pixelSize: Theme.sp(22)
                        font.weight: Font.Medium
                    }

                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Screen off")
                        onClicked: {
                            Haptics.uiTick();
                            ShellState.closePowerMenu();
                            Compositor.powerAction("screen-off");
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Lock screen")
                        onClicked: {
                            Haptics.uiTick();
                            ShellState.closePowerMenu();
                            Compositor.requestLock();
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Sleep")
                        onClicked: {
                            Haptics.uiTick();
                            ShellState.closePowerMenu();
                            Compositor.powerAction("suspend");
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Log out")
                        onClicked: {
                            Haptics.heavy();
                            ShellState.closePowerMenu();
                            Compositor.powerAction("logout");
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Restart")
                        onClicked: {
                            Haptics.heavy();
                            ShellState.closePowerMenu();
                            Compositor.powerAction("reboot");
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Reboot to Fastboot")
                        onClicked: {
                            Haptics.heavy();
                            ShellState.closePowerMenu();
                            Compositor.powerAction("fastboot");
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        filled: true
                        text: qsTr("Power off")
                        onClicked: {
                            Haptics.heavy();
                            ShellState.closePowerMenu();
                            Compositor.powerAction("poweroff");
                        }
                    }
                    M3Button {
                        Layout.fillWidth: true
                        text: qsTr("Cancel")
                        onClicked: {
                            Haptics.uiTick();
                            ShellState.closePowerMenu();
                        }
                    }
                }
            }
        }
    }
}
