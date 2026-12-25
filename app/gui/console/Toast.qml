import QtQuick 2.9
import "."

// Short notes at the top of the window that fade in and out on their own
Column {
    id: toasts

    property var messages: []
    property int timeout: 3000

    anchors.horizontalCenter: parent.horizontalCenter
    y: 28 * Theme.u
    width: Math.min(parent.width - 96 * Theme.u, 720 * Theme.u)
    spacing: 10 * Theme.u
    opacity: 0

    function show(list) {
        messages = list
        fade.restart()
    }

    Repeater {
        model: toasts.messages

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(toasts.width, label.implicitWidth + 44 * Theme.u)
            height: label.height + 26 * Theme.u
            radius: 16 * Theme.u
            color: Theme.panel
            border.color: Qt.rgba(1, 1, 1, 0.09)
            border.width: 1

            Txt {
                id: label
                anchors.centerIn: parent
                width: parent.width - 44 * Theme.u
                text: modelData
                size: 14
                color: Theme.textSoft
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
    }

    SequentialAnimation {
        id: fade
        NumberAnimation { target: toasts; property: "opacity"; to: 1; duration: Motion.ms.toast; easing.bezierCurve: Motion.curve.toast }
        PauseAnimation { duration: toasts.timeout }
        NumberAnimation { target: toasts; property: "opacity"; to: 0; duration: Motion.ms.toast; easing.bezierCurve: Motion.curve.toast }
    }
}
