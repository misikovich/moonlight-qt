import QtQuick 2.9
import QtQuick.Controls 2.5
import "."

// Developer panel that changes the animations of the UI while it is running. It stays
// above dialogs and never takes the focus, so everything below can still be used.
// Its texts aren't translated.
Popup {
    id: panel

    // Dialog to show the animations of dialogs with
    property var sample

    property bool onLeft: false
    property string openGroup: "pages"
    property string openToken

    signal closeRequested()

    parent: Overlay.overlay
    x: onLeft ? 16 * Theme.u : parent.width - width - 16 * Theme.u
    y: 16 * Theme.u
    z: 1000
    width: 380 * Theme.u
    height: parent.height - 32 * Theme.u
    padding: 0
    visible: true
    modal: false
    focus: false
    closePolicy: Popup.NoAutoClose

    // This is what gets tuned, so don't let it move itself
    enter: null
    exit: null

    // Shows the animations of a group
    function replay(group) {
        var view = stackView.currentItem
        if (group !== "panel") {
            pcPanel.close()
        }

        if (group === "covers") {
            Motion.replayCount++
        }
        else if (group === "panel") {
            if (pcPanel.opened) {
                pcPanel.close()
            }
            else {
                pcPanel.openList()
            }
        }
        else if (group === "dialogs") {
            if (sample.opened) {
                sample.close()
            }
            else {
                sample.open()
            }
        }
        else if (group === "settings" && view && view.selectCategory) {
            view.selectCategory((view.category + 1) % view.categories.length)
        }
        else if (group === "pages" && stackView.depth > 1) {
            window.goBack()
        }
        else {
            window.openSettings()
        }
    }

    background: Rectangle {
        color: Theme.sheet
        radius: 24 * Theme.u
        border.color: Qt.rgba(1, 1, 1, 0.12)

        // Keep the mouse away from what is below
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onWheel: function(event) { event.accepted = true }
        }
    }

    contentItem: Item {
        Item {
            id: top
            x: 18 * Theme.u
            y: 12 * Theme.u
            width: parent.width - 30 * Theme.u
            height: 40 * Theme.u

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: "Animations"
                size: 20
                font.bold: true
            }
            Row {
                anchors.right: parent.right

                PushButton {
                    kind: "ghost"
                    icon: panel.onLeft ? "chevron_right" : "chevron_left"
                    implicitHeight: top.height
                    activeFocusOnTab: false
                    onClicked: panel.onLeft = !panel.onLeft
                }
                PushButton {
                    kind: "ghost"
                    icon: "close"
                    implicitHeight: top.height
                    activeFocusOnTab: false
                    onClicked: panel.closeRequested()
                }
            }
        }

        Txt {
            id: speedLabel
            anchors.top: top.bottom
            anchors.topMargin: 6 * Theme.u
            x: 18 * Theme.u
            text: "Speed of everything"
            size: 13
            color: Theme.sheetTextDim
        }
        Segmented {
            id: speed
            readonly property var values: [0.1, 0.25, 0.5, 1, 1.5, 2]
            anchors.top: speedLabel.bottom
            anchors.topMargin: 6 * Theme.u
            x: 14 * Theme.u
            width: parent.width - 28 * Theme.u
            options: values.map(function(value) { return value + "\u00d7" })
            currentIndex: values.indexOf(Motion.speed)
            onPicked: function(index) { Motion.setSpeed(values[index]) }
        }

        Flickable {
            id: scroller
            anchors.top: speed.bottom
            anchors.topMargin: 10 * Theme.u
            anchors.bottom: bottom.top
            anchors.bottomMargin: 10 * Theme.u
            width: parent.width
            contentHeight: groups.height
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: groups
                x: 10 * Theme.u
                width: parent.width - 20 * Theme.u

                Repeater {
                    model: Motion.groups

                    Column {
                        id: section
                        readonly property var group: modelData
                        readonly property bool open: panel.openGroup === group.id
                        readonly property int changeCount: group.tokens.filter(function(token) { return !!Motion.changes[token.id] }).length +
                                                           (Motion.styleOf(group) !== (group.style || "") ? 1 : 0)

                        width: groups.width

                        Rectangle {
                            width: parent.width
                            height: 46 * Theme.u
                            radius: 12 * Theme.u
                            color: groupMouse.containsMouse ? Theme.fill : "transparent"

                            Icon {
                                id: arrow
                                x: 8 * Theme.u
                                anchors.verticalCenter: parent.verticalCenter
                                name: "chevron_right"
                                size: 14 * Theme.u
                                rotation: section.open ? 90 : 0
                            }
                            Txt {
                                anchors.left: arrow.right
                                anchors.leftMargin: 10 * Theme.u
                                anchors.verticalCenter: parent.verticalCenter
                                text: section.group.name
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: groupMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    panel.openGroup = section.open ? "" : section.group.id
                                    panel.openToken = ""
                                }
                            }
                            Txt {
                                anchors.right: play.visible ? play.left : parent.right
                                anchors.rightMargin: 10 * Theme.u
                                anchors.verticalCenter: parent.verticalCenter
                                visible: section.changeCount > 0
                                text: section.changeCount + " changed"
                                size: 12
                                color: Theme.toggle
                            }
                            PushButton {
                                id: play
                                visible: !!section.group.replay
                                anchors.right: parent.right
                                anchors.rightMargin: 6 * Theme.u
                                anchors.verticalCenter: parent.verticalCenter
                                implicitHeight: 30 * Theme.u
                                radius: 9 * Theme.u
                                padding: 12 * Theme.u
                                textSize: 13
                                text: "Play"
                                activeFocusOnTab: false
                                onClicked: panel.replay(section.group.id)
                            }
                        }

                        Loader {
                            width: parent.width
                            active: section.open
                            visible: active
                            sourceComponent: Column {
                                width: section.width
                                bottomPadding: 12 * Theme.u

                                Segmented {
                                    visible: !!section.group.styles
                                    x: 4 * Theme.u
                                    width: parent.width - 8 * Theme.u
                                    implicitHeight: 38 * Theme.u
                                    options: (section.group.styles || []).map(function(style) {
                                        return style.charAt(0).toUpperCase() + style.slice(1)
                                    })
                                    currentIndex: (section.group.styles || []).indexOf(Motion.styleOf(section.group))
                                    onPicked: function(index) { Motion.setStyle(section.group, section.group.styles[index]) }
                                }
                                Item {
                                    visible: !!section.group.styles
                                    width: 1
                                    height: 6 * Theme.u
                                }

                                Repeater {
                                    model: section.group.tokens

                                    Column {
                                        id: entry
                                        readonly property var token: modelData
                                        readonly property bool open: panel.openToken === token.id

                                        width: section.width

                                        Rectangle {
                                            width: parent.width
                                            height: 36 * Theme.u
                                            radius: 10 * Theme.u
                                            color: entry.open ? Theme.fillStrong : tokenMouse.containsMouse ? Theme.fill : "transparent"

                                            Txt {
                                                x: 12 * Theme.u
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - value.width - 34 * Theme.u
                                                elide: Text.ElideRight
                                                text: entry.token.name
                                                size: 14
                                            }
                                            Txt {
                                                id: value
                                                anchors.right: parent.right
                                                anchors.rightMargin: 12 * Theme.u
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: (entry.token.curve ? Motion.curveOf(entry.token) + "  " : "") + Motion.msOf(entry.token) + " ms"
                                                size: 13
                                                color: Motion.changes[entry.token.id] ? Theme.toggle : Theme.sheetTextDim
                                            }
                                            MouseArea {
                                                id: tokenMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                onClicked: panel.openToken = entry.open ? "" : entry.token.id
                                            }
                                        }

                                        Loader {
                                            x: 10 * Theme.u
                                            width: parent.width - 20 * Theme.u
                                            active: entry.open
                                            visible: active
                                            sourceComponent: MotionEditor { token: entry.token }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Row {
            id: bottom
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14 * Theme.u
            x: 14 * Theme.u
            spacing: 8 * Theme.u

            PushButton {
                id: copyButton
                enabled: Motion.changed
                implicitHeight: 40 * Theme.u
                textSize: 14
                text: copied.running ? "Copied" : "Copy changes"
                activeFocusOnTab: false
                onClicked: {
                    Motion.copyChanges()
                    copied.restart()
                }
                Timer { id: copied; interval: 1500 }
            }
            PushButton {
                enabled: Motion.changed
                kind: "ghost"
                implicitHeight: 40 * Theme.u
                textSize: 14
                text: "Reset all"
                activeFocusOnTab: false
                onClicked: Motion.resetAll()
            }
        }
    }
}
