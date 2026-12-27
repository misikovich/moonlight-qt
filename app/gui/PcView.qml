import QtQuick 2.9
import QtQuick.Controls 2.2

import StreamingPreferences 1.0

import "console"

// The start screen. It asks which PC to use, or helps to add the first one.
// With a single PC, it opens that one right away.
FocusScope {
    id: pcView
    objectName: qsTr("Computers")

    // PC to reopen when coming back here, set after changing the language
    property string reopenUuid

    property int selectedIndex: 0
    property bool opened: false

    // Stay invisible while going straight to the only PC
    property bool skipping: false
    visible: !skipping
    property bool adding: pcRegistry.knownCount === 0

    readonly property var cards: adding ? pcRegistry.discovered : pcRegistry.known
    readonly property int count: cards.count + 1   // Including the card to add a PC
    readonly property var selectedPc: {
        pcRegistry.revision
        return selectedIndex < cards.count ? pcRegistry.find(cards.get(selectedIndex).uuid) : null
    }

    focus: true

    // Note: Any initialization done here that is critical for streaming must
    // also be done in CliStartStreamSegue.qml, since this code does not run
    // for command-line initiated streams.
    StackView.onActivating: backdrop.show("", true)

    StackView.onActivated: {
        var uuid = reopenUuid
        reopenUuid = ""
        if (!opened && pcRegistry.knownCount === 1) {
            uuid = pcRegistry.first().uuid
        }
        opened = true

        skipping = !!uuid && !!pcRegistry.find(uuid)
        if (skipping) {
            // The StackView is still busy with activating this view
            Qt.callLater(function() {
                window.openPc(uuid, false, true)
                skipping = false
            })
        }
    }

    onCountChanged: selectedIndex = Math.min(selectedIndex, count - 1)

    function select(index) {
        selectedIndex = Math.max(0, Math.min(count - 1, index))
    }

    function activate() {
        var pc = selectedPc
        if (!pc) {
            pcPanel.openAdd()
        }
        else if (pc.online && !pc.serverSupported) {
            pcActions.showError(qsTr("The version of GeForce Experience on %1 is not supported by this build of Moonlight. You must update Moonlight to stream from %1.").arg(pc.name))
        }
        else if (pc.known) {
            window.openPc(pc.uuid)
        }
        else if (pc.online) {
            pcPanel.pair(pc.uuid)
        }
        else {
            options()
        }
    }

    function options() {
        if (selectedPc) {
            pcActions.openMenu(selectedPc.uuid, cardRepeater.itemAt(selectedIndex))
        }
    }

    Keys.onLeftPressed: select(selectedIndex - 1)
    Keys.onRightPressed: select(selectedIndex + 1)
    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    Keys.onMenuPressed: options()
    Keys.onDeletePressed: if (selectedPc) pcActions.remove(selectedPc.uuid)
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_O) {
            event.accepted = true
            options()
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.5 - 228 * Theme.u
        width: parent.width - 112 * Theme.u
        spacing: 10 * Theme.u

        Txt {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: pcView.adding ? qsTr("Add your first PC") : qsTr("Where do you want to play?")
            size: 46
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 18
            font.weight: Font.Light
        }

        Txt {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            size: 17
            color: Theme.textDim
            text: !pcView.adding ? qsTr("Pick a PC to stream from")
                                 : pcRegistry.discovered.count > 0 ? qsTr("These PCs were found on your network")
                                                                   : StreamingPreferences.enableMdns ? qsTr("Searching for compatible hosts on your local network...")
                                                                                                     : qsTr("Automatic PC discovery is disabled. Add your PC manually.")
        }
    }

    Item {
        id: shelf

        readonly property real pitch: (176 + 48) * Theme.u
        readonly property real total: pcView.count * pitch - 48 * Theme.u
        readonly property real room: pcView.width - 144 * Theme.u

        // Center the cards, or keep the selected one in view if there are too many. This is the
        // distance from the center in design units, so that resizing the window doesn't animate it.
        property real offset: (total <= room ? -total / 2
                                             : Math.max(pcView.width / 2 - total - 72 * Theme.u,
                                                        Math.min(72 * Theme.u - pcView.width / 2,
                                                                 -(pcView.selectedIndex + 0.5) * pitch))) / Theme.u

        x: pcView.width / 2 + offset * Theme.u
        y: pcView.height * 0.5 - 68 * Theme.u
        width: total
        height: 256 * Theme.u

        Behavior on offset { NumberAnimation { duration: Motion.ms.shelfScroll; easing.bezierCurve: Motion.curve.shelfScroll } }

        Rectangle {
            property real position: pcView.selectedIndex
            x: position * shelf.pitch - 10 * Theme.u
            y: -10 * Theme.u
            width: 196 * Theme.u
            height: width
            radius: 54 * Theme.u
            color: "transparent"
            border.color: "#ffffff"
            border.width: 3 * Theme.u
            opacity: pcView.StackView.status === StackView.Active ? 1 : 0
            Behavior on position { NumberAnimation { duration: Motion.ms.ring; easing.bezierCurve: Motion.curve.ring } }
            Behavior on opacity { NumberAnimation { duration: Motion.ms.ringFade; easing.bezierCurve: Motion.curve.ringFade } }
        }

        Repeater {
            id: cardRepeater
            model: pcView.cards

            PcCard {
                property real position: index
                x: position * shelf.pitch
                order: index
                name: model.name
                detail: model.statusUnknown ? qsTr("Looking for it")
                                            : !model.online ? qsTr("Offline")
                                                            : !model.paired ? qsTr("Ready to pair")
                                                                            : model.busy ? qsTr("In a game") : qsTr("Online")
                dot: model.online ? Theme.online : Theme.asleep
                asleep: !model.online && !model.statusUnknown
                busy: model.statusUnknown
                selected: index === pcView.selectedIndex
                onHovered: pcView.select(index)
                onClicked: pcView.activate()
                onOptionsRequested: pcView.options()
                Behavior on position { NumberAnimation { duration: Motion.ms.shelfScroll; easing.bezierCurve: Motion.curve.shelfScroll } }
            }
        }

        PcCard {
            property real position: pcView.cards.count
            x: position * shelf.pitch
            order: pcView.cards.count
            name: qsTr("Add a PC")
            icon: "plus"
            outlined: true
            selected: pcView.selectedIndex === pcView.count - 1
            onHovered: pcView.select(pcView.count - 1)
            onClicked: pcView.activate()
            Behavior on position { NumberAnimation { duration: Motion.ms.shelfScroll; easing.bezierCurve: Motion.curve.shelfScroll } }
        }
    }

    HintBar {
        x: 56 * Theme.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24 * Theme.u
        hints: {
            var list = [{ "button": "A", "text": !pcView.selectedPc ? qsTr("Add") : pcView.adding ? qsTr("Pair") : qsTr("Connect"), "action": pcView.activate }]
            if (pcView.selectedPc) {
                list.push({ "button": "X", "text": qsTr("Options"), "action": pcView.options })
            }
            list.push({ "button": "Y", "text": qsTranslate("main", "Settings"), "action": window.openSettings })
            return list
        }
    }
}
