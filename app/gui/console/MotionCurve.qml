import QtQuick 2.9
import "."
import "easings.js" as Easings

// Plot of a curve. Shows the handles of a custom curve if it is editable.
Item {
    id: plot

    property string curve
    property var handles: Easings.handles.Soft
    property bool editable: false
    property color color: Theme.text
    property real thickness: 2 * Theme.u

    // Part of the height above and below the range from 0 to 1, for curves that overshoot
    property real spare: 0.22

    signal edited(var handles)

    readonly property bool custom: curve === "Custom"

    function toX(x) { return x * width }
    function toY(y) { return height * (1 - spare - y * (1 - 2 * spare)) }

    onCurveChanged: canvas.requestPaint()
    onHandlesChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            var c = getContext("2d")
            c.reset()

            if (plot.editable) {
                c.strokeStyle = "rgba(255, 255, 255, 0.14)"
                c.lineWidth = 1
                c.beginPath()
                c.moveTo(0, plot.toY(0))
                c.lineTo(width, plot.toY(0))
                c.moveTo(0, plot.toY(1))
                c.lineTo(width, plot.toY(1))
                c.stroke()

                if (plot.custom) {
                    c.strokeStyle = "rgba(255, 255, 255, 0.45)"
                    c.beginPath()
                    c.moveTo(0, plot.toY(0))
                    c.lineTo(plot.toX(plot.handles[0]), plot.toY(plot.handles[1]))
                    c.moveTo(width, plot.toY(1))
                    c.lineTo(plot.toX(plot.handles[2]), plot.toY(plot.handles[3]))
                    c.stroke()
                }
            }

            var p = Easings.points(plot.curve, plot.handles)
            c.strokeStyle = plot.color
            c.lineWidth = plot.thickness
            c.lineJoin = "round"
            c.beginPath()
            c.moveTo(0, plot.toY(0))
            for (var i = 0; i < p.length; i += 6) {
                c.bezierCurveTo(plot.toX(p[i]), plot.toY(p[i + 1]), plot.toX(p[i + 2]), plot.toY(p[i + 3]),
                                plot.toX(p[i + 4]), plot.toY(p[i + 5]))
            }
            c.stroke()
        }
    }

    Repeater {
        model: plot.editable && plot.custom ? 2 : 0

        Rectangle {
            width: 14 * Theme.u
            height: width
            radius: width / 2
            x: plot.toX(plot.handles[2 * index]) - width / 2
            y: plot.toY(plot.handles[2 * index + 1]) - height / 2
            color: "#ffffff"
            border.color: Theme.accent
            border.width: 3 * Theme.u
        }
    }

    // Drags the handle that is closer to the mouse. Turns other curves into a custom one.
    MouseArea {
        property int handle: 0

        anchors.fill: parent
        enabled: plot.editable
        preventStealing: true

        function move(mouse) {
            var next = plot.handles.slice()
            var y = (1 - plot.spare - mouse.y / plot.height) / (1 - 2 * plot.spare)
            next[2 * handle] = Math.round(Math.max(0, Math.min(1, mouse.x / plot.width)) * 100) / 100
            next[2 * handle + 1] = Math.round(Math.max(-1, Math.min(2, y)) * 100) / 100
            plot.edited(next)
        }

        onPressed: function(mouse) {
            var distances = [0, 1].map(function(i) {
                var dx = plot.toX(plot.handles[2 * i]) - mouse.x
                var dy = plot.toY(plot.handles[2 * i + 1]) - mouse.y
                return dx * dx + dy * dy
            })
            handle = distances[0] <= distances[1] ? 0 : 1
        }
        onPositionChanged: function(mouse) { move(mouse) }
    }
}
