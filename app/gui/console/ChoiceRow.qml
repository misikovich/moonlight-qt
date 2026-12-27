import QtQuick 2.9
import "."

// A setting with a few options. It shows the current one, and expands into a
// segmented control when it is chosen. Long lists expand into a grid instead.
//
// Each option is {text, shortText, value, confirm}. Options with confirm aren't picked
// just by moving over them, because they open a dialog. shortText is for the control.
SettingRow {
    id: row

    property var options: []
    property var value
    property string valueText        // Overrides the text of the current option
    property bool open: false

    readonly property bool grid: options.length > 8
    readonly property int columns: 5
    readonly property int valueIndex: indexOf(value)
    property int cursor: -1

    signal picked(var value)

    function indexOf(wanted) {
        for (var i = 0; i < options.length; i++) {
            if (options[i].value === wanted) {
                return i
            }
        }
        return -1
    }

    // How far it is unfolded, from 0 to 1. The animation can't set the height itself,
    // because resizing the window would then start it.
    property real unfolded: open ? 1 : 0

    height: baseHeight + unfolded * ((grid ? gridView.height : segments.height) + 14 * Theme.u)
    clip: true
    labelRoom: width * 0.36
    Behavior on unfolded { NumberAnimation { duration: Motion.ms.expand; easing.bezierCurve: Motion.curve.expand } }

    onValueIndexChanged: cursor = valueIndex
    onOpenChanged: cursor = valueIndex
    onActiveFocusChanged: if (!activeFocus) open = false
    Component.onCompleted: cursor = valueIndex

    onActivated: {
        if (open && cursor >= 0 && cursor !== valueIndex) {
            picked(options[cursor].value)
        }
        else if (open && cursor >= 0 && options[cursor].confirm) {
            picked(options[cursor].value)
        }
        open = !open
    }

    // Returns whether the key was used
    function move(delta) {
        var next = cursor + delta
        if (!open || next < 0 || next >= options.length) {
            return false
        }
        cursor = next
        if (!grid && !options[next].confirm) {
            picked(options[next].value)
        }
        return true
    }

    function choose(index) {
        forceActiveFocus(Qt.MouseFocusReason)
        cursor = index
        picked(options[index].value)
        if (grid) {
            open = false
        }
    }

    Keys.onLeftPressed: function(event) { event.accepted = move(-1) || open }
    Keys.onRightPressed: function(event) {
        if (!open) {
            open = true
        }
        else {
            move(1)
        }
    }
    Keys.onUpPressed: function(event) { event.accepted = open && grid && move(-columns) }
    Keys.onDownPressed: function(event) { event.accepted = open && grid && move(columns) }
    Keys.onEscapePressed: function(event) {
        event.accepted = open
        open = false
    }
    Keys.onBackPressed: function(event) {
        event.accepted = open
        open = false
    }

    // Current value
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 22 * Theme.u
        height: row.baseHeight
        spacing: 10 * Theme.u

        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: row.valueText || (row.valueIndex >= 0 ? row.options[row.valueIndex].text : "")
            color: Theme.textSoft
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron_right"
            size: 16 * Theme.u
            rotation: row.open ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: Motion.ms.expand; easing.bezierCurve: Motion.curve.expand } }
        }
    }

    Segmented {
        id: segments

        visible: !row.grid && opacity > 0
        enabled: row.open
        options: row.grid ? [] : row.options.map(function(option) { return option.shortText || option.text })
        currentIndex: row.cursor

        x: 14 * Theme.u
        y: row.baseHeight
        width: row.width - 28 * Theme.u
        opacity: row.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms.expandFade; easing.bezierCurve: Motion.curve.expandFade } }

        onPicked: function(index) { row.choose(index) }
    }

    Grid {
        id: gridView
        x: 14 * Theme.u
        y: row.baseHeight
        columns: row.columns
        spacing: 6 * Theme.u
        opacity: row.open ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms.expandFade; easing.bezierCurve: Motion.curve.expandFade } }

        Repeater {
            model: row.grid ? row.options : []

            Rectangle {
                width: (row.width - 28 * Theme.u - (row.columns - 1) * gridView.spacing) / row.columns
                height: 42 * Theme.u
                radius: 12 * Theme.u
                color: index === row.valueIndex ? Theme.accent : cellMouse.containsMouse ? Theme.fillStrongHover : Theme.fill
                border.color: "#ffffff"
                border.width: index === row.cursor && row.activeFocus ? 2 * Theme.u : 0

                Txt {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 12 * Theme.u)
                    elide: Text.ElideRight
                    text: modelData.text
                    size: 14
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: row.choose(index)
                }
            }
        }
    }
}
