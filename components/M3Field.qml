import QtQuick
import QtQuick.Controls.Basic as B
import "../singletons"

B.TextField {
    id: control
    signal fieldTapped()

    implicitHeight: 52
    implicitWidth: 200
    leftPadding: 18
    rightPadding: 18
    topPadding: 8
    bottomPadding: 8
    font.family: Theme.fontFamily
    font.pixelSize: Theme.sp(16)
    color: Theme.fgSurface
    placeholderTextColor: Theme.fgSurfaceVariant
    selectionColor: Theme.primary
    selectedTextColor: Theme.fgPrimary
    selectByMouse: true
    persistentSelection: true

    // Passive PointHandler observes taps without stealing cursor positioning
    // or text selection from TextField, so tapping an already-focused field
    // reliably re-opens the virtual keyboard after it was hidden.
    PointHandler {
        id: tapObserver
        target: null
        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Stylus | PointerDevice.Mouse
        property point pressPos: Qt.point(0, 0)
        property bool tracking: false
        onActiveChanged: {
            if (active) {
                pressPos = point.scenePosition;
                tracking = true;
            } else if (tracking) {
                tracking = false;
                const dx = point.scenePosition.x - pressPos.x;
                const dy = point.scenePosition.y - pressPos.y;
                if (dx * dx + dy * dy <= 196 && !control.readOnly) {
                    control.fieldTapped();
                }
            }
        }
    }

    background: Rectangle {
        radius: 20
        color: Theme.surfaceContainerHigh
        border.width: control.activeFocus ? 2 : 1
        border.color: control.activeFocus ? Theme.primary : Theme.outlineVariant
    }
}
