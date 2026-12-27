import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Window 2.2
import QtQml 2.2

import AppModel 1.0
import ComputerManager 1.0

import "console"

// The apps of one PC, on a single shelf
FocusScope {
    id: appView

    property string computerUuid
    property bool showHiddenGames
    property bool showGames
    property bool waking: false
    property bool touched: false     // The user has picked a tile

    readonly property var pc: {
        pcRegistry.revision
        return pcRegistry.find(computerUuid)
    }
    readonly property bool online: !!pc && pc.online && pc.paired
    readonly property Item current: shelf.currentItem

    focus: true

    // The model needs the PC, so create it after our properties are set
    property AppModel appModel: createModel()

    function createModel()
    {
        var model = Qt.createQmlObject('import AppModel 1.0; AppModel {}', appView, '')
        model.initialize(ComputerManager, computerUuid, showHiddenGames)
        return model
    }

    function updateBackdrop() {
        if (StackView.status === StackView.Active || StackView.status === StackView.Activating) {
            backdrop.show(current && !current.placeholder ? current.art : "", false)
        }
    }

    onCurrentChanged: updateBackdrop()
    StackView.onActivating: updateBackdrop()

    StackView.onActivated: {
        updateBackdrop()
        directLaunch()
    }

    onPcChanged: {
        if (!pc) {
            // The PC was removed
            leaveTimer.start()
        }
    }

    onOnlineChanged: {
        if (online) {
            waking = false
            directLaunch()
        }
    }

    function directLaunch() {
        if (StackView.status !== StackView.Active || showGames || showHiddenGames || !online) {
            return
        }

        // Start the direct launch app if nothing else is running
        var index = appModel.getDirectLaunchAppIndex()
        if (index >= 0) {
            select(index, true)
            // Set showGames so we will not loop when the stream ends
            showGames = true
            launch(false)
        }
    }

    Timer {
        id: leaveTimer
        interval: 1
        onTriggered: stackView.pop(null)
    }

    // Stop waiting for a PC that doesn't wake up
    Timer {
        running: appView.waking
        interval: 60000
        onTriggered: appView.waking = false
    }

    function select(index, center) {
        if (shelf.count === 0) {
            return
        }
        touched = true
        shelf.currentIndex = Math.max(0, Math.min(shelf.count - 1, index))
        shelf.reveal(center)
    }

    // Start on the game that can be resumed
    Instantiator {
        model: appView.appModel

        QtObject {
            readonly property bool ready: model.running && !appView.touched
            readonly property int row: index
            onReadyChanged: startOnRunning()
            Component.onCompleted: startOnRunning()

            function startOnRunning() {
                if (ready) {
                    shelf.currentIndex = row
                    settle.restart()
                }
            }
        }
    }

    // Main action of the selected tile
    function activate() {
        if (!online) {
            wake()
        }
        else {
            launch(true)
        }
    }

    function wake() {
        if (!pc || pc.statusUnknown || waking) {
            return
        }
        if (pc.online) {
            // It forgot about us
            pcPanel.pair(computerUuid)
        }
        else if (pc.wakeable) {
            waking = true
            pcRegistry.model.wakeComputer(pc.row)
        }
    }

    function launch(quitExistingApp)
    {
        var app = current
        if (StackView.status !== StackView.Active || !app) {
            return
        }

        var runningId = appModel.getRunningAppId()
        if (runningId !== 0 && runningId !== app.appId) {
            if (quitExistingApp) {
                quitAppDialog.appName = appModel.getRunningAppName()
                quitAppDialog.segueToStream = true
                quitAppDialog.nextAppName = app.appName
                quitAppDialog.nextAppId = app.appId
                quitAppDialog.nextArt = app.placeholder ? "" : app.art
                quitAppDialog.open()
            }

            return
        }

        stackView.push("qrc:/gui/StreamSegue.qml", {
                           "opacity": 0,
                           "appName": app.appName,
                           "art": app.placeholder ? "" : app.art,
                           "session": appModel.createSessionForApp(app.appId),
                           "isResume": runningId === app.appId
                       })
    }

    function quitGame() {
        if (StackView.status !== StackView.Active) {
            return
        }

        quitAppDialog.appName = appModel.getRunningAppName()
        quitAppDialog.segueToStream = false
        quitAppDialog.open()
    }

    function options() {
        if (current) {
            appMenu.app = current
            appMenu.initiator = current
            appMenu.parent = current
            appMenu.x = (current.width - appMenu.width) / 2
            appMenu.y = current.height + 14 * Theme.u
            appMenu.open()
        }
    }

    // Back opens the PC list, since this is the home screen for a single PC
    function handleBack() {
        pcPanel.openList()
        return true
    }

    Keys.onLeftPressed: select(shelf.currentIndex - 1, true)
    Keys.onRightPressed: select(shelf.currentIndex + 1, true)
    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    Keys.onUpPressed: pcPanel.openList()
    Keys.onMenuPressed: options()
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_O) {
            options()
        }
        else if (event.key === Qt.Key_Home) {
            select(0, true)
        }
        else if (event.key === Qt.Key_End) {
            select(shelf.count - 1, true)
        }
        else {
            return
        }
        event.accepted = true
    }

    MouseArea {
        property real travel: 0

        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: function(event) {
            travel += event.angleDelta.y + event.angleDelta.x
            if (Math.abs(travel) >= 120) {
                appView.select(shelf.currentIndex - Math.round(travel / 120), true)
                travel = 0
            }
        }
    }

    ListView {
        id: shelf

        readonly property real tile: Math.round(168 * Theme.u)
        readonly property real total: count * (tile + spacing) - spacing
        readonly property real sideMargin: Math.max(72 * Theme.u, (width - total) / 2)

        width: parent.width
        height: tile + 90 * Theme.u
        y: Math.round(parent.height / 2 - tile / 2 - 6 * Theme.u)
        orientation: ListView.Horizontal
        spacing: Math.round(22 * Theme.u)
        leftMargin: sideMargin
        rightMargin: sideMargin
        cacheBuffer: tile * 4
        boundsBehavior: Flickable.DragOverBounds
        interactive: total > width - 144 * Theme.u
        keyNavigationEnabled: false
        highlightFollowsCurrentItem: false
        currentIndex: 0
        opacity: appView.pc && !appView.online && !appView.pc.statusUnknown ? 0.35 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.ms.offlineDim; easing.bezierCurve: Motion.curve.offlineDim } }

        model: appView.appModel

        // Scrolls to the selected tile. The tiles only move for the mouse if they have to.
        function reveal(center) {
            var tileX = currentIndex * (tile + spacing)
            var target
            if (center) {
                target = tileX + tile / 2 - width / 2
            }
            else if (tileX < contentX + 40 * Theme.u) {
                target = tileX - 72 * Theme.u
            }
            else if (tileX + tile > contentX + width - 40 * Theme.u) {
                target = tileX + tile - width + 72 * Theme.u
            }
            else {
                return
            }
            scroll.stop()
            scroll.from = contentX
            scroll.to = Math.max(originX - leftMargin, Math.min(originX + total + rightMargin - width, target))
            scroll.start()
        }

        // Stay on the selected tile when the window size changes
        onSideMarginChanged: settle.restart()
        onWidthChanged: settle.restart()
        onTotalChanged: settle.restart()

        Timer {
            id: settle
            interval: 0
            onTriggered: {
                var max = shelf.originX + shelf.total + shelf.rightMargin - shelf.width
                var wanted = shelf.currentIndex * (shelf.tile + shelf.spacing) + shelf.tile / 2 - shelf.width / 2
                scroll.stop()
                shelf.contentX = Math.max(shelf.originX - shelf.leftMargin, Math.min(max, wanted))
            }
        }

        NumberAnimation {
            id: scroll
            target: shelf
            property: "contentX"
            duration: Motion.ms.shelfScroll
            easing.bezierCurve: Motion.curve.shelfScroll
        }

        delegate: Item {
            id: app

            readonly property string appName: model.name
            readonly property int appId: model.appid
            readonly property string art: "" + model.boxart
            readonly property bool running: model.running
            readonly property bool hidden: model.hidden
            readonly property bool directLaunch: model.directLaunch
            readonly property int row: index
            readonly property bool selected: ListView.isCurrentItem

            // The provider gives a 1x1 image for placeholder covers
            readonly property bool placeholder: cover.status !== Image.Ready || cover.implicitWidth <= 1

            onPlaceholderChanged: if (selected) appView.updateBackdrop()
            onArtChanged: if (selected) appView.updateBackdrop()

            width: shelf.tile
            height: shelf.tile

            // Dim the app if it's hidden
            opacity: hidden ? 0.4 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.ms.coverFade; easing.bezierCurve: Motion.curve.coverFade } }

            Item {
                id: tileBody
                width: parent.width
                height: parent.height
                opacity: 0
                scale: tileMouse.pressed ? 0.95 : 1
                transform: [
                    Translate { x: 90 * Theme.u * Motion.entranceX * tileBody.drop; y: 44 * Theme.u * Motion.entranceY * tileBody.drop },
                    Scale {
                        origin.x: tileBody.width / 2
                        origin.y: tileBody.width / 2
                        xScale: 1 - Motion.entranceShrink * tileBody.drop
                        yScale: xScale
                    }
                ]

                // How far below its place it still is, from 1 to 0. The animation can't set
                // the distance itself, because resizing the window would then reset it.
                property real drop: 1

                Behavior on scale { NumberAnimation { duration: Motion.ms.press; easing.bezierCurve: Motion.curve.press } }

                readonly property int replay: Motion.replayCount
                onReplayChanged: entrance.restart()

                SequentialAnimation {
                    id: entrance
                    running: true
                    PropertyAction { target: tileBody; property: "opacity"; value: 0 }
                    PropertyAction { target: tileBody; property: "drop"; value: 1 }
                    PauseAnimation { duration: Motion.ms.tileDelay + Motion.ms.tileStagger * Math.min(index, 8) }
                    ParallelAnimation {
                        NumberAnimation { target: tileBody; property: "opacity"; to: 1; duration: Motion.ms.tileFade; easing.bezierCurve: Motion.curve.tileFade }
                        NumberAnimation { target: tileBody; property: "drop"; to: 0; duration: Motion.ms.tileMove; easing.bezierCurve: Motion.curve.tileMove }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 6
                    color: Theme.card
                    visible: cover.opacity < 1

                    Txt {
                        anchors.fill: parent
                        anchors.margins: 14 * Theme.u
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        text: app.appName
                        size: 18
                        font.weight: Font.DemiBold
                        color: Theme.textSoft
                    }
                }

                Image {
                    id: cover
                    anchors.fill: parent
                    source: Theme.art("tile/" + Math.ceil(shelf.tile * Screen.devicePixelRatio), app.art)
                    opacity: app.placeholder ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: Motion.ms.coverFade; easing.bezierCurve: Motion.curve.coverFade } }
                }

            }

            Txt {
                anchors.top: parent.bottom
                anchors.topMargin: 24 * Theme.u
                anchors.horizontalCenter: parent.horizontalCenter
                width: shelf.tile + 100 * Theme.u
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: app.appName
                size: 18
                font.weight: Font.DemiBold
                opacity: app.selected ? 1 : 0
                visible: opacity > 0

                // The old name is almost gone before the new one shows up
                Behavior on opacity { NumberAnimation { duration: app.selected ? Motion.ms.nameIn : Motion.ms.nameOut; easing.bezierCurve: app.selected ? Motion.curve.nameIn : Motion.curve.nameOut } }
            }

            MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPositionChanged: if (!scroll.running && !app.selected) appView.select(index, false)
                onClicked: function(event) {
                    appView.select(index, false)
                    if (event.button === Qt.RightButton) {
                        appView.options()
                    }
                    else {
                        appView.activate()
                    }
                }
                onPressAndHold: {
                    appView.select(index, false)
                    appView.options()
                }
            }
        }

        // White ring that slides to the selected tile
        Rectangle {
            parent: shelf.contentItem
            readonly property real gap: 8 * Theme.u

            // Only this is animated, not x, because resizing the window would start that
            property real position: shelf.currentIndex
            x: shelf.originX + position * (shelf.tile + shelf.spacing) - gap
            y: -gap
            z: 2
            width: shelf.tile + 2 * gap
            height: width
            radius: shelf.tile / 6 + gap
            color: "transparent"
            border.color: "#ffffff"
            border.width: 3 * Theme.u
            opacity: shelf.count > 0 && ringDelay.shown ? 1 : 0
            Behavior on position { enabled: ringDelay.shown; NumberAnimation { duration: Motion.ms.ring; easing.bezierCurve: Motion.curve.ring } }
            Behavior on opacity { NumberAnimation { duration: Motion.ms.ringFade; easing.bezierCurve: Motion.curve.ringFade } }

            Timer {
                id: ringDelay
                property bool shown: false
                interval: Motion.ms.ringDelay
                running: true
                onTriggered: shown = true
            }
        }
    }

    Txt {
        anchors.centerIn: parent
        visible: shelf.count === 0
        width: Math.min(parent.width - 144 * Theme.u, 640 * Theme.u)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        size: 20
        color: Theme.textSoft
        text: appView.pc && appView.pc.statusUnknown ? qsTr("Looking for %1").arg(appView.pc.name)
                                                     : appView.online ? qsTr("This computer doesn't seem to have any applications or some applications are hidden")
                                                                      : ""
    }

    // Replaces the name below the shelf while the PC can't be used
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: shelf.y + shelf.tile + 74 * Theme.u
        spacing: 16 * Theme.u
        opacity: appView.pc && !appView.online && !appView.pc.statusUnknown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms.offlineText; easing.bezierCurve: Motion.curve.offlineText } }

        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            size: 17
            color: Theme.textSoft
            text: !appView.pc ? "" : appView.waking ? qsTr("Waking up %1").arg(appView.pc.name)
                                                    : appView.pc.online ? qsTr("%1 needs to be paired again").arg(appView.pc.name)
                                                                        : qsTr("Can't reach %1").arg(appView.pc.name)
        }

        PushButton {
            anchors.horizontalCenter: parent.horizontalCenter
            activeFocusOnTab: false
            kind: "primary"
            visible: !!appView.pc && !appView.waking && (appView.pc.online || appView.pc.wakeable)
            text: appView.pc && appView.pc.online ? qsTr("Pair") : qsTranslate("PcView", "Wake PC")
            onClicked: appView.wake()
        }
    }

    HintBar {
        x: 56 * Theme.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24 * Theme.u
        hints: {
            var list = []
            if (appView.online && appView.current) {
                list.push({ "button": "A", "text": appView.current.running ? qsTr("Resume") : qsTr("Start"),
                            "texts": [qsTr("Resume"), qsTr("Start")], "action": appView.activate })
            }
            else if (appView.pc && !appView.pc.statusUnknown && !appView.waking && (appView.pc.online || appView.pc.wakeable)) {
                list.push({ "button": "A", "text": appView.pc.online ? qsTr("Pair") : qsTr("Wake up"), "action": appView.wake })
            }
            list.push({ "button": "B", "text": qsTr("Switch PC"), "action": pcPanel.openList })
            if (appView.current) {
                list.push({ "button": "X", "text": qsTr("Options"), "action": appView.options })
            }
            list.push({ "button": "Y", "text": qsTranslate("main", "Settings"), "action": window.openSettings })
            return list
        }
    }

    NavigableMenu {
        id: appMenu
        property var app: null

        NavigableMenuItem {
            text: appMenu.app && appMenu.app.running ? qsTr("Resume Game") : qsTr("Launch Game")
            visible: appView.online
            onTriggered: appView.launch(true)
        }
        NavigableMenuItem {
            text: qsTr("Quit Game")
            visible: appView.online && !!appMenu.app && appMenu.app.running
            onTriggered: appView.quitGame()
        }
        NavigableMenuItem {
            checkable: true
            checked: !!appMenu.app && appMenu.app.directLaunch
            text: qsTr("Direct Launch")
            enabled: !!appMenu.app && !appMenu.app.hidden
            onTriggered: appModel.setAppDirectLaunch(appMenu.app.row, !appMenu.app.directLaunch)

            ToolTip.text: qsTr("Launch this app immediately when the host is selected, bypassing the app selection grid.")
            ToolTip.delay: 1000
            ToolTip.timeout: 3000
            ToolTip.visible: hovered
        }
        NavigableMenuItem {
            checkable: true
            checked: !!appMenu.app && appMenu.app.hidden
            text: qsTr("Hide Game")
            enabled: !!appMenu.app && (appMenu.app.hidden || (!appMenu.app.running && !appMenu.app.directLaunch))
            onTriggered: appModel.setAppHidden(appMenu.app.row, !appMenu.app.hidden)

            ToolTip.text: qsTr("Hide this game from the app grid. To access hidden games, right-click on the host and choose %1.").arg(qsTr("View All Apps"))
            ToolTip.delay: 1000
            ToolTip.timeout: 5000
            ToolTip.visible: hovered
        }
    }

    NavigableMessageDialog {
        id: quitAppDialog
        property string appName : ""
        property bool segueToStream : false
        property string nextAppName: ""
        property int nextAppId: 0
        property string nextArt: ""
        text:qsTr("Are you sure you want to quit %1? Any unsaved progress will be lost.").arg(appName)
        standardButtons: Dialog.Yes | Dialog.No

        function quitApp() {
            var params = {
                "opacity": 0,
                "appName": appName,
                "quitRunningAppFn": function() { appModel.quitRunningApp() },
                "nextAppName": "",
                "nextSession": null
            }
            if (segueToStream) {
                // Store the session and app name if we're going to stream after
                // successfully quitting the old app.
                var nextSession = appModel.createSessionForApp(nextAppId)
                if (nextSession !== null) {
                    params.nextAppName = nextAppName
                    params.nextSession = nextSession
                    params.nextArt = nextArt
                }
            }

            stackView.push("qrc:/gui/QuitSegue.qml", params)
        }

        onAccepted: quitApp()
    }
}
