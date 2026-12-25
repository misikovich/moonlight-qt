import QtQuick 2.9
import "."

// A PC on the start screen
Item {
    id: card

    property string name
    property string detail
    property color dot: "transparent"
    property string icon: "monitor"
    property bool asleep: false
    property bool outlined: false
    property bool selected: false
    property bool busy: false
    property int order: 0

    signal clicked()
    signal hovered()
    signal optionsRequested()

    readonly property real side: 176 * Theme.u
    readonly property alias tile: square

    width: side
    height: side + 80 * Theme.u

    // Come in one after another
    opacity: 0
    transform: [
        Translate { x: 90 * Theme.u * Motion.entranceX * card.drop; y: 26 * Theme.u * Motion.entranceY * card.drop },
        Scale {
            origin.x: card.width / 2
            origin.y: card.width / 2
            xScale: 1 - Motion.entranceShrink * card.drop
            yScale: xScale
        }
    ]

    // How far below its place it still is, from 1 to 0. See the tiles in AppView.
    property real drop: 1

    readonly property int replay: Motion.replayCount
    onReplayChanged: entrance.restart()

    SequentialAnimation {
        id: entrance
        running: true
        PropertyAction { target: card; property: "opacity"; value: 0 }
        PropertyAction { target: card; property: "drop"; value: 1 }
        PauseAnimation { duration: Motion.ms.cardDelay + Motion.ms.cardStagger * Math.min(card.order, 6) }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: Motion.ms.cardFade; easing.bezierCurve: Motion.curve.cardFade }
            NumberAnimation { target: card; property: "drop"; to: 0; duration: Motion.ms.cardMove; easing.bezierCurve: Motion.curve.cardMove }
        }
    }

    Rectangle {
        id: square
        width: card.side
        height: card.side
        radius: 44 * Theme.u
        color: card.outlined ? (card.selected ? Theme.card : Qt.rgba(26 / 255, 40 / 255, 87 / 255, 0))
                             : card.asleep ? (card.selected ? "#2a3768" : Theme.cardAsleep)
                                           : card.selected ? Theme.accent : Theme.card
        border.color: Theme.outline
        border.width: card.outlined && !card.selected ? 2 * Theme.u : 0
        scale: mouse.pressed ? 0.95 : 1
        Behavior on color { ColorAnimation { duration: Motion.ms.cardColor; easing.bezierCurve: Motion.curve.cardColor } }
        Behavior on scale { NumberAnimation { duration: Motion.ms.press; easing.bezierCurve: Motion.curve.press } }

        Icon {
            anchors.centerIn: parent
            name: card.icon
            size: (card.outlined ? 44 : 70) * Theme.u
            opacity: card.selected ? 1 : card.asleep ? 0.45 : 0.75
            Behavior on opacity { NumberAnimation { duration: Motion.ms.cardColor; easing.bezierCurve: Motion.curve.cardColor } }

            SequentialAnimation on scale {
                running: card.busy
                loops: Animation.Infinite
                NumberAnimation { to: 0.9; duration: Motion.ms.searchPulse; easing.bezierCurve: Motion.curve.searchPulse }
                NumberAnimation { to: 1; duration: Motion.ms.searchPulse; easing.bezierCurve: Motion.curve.searchPulse }
                onRunningChanged: if (!running) parent.scale = 1
            }
        }
    }

    Txt {
        id: nameLabel
        y: card.side + 26 * Theme.u
        width: card.side + 36 * Theme.u
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: card.name
        size: 19
        font.weight: Font.DemiBold
    }

    Row {
        anchors.top: nameLabel.bottom
        anchors.topMargin: 6 * Theme.u
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8 * Theme.u
        visible: card.detail !== ""

        Rectangle {
            width: 8 * Theme.u
            height: width
            radius: width / 2
            color: card.dot
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            text: card.detail
            size: 15
            color: Theme.textDim
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPositionChanged: card.hovered()
        onClicked: function(event) {
            card.hovered()
            if (event.button === Qt.RightButton) {
                card.optionsRequested()
            }
            else {
                card.clicked()
            }
        }
        onPressAndHold: card.optionsRequested()
    }
}
