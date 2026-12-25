import QtQuick 2.9
import "."

// A button that dips when pressed. Also works from the keyboard and gamepad.
Item {
    id: button

    property string text
    property string icon
    property real iconSize: 18
    property string kind: "plain" // "primary", "plain" or "ghost"
    property string keyCap
    property real textSize: 15
    property real radius: 15 * Theme.u
    property real padding: 20 * Theme.u
    readonly property bool hovered: mouse.containsMouse
    readonly property bool primary: kind === "primary"

    signal clicked()

    implicitHeight: 46 * Theme.u
    implicitWidth: text ? row.width + 2 * padding : implicitHeight
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.4

    function activate() {
        if (visible && enabled) {
            clicked()
        }
    }

    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    Keys.onSpacePressed: activate()

    Item {
        anchors.fill: parent
        scale: mouse.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms.press; easing.bezierCurve: Motion.curve.press } }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -5 * Theme.u
            radius: button.radius + 5 * Theme.u
            color: "transparent"
            border.color: "#ffffff"
            border.width: 2.5 * Theme.u
            opacity: button.activeFocus ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }
        }

        Rectangle {
            anchors.fill: parent
            radius: button.radius
            color: button.primary ? (button.hovered ? "#dfe7ff" : "#ffffff")
                                  : button.kind === "ghost" ? (button.hovered ? Theme.fillStrong : Qt.rgba(1, 1, 1, 0))
                                                            : (button.hovered ? Theme.fillStrongHover : Theme.fillStrong)
            Behavior on color { ColorAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 9 * Theme.u

            KeyCap {
                visible: button.keyCap !== ""
                text: button.keyCap
                anchors.verticalCenter: parent.verticalCenter
            }

            Icon {
                visible: button.icon !== ""
                name: button.icon
                size: button.iconSize * Theme.u
                anchors.verticalCenter: parent.verticalCenter
            }

            Txt {
                visible: button.text !== ""
                text: button.text
                size: button.textSize
                font.weight: Font.DemiBold
                color: button.primary ? Theme.textDark : Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: button.activate()
    }
}
