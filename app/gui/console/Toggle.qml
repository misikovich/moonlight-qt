import QtQuick 2.9
import "."

// Looks of an on/off switch. The row it belongs to handles the input.
Rectangle {
    id: toggle

    property bool checked
    property bool pressed

    width: 50 * Theme.u
    height: 28 * Theme.u
    radius: height / 2
    color: checked ? Theme.toggle : Qt.rgba(1, 1, 1, 0.2)
    Behavior on color { ColorAnimation { duration: Motion.ms.toggleColor; easing.bezierCurve: Motion.curve.toggleColor } }

    Rectangle {
        readonly property real gap: 3 * Theme.u

        // The animations change these from 0 to 1, so that resizing the window doesn't start them
        property real side: toggle.checked ? 1 : 0
        property real stretch: toggle.pressed ? 1 : 0

        y: gap
        x: gap + side * (toggle.width - width - 2 * gap)
        width: height * (1 + 0.22 * stretch)
        height: toggle.height - 2 * gap
        radius: height / 2
        color: "#ffffff"
        Behavior on side { NumberAnimation { duration: Motion.ms.toggle; easing.bezierCurve: Motion.curve.toggle } }
        Behavior on stretch { NumberAnimation { duration: Motion.ms.toggleStretch; easing.bezierCurve: Motion.curve.toggleStretch } }
    }
}
