import QtQuick 2.9
import "."

// A row of options with a highlight that slides to the chosen one. The options have
// equal widths, unless a long label needs more room.
Rectangle {
    id: segmented

    property var options: []        // List of labels
    property int currentIndex: -1
    readonly property real gap: 4 * Theme.u

    signal picked(int index)

    // Width of each option, set by measure()
    property var cells: []
    readonly property real total: width - 2 * gap

    implicitHeight: 44 * Theme.u
    radius: 14 * Theme.u
    color: Qt.rgba(1, 1, 1, 0.09)

    onTotalChanged: measure()

    function measure() {
        var labels = []
        var sum = 0
        var widest = 0
        for (var i = 0; i < repeater.count; i++) {
            var item = repeater.itemAt(i)
            var label = item ? item.labelWidth + 20 * Theme.u : 0
            labels.push(label)
            sum += label
            widest = Math.max(widest, label)
        }

        var equal = total / Math.max(1, labels.length)
        cells = labels.map(function(label) {
            if (widest <= equal) {
                return equal
            }
            // Share what is left, or shrink everything if there isn't enough
            return sum <= total ? label + (total - sum) / labels.length : label * total / sum
        })
    }

    function cellStart(index) {
        var x = gap
        for (var i = 0; i < index && i < cells.length; i++) {
            x += cells[i]
        }
        return x
    }

    Rectangle {
        id: thumb

        // Moves from option to option. The animation can't set the place and the width
        // themselves, because resizing the window would then start it.
        property real position: Math.max(0, segmented.currentIndex)
        readonly property int index: Math.max(0, Math.min(segmented.cells.length - 2, Math.floor(position)))
        readonly property real between: position - index
        readonly property real cell: segmented.cells[index] || 0
        readonly property real nextCell: segmented.cells[index + 1] || cell

        x: segmented.cellStart(index) + between * cell
        y: segmented.gap
        width: cell + between * (nextCell - cell)
        height: segmented.height - 2 * segmented.gap
        radius: segmented.radius - segmented.gap
        color: Theme.accent
        opacity: segmented.currentIndex >= 0 ? 1 : 0

        Behavior on position {
            enabled: segmented.visible && segmented.opacity > 0.5
            NumberAnimation { duration: Motion.ms.segment; easing.bezierCurve: Motion.curve.segment }
        }
        Behavior on opacity { NumberAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }
    }

    Repeater {
        id: repeater
        model: segmented.options

        Item {
            readonly property real labelWidth: label.implicitWidth
            onLabelWidthChanged: segmented.measure()

            x: segmented.cellStart(index)
            width: segmented.cells[index] || 0
            height: segmented.height

            Txt {
                id: label
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 8 * Theme.u)
                elide: Text.ElideRight
                text: modelData
                size: 15
                font.weight: Font.DemiBold
                color: index === segmented.currentIndex || cellMouse.containsMouse ? Theme.text : Theme.textDim
                Behavior on color { ColorAnimation { duration: Motion.ms.segmentColor; easing.bezierCurve: Motion.curve.segmentColor } }
            }

            MouseArea {
                id: cellMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: segmented.picked(index)
            }
        }

        onItemAdded: segmented.measure()
        onItemRemoved: segmented.measure()
    }
}
