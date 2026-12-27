import QtQuick 2.9
import QtQuick.Controls 2.5

import ComputerManager 1.0
import StreamingPreferences 1.0

import "."
import "nav.js" as Nav

// The PC drop-down. It lists the PCs, and grows into the pages for adding and pairing one.
Popup {
    id: panel

    property PcRegistry registry
    property PcActions actions
    property string currentUuid

    property string page: "list"     // "list", "add" or "pin"
    property bool startedAtList: true

    // Adding by address
    property bool connecting: false
    property var uuidsBefore: ({})
    property string addressError

    // Pairing
    property string pairUuid
    property string pairName
    property string pin: "0000"
    property string pairState        // "waiting", "done" or "failed"
    property string pairError

    readonly property real listWidth: 340 * Theme.u
    readonly property real pageWidth: 440 * Theme.u
    readonly property bool anchored: currentUuid !== ""

    x: anchored ? 48 * Theme.u : (parent.width - width) / 2
    y: anchored ? 22 * Theme.u : (parent.height - height) / 2

    // In design units, so that resizing the window doesn't start the animations
    property real designWidth: page === "list" ? 340 : 440
    property real designHeight: (page === "list" ? listPage.fullHeight : page === "add" ? addPage.implicitHeight : pinPage.implicitHeight) / Theme.u

    width: designWidth * Theme.u
    height: Math.min(parent.height - 44 * Theme.u, designHeight * Theme.u)
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.CloseOnPressOutside
    transformOrigin: anchored ? Popup.TopLeft : Popup.Center

    Behavior on designWidth { enabled: panel.opened; NumberAnimation { duration: Motion.ms.panelSize; easing.bezierCurve: Motion.curve.panelSize } }
    Behavior on designHeight { enabled: panel.opened; NumberAnimation { duration: Motion.ms.panelSize; easing.bezierCurve: Motion.curve.panelSize } }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.ms.panelFadeIn; easing.bezierCurve: Motion.curve.panelFadeIn }
        NumberAnimation { property: "scale"; from: Motion.popupScale(Motion.style.panel, 0.92); to: 1; duration: Motion.ms.panelIn; easing.bezierCurve: Motion.curve.panelIn }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: Motion.ms.panelFadeOut; easing.bezierCurve: Motion.curve.panelFadeOut }
        NumberAnimation { property: "scale"; to: Motion.popupScale(Motion.style.panel, 0.95); duration: Motion.ms.panelOut; easing.bezierCurve: Motion.curve.panelOut }
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.6)
        Behavior on opacity { NumberAnimation { duration: Motion.ms.panelShade; easing.bezierCurve: Motion.curve.panelShade } }
    }

    background: Rectangle {
        color: Theme.sheet
        radius: 24 * Theme.u
        border.color: Qt.rgba(1, 1, 1, 0.07)
        border.width: 1
    }

    onClosed: {
        addressField.clear()
        stackView.forceActiveFocus()
    }

    function openList() {
        if (opened) {
            return
        }
        startedAtList = true
        page = "list"
        open()
        focusPage()
    }

    function openAdd() {
        startedAtList = opened && page === "list"
        addressError = ""
        connecting = false
        page = "add"
        open()
        focusPage()
    }

    function pair(uuid) {
        var pc = registry.find(uuid)
        if (!pc) {
            return
        }
        if (!pc.online) {
            addressError = qsTr("Can't reach %1. Wake it up and try again.").arg(pc.name)
            return
        }

        startedAtList = opened && startedAtList
        pairUuid = uuid
        pairName = pc.name
        pin = registry.model.generatePinString()
        pairError = ""
        pairState = "waiting"
        page = "pin"
        open()
        focusPage()

        // Kick off pairing in the background
        registry.model.pairComputer(pc.row, pin)
    }

    function focusPage() {
        // Start at the address if no PC was found
        if (page !== "add" || !Nav.focusFirst(foundColumn)) {
            Nav.focusFirst(page === "list" ? listColumn : page === "add" ? addressRow : pinPage)
        }
    }

    function back() {
        if (page === "list" || !startedAtList) {
            close()
        }
        else {
            page = page === "pin" ? "add" : "list"
            focusPage()
        }
        // Later completions of this attempt are ignored
        pairState = ""
    }

    function connectToAddress() {
        var address = addressField.text.trim()
        if (!address) {
            addressError = qsTr("Enter an address first.")
            shake.restart()
            addressField.forceActiveFocus()
            return
        }
        uuidsBefore = registry.pcs
        addressError = ""
        connecting = true
        ComputerManager.addNewHostManually(address)
    }

    function addCompleted(success, detectedPortBlocking) {
        if (!connecting) {
            return
        }

        if (!success) {
            connecting = false
            addressError = qsTranslate("PcView", "Unable to connect to the specified PC.")
            if (detectedPortBlocking) {
                addressError += " " + qsTranslate("PcView", "This PC's Internet connection is blocking Moonlight. Streaming over the Internet may not work while connected to this network.")
            }
            if (visible && page === "add") {
                shake.restart()
            }
            else {
                actions.showError(addressError)
            }
            return
        }

        addedTimer.attempts = 0
        addedTimer.start()
    }

    // Continues with the PC that was just added. Returns false if there is none.
    function openAdded() {
        registry.sync()
        for (var uuid in registry.pcs) {
            if (!uuidsBefore[uuid]) {
                if (registry.pcs[uuid].known) {
                    close()
                    window.openPc(uuid)
                }
                else if (visible) {
                    pair(uuid)
                }
                return true
            }
        }
        return false
    }

    function pairingCompleted(error) {
        // Ignore stale completions of cancelled attempts
        if (pairState !== "waiting") {
            return
        }
        if (error !== undefined) {
            pairError = error
            pairState = "failed"
            focusPage()
        }
        else {
            pairState = "done"
            pairedTimer.start()
        }
    }

    Component.onCompleted: {
        ComputerManager.computerAddCompleted.connect(addCompleted)
        registry.model.pairingCompleted.connect(pairingCompleted)
    }

    // The new PC shows up in the list shortly after we hear that it was added
    Timer {
        id: addedTimer
        property int attempts: 0
        interval: 100
        onTriggered: {
            if (!openAdded()) {
                if (++attempts < 12) {
                    start()
                    return
                }
                addressError = qsTr("That PC is already in your list.")
            }
            connecting = false
        }
    }

    Timer {
        id: pairedTimer
        property int attempts: 0
        interval: 950
        onTriggered: {
            // It takes a moment until the PC is listed as paired
            var pc = registry.find(panel.pairUuid)
            if (pc && !pc.known && ++attempts < 25) {
                interval = 200
                start()
                return
            }
            interval = 950
            attempts = 0

            panel.pairState = ""
            panel.close()
            window.openPc(panel.pairUuid)
        }
    }

    contentItem: Item {
        clip: true
        focus: true

        Keys.onEscapePressed: panel.back()
        Keys.onBackPressed: panel.back()
        Keys.onUpPressed: Nav.step(panel.contentItem, -1)
        Keys.onDownPressed: Nav.step(panel.contentItem, 1)

        // List of PCs
        Flickable {
            id: listPage
            readonly property bool shown: panel.page === "list"
            readonly property real fullHeight: listColumn.height + 12 * Theme.u

            width: panel.listWidth
            height: parent.height
            contentHeight: fullHeight
            boundsBehavior: Flickable.StopAtBounds
            property real slide: shown ? 0 : -50
            x: slide * Theme.u
            opacity: shown ? 1 : 0
            visible: shown || opacity > 0
            enabled: shown
            Behavior on opacity { NumberAnimation { duration: Motion.ms.panelListFade; easing.bezierCurve: Motion.curve.panelListFade } }
            Behavior on slide { NumberAnimation { duration: Motion.ms.panelPage; easing.bezierCurve: Motion.curve.panelPage } }

            Column {
                id: listColumn
                x: 6 * Theme.u
                y: 6 * Theme.u
                width: parent.width - 12 * Theme.u

                Repeater {
                    model: panel.registry.known

                    PanelRow {
                        text: model.name
                        detail: model.statusUnknown ? qsTr("Looking for it") : !model.online ? qsTranslate("PcView", "Offline") : model.busy ? qsTr("In a game") : qsTranslate("PcView", "Online")
                        dot: model.online ? Theme.online : "#8d8d94"
                        dimmed: !model.online
                        current: model.uuid === panel.currentUuid
                        onClicked: {
                            panel.close()
                            window.openPc(model.uuid)
                        }
                        onOptionsRequested: panel.actions.openMenu(model.uuid, this)
                    }
                }

                Item {
                    width: 1
                    height: 13 * Theme.u
                    visible: panel.registry.knownCount > 0
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: listColumn.width
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.12)
                    }
                }

                PanelRow {
                    text: qsTr("Add another PC")
                    icon: "plus"
                    outlined: true
                    onClicked: panel.openAdd()
                }

                PanelRow {
                    text: qsTr("Exit Moonlight")
                    icon: "power"
                    outlined: true
                    onClicked: Qt.quit()
                }
            }
        }

        // Add a PC
        Column {
            id: addPage
            readonly property bool shown: panel.page === "add"

            property real slide: shown ? 22 : panel.page === "pin" ? -28 : 72
            x: slide * Theme.u
            width: panel.pageWidth - 44 * Theme.u
            topPadding: 18 * Theme.u
            bottomPadding: 22 * Theme.u
            opacity: shown ? 1 : 0
            visible: shown || opacity > 0
            enabled: shown
            Behavior on opacity { NumberAnimation { duration: Motion.ms.panelPageFade; easing.bezierCurve: Motion.curve.panelPageFade } }
            Behavior on slide { NumberAnimation { duration: Motion.ms.panelPage; easing.bezierCurve: Motion.curve.panelPage } }

            PanelTitle {
                text: qsTr("Add a PC")
                onBack: panel.back()
            }

            Item { width: 1; height: 14 * Theme.u }

            Txt {
                text: panel.registry.discovered.count > 0 ? qsTr("Found on your network")
                                                          : StreamingPreferences.enableMdns ? qsTranslate("PcView", "Searching for compatible hosts on your local network...")
                                                                                            : qsTranslate("PcView", "Automatic PC discovery is disabled. Add your PC manually.")
                width: parent.width
                wrapMode: Text.Wrap
                size: 14
                color: Theme.sheetTextDim
            }

            Item { width: 1; height: 8 * Theme.u }

            Column {
                id: foundColumn
                width: parent.width
                spacing: 6 * Theme.u
                visible: panel.registry.discovered.count > 0

                Repeater {
                    model: panel.registry.discovered

                    Rectangle {
                        id: foundRow
                        // Keep the panel on the screen on networks with a lot of PCs
                        visible: index < 4
                        width: foundColumn.width
                        height: 64 * Theme.u
                        radius: 18 * Theme.u
                        color: Qt.rgba(1, 1, 1, 0.07)

                        Rectangle {
                            id: foundIcon
                            x: 10 * Theme.u
                            anchors.verticalCenter: parent.verticalCenter
                            width: 44 * Theme.u
                            height: width
                            radius: 13 * Theme.u
                            color: Theme.sheetTile
                            Icon {
                                anchors.centerIn: parent
                                name: "monitor"
                                size: 22 * Theme.u
                                opacity: model.online ? 1 : 0.6
                            }
                        }

                        Txt {
                            anchors.left: foundIcon.right
                            anchors.leftMargin: 14 * Theme.u
                            anchors.right: pairButton.left
                            anchors.rightMargin: 10 * Theme.u
                            anchors.verticalCenter: parent.verticalCenter
                            text: model.name
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        PushButton {
                            id: pairButton
                            anchors.right: parent.right
                            anchors.rightMargin: 10 * Theme.u
                            anchors.verticalCenter: parent.verticalCenter
                            implicitHeight: 44 * Theme.u
                            radius: 14 * Theme.u
                            kind: "primary"
                            text: qsTr("Pair")
                            enabled: model.online
                            onClicked: panel.pair(model.uuid)
                            Keys.onMenuPressed: panel.actions.openMenu(model.uuid, foundRow)
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: panel.actions.openMenu(model.uuid, foundRow)
                        }
                    }
                }
            }

            Item { width: 1; height: 20 * Theme.u }

            Txt {
                text: panel.registry.discovered.count > 0 || StreamingPreferences.enableMdns ? qsTr("Or enter its address") : qsTr("Enter its address")
                size: 14
                color: Theme.sheetTextDim
            }

            Item { width: 1; height: 8 * Theme.u }

            Item {
                id: addressRow
                width: parent.width
                height: 52 * Theme.u

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: connectButton.left
                    anchors.rightMargin: 10 * Theme.u
                    height: parent.height
                    radius: 16 * Theme.u
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1.5 * Theme.u
                    border.color: panel.addressError ? Theme.danger : addressField.activeFocus ? "#ffffff" : Qt.rgba(1, 1, 1, 0.22)
                    Behavior on border.color { ColorAnimation { duration: Motion.ms.hover; easing.bezierCurve: Motion.curve.hover } }

                    TextField {
                        id: addressField
                        activeFocusOnTab: true
                        anchors.fill: parent
                        anchors.leftMargin: 16 * Theme.u
                        anchors.rightMargin: 10 * Theme.u
                        leftPadding: 0
                        topPadding: 0
                        bottomPadding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        background: null
                        color: Theme.text
                        font.pixelSize: Math.round(16 * Theme.u)
                        selectByMouse: true
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhUrlCharactersOnly
                        onTextChanged: panel.addressError = ""
                        Keys.onReturnPressed: panel.connectToAddress()
                        Keys.onEnterPressed: panel.connectToAddress()
                        Keys.onRightPressed: function(event) {
                            event.accepted = cursorPosition === text.length
                            if (event.accepted) {
                                connectButton.forceActiveFocus(Qt.TabFocusReason)
                            }
                        }
                    }

                    Txt {
                        x: 16 * Theme.u
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !addressField.text
                        text: qsTr("IP address or host name")
                        color: "#85858c"
                    }
                }

                PushButton {
                    id: connectButton
                    anchors.right: parent.right
                    implicitHeight: parent.height
                    radius: 16 * Theme.u
                    text: panel.connecting ? qsTr("Connecting") : qsTr("Connect")
                    enabled: !panel.connecting
                    onClicked: panel.connectToAddress()
                    Keys.onLeftPressed: addressField.forceActiveFocus(Qt.TabFocusReason)
                }

                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: addressRow; property: "x"; to: -7 * Theme.u; duration: Motion.ms.addressShake * 60 / 340 }
                    NumberAnimation { target: addressRow; property: "x"; to: 7 * Theme.u; duration: Motion.ms.addressShake * 80 / 340 }
                    NumberAnimation { target: addressRow; property: "x"; to: -5 * Theme.u; duration: Motion.ms.addressShake * 80 / 340 }
                    NumberAnimation { target: addressRow; property: "x"; to: 0; duration: Motion.ms.addressShake * 120 / 340; easing.type: Easing.OutQuad }
                }
            }

            Item { width: 1; height: 10 * Theme.u }

            Txt {
                width: parent.width
                wrapMode: Text.Wrap
                size: 13
                text: panel.addressError || qsTr("Use this if the PC is on another network.")
                color: panel.addressError ? Theme.danger : Theme.sheetTextDim
            }
        }

        // Pair with a PC
        Column {
            id: pinPage
            readonly property bool shown: panel.page === "pin"

            property real slide: shown ? 22 : 72
            x: slide * Theme.u
            width: panel.pageWidth - 44 * Theme.u
            topPadding: 18 * Theme.u
            bottomPadding: 22 * Theme.u
            opacity: shown ? 1 : 0
            visible: shown || opacity > 0
            enabled: shown
            Behavior on opacity { NumberAnimation { duration: Motion.ms.panelPageFade; easing.bezierCurve: Motion.curve.panelPageFade } }
            Behavior on slide { NumberAnimation { duration: Motion.ms.panelPage; easing.bezierCurve: Motion.curve.panelPage } }

            PanelTitle {
                text: qsTr("Pair with %1").arg(panel.pairName)
                onBack: panel.back()
            }

            Item { width: 1; height: 12 * Theme.u }

            Txt {
                width: parent.width
                wrapMode: Text.Wrap
                size: 15
                lineHeight: 1.25
                color: Theme.sheetTextSoft
                text: qsTr("Type this PIN on that PC. With Sunshine, open its web page and go to PIN.")
            }

            Item { width: 1; height: 20 * Theme.u }

            Row {
                id: digits
                spacing: 12 * Theme.u

                Repeater {
                    model: 4

                    Rectangle {
                        id: digit
                        width: (pinPage.width - 3 * digits.spacing) / 4
                        height: 92 * Theme.u
                        radius: 22 * Theme.u
                        color: panel.pairState === "done" ? "#1f8a55" : panel.pairState === "failed" ? "#4a2a2c" : Theme.sheetTile
                        Behavior on color { ColorAnimation { duration: Motion.ms.pinColor; easing.bezierCurve: Motion.curve.pinColor } }

                        Txt {
                            anchors.centerIn: parent
                            text: panel.pin.charAt(index)
                            size: 44
                            font.bold: true
                        }

                        SequentialAnimation {
                            running: pinPage.shown
                            PropertyAction { target: digit; property: "scale"; value: 0.6 }
                            PropertyAction { target: digit; property: "opacity"; value: 0 }
                            PauseAnimation { duration: Motion.ms.pinStagger * index }
                            ParallelAnimation {
                                NumberAnimation { target: digit; property: "scale"; to: 1; duration: Motion.ms.pinIn; easing.bezierCurve: Motion.curve.pinIn }
                                NumberAnimation { target: digit; property: "opacity"; to: 1; duration: Motion.ms.pinFade; easing.bezierCurve: Motion.curve.pinFade }
                            }
                        }

                        SequentialAnimation {
                            running: panel.pairState === "done"
                            PauseAnimation { duration: Motion.ms.pinStagger * index }
                            NumberAnimation { target: digit; property: "y"; to: -12 * Theme.u; duration: Motion.ms.pinJump; easing.bezierCurve: Motion.curve.pinJump }
                            NumberAnimation { target: digit; property: "y"; to: 0; duration: Motion.ms.pinLand; easing.bezierCurve: Motion.curve.pinLand }
                        }
                    }
                }
            }

            Item { width: 1; height: 20 * Theme.u }

            Txt {
                id: pairStatus
                width: parent.width
                wrapMode: Text.Wrap
                size: 15
                color: panel.pairState === "failed" ? Theme.danger : Theme.sheetTextSoft
                text: panel.pairState === "failed" ? panel.pairError
                                                   : panel.pairState === "done" ? qsTr("Paired") : qsTr("Waiting for %1").arg(panel.pairName)

                SequentialAnimation on opacity {
                    running: panel.pairState === "waiting" && panel.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.45; duration: Motion.ms.pinPulse; easing.bezierCurve: Motion.curve.pinPulse }
                    NumberAnimation { to: 1; duration: Motion.ms.pinPulse; easing.bezierCurve: Motion.curve.pinPulse }
                    onRunningChanged: if (!running) pairStatus.opacity = 1
                }
            }

            Item { width: 1; height: 16 * Theme.u; visible: retryButton.visible }

            PushButton {
                id: retryButton
                visible: panel.pairState === "failed"
                kind: "primary"
                text: qsTr("Try again")
                onClicked: panel.pair(panel.pairUuid)
            }
        }
    }
}
