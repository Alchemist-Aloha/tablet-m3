import QtQuick
import QtQuick.Templates as T
import "../singletons"

T.Button {
    id: control
    property bool filled: false
    property bool selected: false
    property color foreground: filled ? Theme.fgPrimary : selected ? Theme.fgPrimaryContainer : Theme.fgSurface

    implicitWidth: Math.max(48, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(48, implicitContentHeight + topPadding + bottomPadding)
    leftPadding: 16
    rightPadding: 16
    topPadding: 8
    bottomPadding: 8
    hoverEnabled: true
    opacity: enabled ? 1 : 0.45
    font.family: Theme.fontFamily
    font.pixelSize: Theme.sp(14)
    font.weight: Font.DemiBold

    contentItem: M3Text {
        text: control.text
        color: control.foreground
        font: control.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: height / 2
        color: control.filled ? Theme.primary : control.selected ? Theme.primaryContainer : Theme.surfaceContainerHigh
        border.width: control.visualFocus ? 2 : 0
        border.color: control.foreground
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: control.foreground
            opacity: control.down ? 0.14 : control.hovered ? 0.08 : 0
        }
    }
}
