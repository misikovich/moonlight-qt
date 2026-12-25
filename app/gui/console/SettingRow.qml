import QtQuick 2.9
import "."

// Common part of all rows on the settings screen
Item {
    id: row

    property string label
    property string help
    property alias pressed: mouse.pressed
    readonly property bool hovered: mouse.containsMouse
    readonly property bool settingRow: true
    readonly property real baseHeight: 60 * Theme.u
    property real labelRoom: width * 0.62

    signal activated()

    width: parent ? parent.width : 0
    height: baseHeight
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.45

    Keys.onReturnPressed: activated()
    Keys.onEnterPressed: activated()
    Keys.onSpacePressed: activated()

    Rectangle {
        anchors.fill: parent
        radius: 16 * Theme.u
        color: row.activeFocus || row.hovered ? Theme.fillHover : Theme.fill
        border.color: Qt.rgba(1, 1, 1, row.activeFocus ? 1 : 0)
        border.width: 2.5 * Theme.u
        Behavior on color { ColorAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }
        Behavior on border.color { ColorAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            row.forceActiveFocus(Qt.MouseFocusReason)
            row.activated()
        }
    }

    Txt {
        x: 22 * Theme.u
        width: row.labelRoom
        height: row.baseHeight
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        maximumLineCount: 2
        wrapMode: Text.Wrap
        text: row.label
        size: 17
    }
}
