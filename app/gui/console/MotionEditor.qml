import QtQuick 2.9
import "."
import "easings.js" as Easings

// Duration and curve of one animation in the motion panel
Column {
    id: editor

    property var token
    readonly property int ms: Motion.msOf(token)
    readonly property string curve: Motion.curveOf(token)
    readonly property int maxMs: 2000

    spacing: 12 * Theme.u
    topPadding: 6 * Theme.u
    bottomPadding: 14 * Theme.u

    Item {
        width: parent.width
        height: 34 * Theme.u

        PushButton {
            id: less
            width: 34 * Theme.u
            height: parent.height
            radius: 10 * Theme.u
            padding: 0
            text: "\u2212"
            activeFocusOnTab: false
            onClicked: Motion.setMs(editor.token, editor.ms - 10)
        }

        Item {
            id: slider
            anchors.left: less.right
            anchors.right: more.left
            anchors.leftMargin: 16 * Theme.u
            anchors.rightMargin: 16 * Theme.u
            height: parent.height

            // The left half covers the short durations, where small steps matter most
            readonly property real position: Math.sqrt(Math.min(1, editor.ms / editor.maxMs))

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4 * Theme.u
                radius: height / 2
                color: Theme.fillStrongHover

                Rectangle {
                    width: parent.width * slider.position
                    height: parent.height
                    radius: height / 2
                    color: Theme.toggle
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: slider.width * slider.position - width / 2
                width: 18 * Theme.u
                height: width
                radius: width / 2
                color: "#ffffff"
            }
            MouseArea {
                anchors.fill: parent
                anchors.leftMargin: -9 * Theme.u
                anchors.rightMargin: -9 * Theme.u
                preventStealing: true
                function pick(mouse) {
                    var position = Math.max(0, Math.min(1, (mouse.x - 9 * Theme.u) / slider.width))
                    Motion.setMs(editor.token, Math.round(position * position * editor.maxMs / 10) * 10)
                }
                onPressed: function(mouse) { pick(mouse) }
                onPositionChanged: function(mouse) { pick(mouse) }
            }
        }

        PushButton {
            id: more
            anchors.right: parent.right
            width: 34 * Theme.u
            height: parent.height
            radius: 10 * Theme.u
            padding: 0
            text: "+"
            activeFocusOnTab: false
            onClicked: Motion.setMs(editor.token, editor.ms + 10)
        }
    }

    Rectangle {
        visible: editor.curve !== ""
        width: parent.width
        height: 150 * Theme.u
        radius: 14 * Theme.u
        color: Theme.fill

        MotionCurve {
            anchors.fill: parent
            anchors.leftMargin: 16 * Theme.u
            anchors.rightMargin: 16 * Theme.u
            curve: editor.curve
            handles: Motion.handlesOf(editor.token)
            editable: true
            onEdited: function(handles) { Motion.setCurve(editor.token, "Custom", handles) }
        }
    }

    // Moves with the duration and curve, including the speed of the whole UI
    Item {
        id: track
        visible: editor.curve !== ""
        width: parent.width
        height: 16 * Theme.u

        readonly property int duration: Motion.ms[editor.token.id]
        readonly property var points: Motion.curve[editor.token.id] || Easings.points("Linear")
        onDurationChanged: run.restart()
        onPointsChanged: run.restart()

        Rectangle {
            id: dot
            property real progress: 0
            // Leaves room for curves that overshoot
            x: (0.12 + 0.76 * progress) * (track.width - width)
            width: 16 * Theme.u
            height: width
            radius: width / 2
            color: Theme.toggle
        }

        SequentialAnimation {
            id: run
            running: track.visible
            loops: Animation.Infinite
            NumberAnimation { target: dot; property: "progress"; from: 0; to: 1; duration: track.duration; easing.bezierCurve: track.points }
            PauseAnimation { duration: 500 }
            NumberAnimation { target: dot; property: "progress"; from: 1; to: 0; duration: track.duration; easing.bezierCurve: track.points }
            PauseAnimation { duration: 500 }
        }
    }

    Grid {
        id: curves
        visible: editor.curve !== ""
        width: parent.width
        columns: 4
        spacing: 6 * Theme.u

        Repeater {
            model: editor.curve !== "" ? Easings.names : []

            Rectangle {
                readonly property bool current: modelData === editor.curve

                width: (curves.width - 3 * curves.spacing) / 4
                height: 58 * Theme.u
                radius: 10 * Theme.u
                color: current ? Theme.accent : curveMouse.containsMouse ? Theme.fillStrongHover : Theme.fill

                MotionCurve {
                    x: 14 * Theme.u
                    y: 3 * Theme.u
                    width: parent.width - 28 * Theme.u
                    height: 36 * Theme.u
                    curve: modelData
                    handles: modelData === "Custom" ? Motion.handlesOf(editor.token) : Easings.handles.Soft
                    color: parent.current ? Theme.text : Theme.sheetTextSoft
                    thickness: 1.5 * Theme.u
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4 * Theme.u
                    text: modelData
                    size: 11
                }
                MouseArea {
                    id: curveMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: Motion.setCurve(editor.token, modelData, Motion.handlesOf(editor.token))
                }
            }
        }
    }

    PushButton {
        visible: !!Motion.changes[editor.token.id]
        implicitHeight: 34 * Theme.u
        radius: 10 * Theme.u
        padding: 14 * Theme.u
        textSize: 13
        text: "Back to " + editor.token.ms + " ms" + (editor.token.curve ? ", " + editor.token.curve : "")
        activeFocusOnTab: false
        onClicked: Motion.reset(editor.token)
    }
}
