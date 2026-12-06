import QtQuick
import QtQuick.Templates as T
import "../singletons"

// Material 3 switch: 52 × 32 track inside a 48 px touch target. Not self-toggling: callers bind
// `checked` to singleton state and flip that state in onClicked, so the binding never breaks.
T.Switch {
    id: control

    checkable: false
    implicitWidth: 60
    implicitHeight: Theme.touch
    padding: 0
    hoverEnabled: true
    opacity: enabled ? 1 : 0.38
    Accessible.name: text

    indicator: Rectangle {
        id: track
        x: (control.width - width) / 2
        y: (control.height - height) / 2
        width: 52
        height: 32
        radius: 16
        color: control.checked ? Theme.primary : Theme.surfaceContainerHigh
        border.width: control.checked ? 0 : 2
        border.color: Theme.fgSurfaceVariant
        Behavior on color { ColorAnimation { duration: 120 } }

        Rectangle {
            property real thumbSize: control.down ? 28 : control.checked ? 24 : 16
            width: thumbSize
            height: thumbSize
            radius: thumbSize / 2
            x: (control.checked ? track.width - 16 : 16) - thumbSize / 2
            y: (track.height - thumbSize) / 2
            color: control.checked ? Theme.fgPrimary : Theme.fgSurfaceVariant
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on thumbSize { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 120 } }

            // State layer: hover/press halo around the thumb, focus ring around the track.
            Rectangle {
                anchors.centerIn: parent
                width: 40
                height: 40
                radius: 20
                color: control.checked ? Theme.primary : Theme.fgSurface
                opacity: control.down ? 0.14 : control.hovered ? 0.08 : 0
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: height / 2
            color: "transparent"
            border.width: control.visualFocus ? 2 : 0
            border.color: Theme.primary
        }
    }
    contentItem: Item {}
}
