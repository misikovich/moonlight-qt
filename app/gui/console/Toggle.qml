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
    Behavior on color { ColorAnimation { duration: 220 } }

    Rectangle {
        readonly property real gap: 3 * Theme.u

        y: gap
        x: toggle.checked ? toggle.width - width - gap : gap
        width: toggle.pressed ? height * 1.22 : height
        height: toggle.height - 2 * gap
        radius: height / 2
        color: "#ffffff"
        Behavior on x { NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
    }
}
