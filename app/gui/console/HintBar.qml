import QtQuick 2.9
import "."

// Button tips along the bottom. Each hint is {button, text, action}, where
// button is A, B, X or Y and action is called when the tip is clicked. With texts,
// a list of everything that text can be, the hint always has room for the longest one.
Row {
    id: bar

    property var hints: []
    readonly property var keys: ({ "A": "Enter", "B": "Esc", "X": "O", "Y": "S" })

    spacing: 28 * Theme.u

    Repeater {
        model: bar.hints

        Item {
            width: content.width
            height: 32 * Theme.u

            Row {
                id: content
                spacing: 8 * Theme.u
                anchors.verticalCenter: parent.verticalCenter
                opacity: hintMouse.containsMouse ? 1 : 0.85

                KeyCap {
                    text: Theme.gamepad ? modelData.button : bar.keys[modelData.button]
                    anchors.verticalCenter: parent.verticalCenter
                }

                Txt {
                    width: Math.ceil(Math.max(implicitWidth, room.widest))
                    text: modelData.text
                    size: 14
                    color: hintMouse.containsMouse ? Theme.text : Theme.textDim
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Column {
                id: room
                readonly property real widest: width
                opacity: 0
                Repeater {
                    model: modelData.texts || []
                    Txt { text: modelData; size: 14 }
                }
            }

            MouseArea {
                id: hintMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: modelData.action()
            }
        }
    }
}
