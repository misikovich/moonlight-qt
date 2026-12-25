import QtQuick 2.9
import "."

// Top bar with the current PC on the left, and settings and the clock on the right
Item {
    id: header

    property string pcName           // Shows the PC button if set
    property bool panelOpen: false
    property string updateText       // Shows the update button if set

    signal pcClicked()
    signal settingsClicked()
    signal updateClicked()

    height: 48 * Theme.u

    // Goes from the title (0) to the PC (1). The first one is gone before the other
    // one appears, because they are in the same place.
    QtObject {
        id: swap
        property real progress: header.pcName ? 1 : 0
        Behavior on progress { NumberAnimation { duration: Motion.ms.topBarSwap; easing.bezierCurve: Motion.curve.topBarSwap } }
    }

    // Moonlight title, for when no PC was chosen yet
    Row {
        spacing: 10 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        opacity: 1 - swap.progress * 2
        visible: opacity > 0

        Icon {
            name: "moon"
            size: 24 * Theme.u
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            text: "Moonlight"
            size: 18
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Item {
        id: chip

        // Remember the name while fading out
        property string shownName

        x: -7 * Theme.u
        width: chipRow.width + 14 * Theme.u
        height: parent.height
        opacity: swap.progress * 2 - 1
        visible: opacity > 0

        Row {
            id: chipRow
            x: 7 * Theme.u
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12 * Theme.u
            opacity: chipMouse.containsMouse || header.panelOpen ? 1 : 0.92
            scale: chipMouse.pressed ? 0.96 : 1
            transformOrigin: Item.Left
            Behavior on scale { NumberAnimation { duration: Motion.ms.press; easing.bezierCurve: Motion.curve.press } }

            Rectangle {
                width: 34 * Theme.u
                height: width
                radius: 10 * Theme.u
                color: Qt.rgba(1, 1, 1, 0.18)
                Icon {
                    anchors.centerIn: parent
                    name: "monitor"
                    size: 20 * Theme.u
                }
            }

            Txt {
                text: chip.shownName
                size: 17
                font.weight: Font.DemiBold
                width: Math.min(implicitWidth, 420 * Theme.u)
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }

            Icon {
                name: "chevron_down"
                size: 14 * Theme.u
                anchors.verticalCenter: parent.verticalCenter
                rotation: header.panelOpen ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Motion.ms.panelArrow; easing.bezierCurve: Motion.curve.panelArrow } }
            }
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: header.pcClicked()
        }
    }

    onPcNameChanged: if (pcName) chip.shownName = pcName

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14 * Theme.u

        PushButton {
            visible: header.updateText !== ""
            activeFocusOnTab: false
            icon: "update"
            text: header.updateText
            textSize: 14
            implicitHeight: 40 * Theme.u
            anchors.verticalCenter: parent.verticalCenter
            onClicked: header.updateClicked()
        }

        PushButton {
            activeFocusOnTab: false
            kind: "ghost"
            icon: "gear"
            iconSize: 22
            implicitHeight: 44 * Theme.u
            radius: 14 * Theme.u
            anchors.verticalCenter: parent.verticalCenter
            onClicked: header.settingsClicked()
        }

        Txt {
            id: clock
            size: 17
            color: "#e3e9fb"
            anchors.verticalCenter: parent.verticalCenter

            function update() {
                text = new Date().toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
            }

            Component.onCompleted: update()

            Timer {
                interval: 1000
                repeat: true
                running: header.visible
                onTriggered: clock.update()
            }
        }
    }
}
