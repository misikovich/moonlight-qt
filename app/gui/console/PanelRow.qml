import QtQuick 2.9
import "."

// A row with an icon tile in the PC panel
Item {
    id: row

    property string text
    property string detail
    property color dot: "transparent"
    property string icon: "monitor"
    property bool outlined: false
    property bool current: false
    property bool dimmed: false

    signal clicked()
    signal optionsRequested()

    width: parent ? parent.width : 0
    height: 60 * Theme.u
    activeFocusOnTab: true

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onMenuPressed: optionsRequested()
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_O) {
            event.accepted = true
            optionsRequested()
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 18 * Theme.u
        color: row.activeFocus ? Qt.rgba(1, 1, 1, 0.13) : mouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0)
        Behavior on color { ColorAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }
    }

    Rectangle {
        id: tile
        x: 8 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        width: 44 * Theme.u
        height: width
        radius: 13 * Theme.u
        color: row.outlined ? "transparent" : row.current ? "#6e6e75" : Theme.sheetTile
        border.color: Theme.sheetOutline
        border.width: row.outlined ? 2 * Theme.u : 0
        scale: mouse.pressed ? 0.88 : row.activeFocus ? 1.06 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms.press; easing.bezierCurve: Motion.curve.press } }

        Icon {
            anchors.centerIn: parent
            name: row.icon
            size: 22 * Theme.u
            opacity: row.dimmed ? 0.6 : 1
        }
    }

    Column {
        anchors.left: tile.right
        anchors.leftMargin: 14 * Theme.u
        anchors.right: check.left
        anchors.rightMargin: 8 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2 * Theme.u

        Txt {
            width: parent.width
            text: row.text
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Row {
            visible: row.detail !== ""
            spacing: 7 * Theme.u

            Rectangle {
                width: 7 * Theme.u
                height: width
                radius: width / 2
                color: row.dot
                anchors.verticalCenter: parent.verticalCenter
            }
            Txt {
                text: row.detail
                size: 13
                color: Theme.sheetTextDim
            }
        }
    }

    Icon {
        id: check
        anchors.right: parent.right
        anchors.rightMargin: 14 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        name: "check"
        size: 20 * Theme.u
        visible: row.current
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function(event) {
            if (event.button === Qt.RightButton) {
                row.optionsRequested()
            }
            else {
                row.clicked()
            }
        }
        onPressAndHold: row.optionsRequested()
    }
}
