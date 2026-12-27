import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.2
import QtQuick.Window 2.2

import StreamingPreferences 1.0
import ComputerManager 1.0
import SystemProperties 1.0

import "console"
import "console/nav.js" as Nav

FocusScope {
    id: settingsPage
    objectName: qsTr("Settings")

    property int category: 0
    property int shownCategory: 0

    // Options that depend on the displays of this PC
    property var displaySizes: []
    property var displayRates: []

    // The row that the help text belongs to
    property Item helpRow: null

    readonly property var categories: [
        { "name": qsTr("Video"), "hint": qsTr("Setting values too high for your PC or network connection may cause lag, stuttering, or errors."), "page": videoPage },
        { "name": qsTr("Audio"), "hint": qsTr("What you hear while streaming."), "page": audioPage },
        { "name": qsTr("Host"), "hint": qsTr("How Moonlight finds and uses your PCs."), "page": hostPage },
        { "name": qsTr("Interface"), "hint": qsTr("How Moonlight itself looks and behaves."), "page": interfacePage },
        { "name": qsTr("Input"), "hint": qsTr("Mouse, keyboard and touchscreen."), "page": inputPage },
        { "name": qsTr("Controllers"), "hint": qsTr("Gamepads connected to this device."), "page": controllerPage },
        { "name": qsTr("About"), "hint": qsTr("Help and version information."), "page": aboutPage }
    ]

    focus: true

    Component.onCompleted: {
        // Refresh display data before using it to build the lists
        SystemProperties.refreshDisplays()

        var sizes = []
        var rates = []
        for (var i = 0; ; i++) {
            var native_ = SystemProperties.getNativeResolution(i)
            if (native_.width === 0) {
                // Exceeded max count of displays
                break
            }
            var safeArea = SystemProperties.getSafeAreaResolution(i)
            sizes.push({ "safe": false, "width": native_.width, "height": native_.height })
            sizes.push({ "safe": true, "width": safeArea.width, "height": safeArea.height })
        }
        for (i = 0; ; i++) {
            var rate = SystemProperties.getRefreshRate(i)
            if (rate === 0) {
                break
            }
            rates.push(rate)
        }
        displaySizes = sizes
        displayRates = rates
    }

    StackView.onActivated: navigation.itemAt(category).forceActiveFocus(Qt.TabFocusReason)

    // Save the prefs so the Session can observe the changes
    StackView.onDeactivating: StreamingPreferences.save()

    // Also save preferences on destruction, since we won't get a
    // deactivating callback if the user just closes Moonlight
    Component.onDestruction: StreamingPreferences.save()

    function resolutionOptions() {
        var list = [
            { "text": qsTr("720p"), "width": 1280, "height": 720 },
            { "text": qsTr("1080p"), "width": 1920, "height": 1080 },
            { "text": qsTr("1440p"), "width": 2560, "height": 1440 },
            { "text": qsTr("4K"), "width": 3840, "height": 2160 }
        ]

        // Add native and safe area resolutions for all attached displays, in order of size
        for (var i = 0; i < displaySizes.length; i++) {
            var size = displaySizes[i]
            var position = 0
            for (var j = 0; j < list.length && position >= 0; j++) {
                if (list[j].width === size.width && list[j].height === size.height) {
                    position = -1
                }
                else if (size.width * size.height > list[j].width * list[j].height) {
                    position = j + 1
                }
            }
            if (position >= 0) {
                list.splice(position, 0, {
                                "text": (size.safe ? qsTr("Native (Excluding Notch)") : qsTr("Native")) + " (" + size.width + "x" + size.height + ")",
                                "shortText": size.width + "x" + size.height,
                                "width": size.width, "height": size.height
                            })
            }
        }

        // Prune resolutions that are over the decoder's maximum
        var maximum = SystemProperties.maximumResolution
        if (maximum.width * maximum.height > 0) {
            list = list.filter(function(item) {
                return item.width * item.height <= maximum.width * maximum.height
            })
        }

        var found = false
        for (i = 0; i < list.length; i++) {
            list[i].value = list[i].width + "x" + list[i].height
            found = found || (list[i].width === StreamingPreferences.width && list[i].height === StreamingPreferences.height)
        }

        var current = StreamingPreferences.width + "x" + StreamingPreferences.height
        list.push(found ? { "text": qsTr("Custom"), "value": "custom", "confirm": true }
                        : { "text": qsTr("Custom") + " (" + current + ")", "shortText": qsTr("Custom"), "value": current, "confirm": true })
        return list
    }

    function setResolution(width, height) {
        StreamingPreferences.width = width
        StreamingPreferences.height = height
        StreamingPreferences.updateAutoBitrate()
    }

    function frameRateOptions() {
        var rates = [30, 60]
        for (var i = 0; i < displayRates.length; i++) {
            if (rates.indexOf(displayRates[i]) < 0) {
                rates.push(displayRates[i])
            }
        }
        rates.sort(function(a, b) { return a - b })

        var list = rates.map(function(rate) { return { "text": qsTr("%1 FPS").arg(rate), "value": rate } })
        var current = StreamingPreferences.fps
        list.push(rates.indexOf(current) >= 0 ? { "text": qsTr("Custom"), "value": -1, "confirm": true }
                                              : { "text": qsTr("Custom (%1 FPS)").arg(current), "shortText": qsTr("Custom"), "value": current, "confirm": true })
        return list
    }

    function setFrameRate(fps) {
        StreamingPreferences.fps = fps
        StreamingPreferences.updateAutoBitrate()
    }

    function displayModeOptions() {
        return [
            { "text": qsTr("Fullscreen"), "value": StreamingPreferences.WM_FULLSCREEN },
            { "text": qsTr("Borderless windowed"), "value": StreamingPreferences.WM_FULLSCREEN_DESKTOP },
            { "text": qsTr("Windowed"), "value": StreamingPreferences.WM_WINDOWED }
        ]
    }

    function retranslate(language) {
        // Retranslating is expensive, so only do it if the language actually changed
        if (StreamingPreferences.language === language) {
            return
        }
        StreamingPreferences.language = language
        if (!StreamingPreferences.retranslate()) {
            ToolTip.show(qsTr("You must restart Moonlight for this change to take effect"), 5000)
        }
        else {
            // Force the back operation to pop any AppView pages that exist.
            // The AppView stops working after retranslate() for some reason.
            window.clearOnBack = true
        }
    }

    function selectCategory(index) {
        if (index < 0 || index >= categories.length || index === category) {
            return
        }
        pageSwap.stop()
        pageSwap.direction = index > category ? 1 : -1
        category = index
        pageSwap.start()
    }

    function focusNavigation() {
        navigation.itemAt(category).forceActiveFocus(Qt.TabFocusReason)
    }

    function focusPage() {
        if (pageLoader.item) {
            Nav.focusFirst(pageLoader.item)
        }
    }

    function revealRow(row, immediate) {
        // Wait for rows that change their height
        if (row && pageLoader.item) {
            var y = row.mapToItem(pageLoader.item, 0, 0).y
            // More than the height of the fade at the bottom
            var margin = 40 * Theme.u
            var target = scroller.contentY
            if (y - margin < target) {
                target = y - margin
            }
            else if (y + row.height + margin > target + scroller.height) {
                target = y + row.height + margin - scroller.height
            }
            scrollAnimation.stop()
            scrollAnimation.to = Math.max(0, Math.min(target, Math.max(0, scroller.contentHeight - scroller.height)))
            if (immediate) {
                scroller.contentY = scrollAnimation.to
            }
            else if (Math.abs(scrollAnimation.to - scroller.contentY) > 1) {
                scrollAnimation.start()
            }
        }
    }

    Window.onActiveFocusItemChanged: {
        var item = Window.activeFocusItem
        if (item && item.settingRow === true) {
            helpRow = item
            revealRow(item)
        }
    }

    SequentialAnimation {
        id: pageSwap
        property int direction: 1
        readonly property string axis: Motion.style.settings === "horizontal" ? "x" : "y"
        readonly property int distance: Motion.style.settings === "fade" ? 0 : direction

        ParallelAnimation {
            NumberAnimation { target: page; property: "opacity"; to: 0; duration: Motion.ms.categoryFadeOut; easing.bezierCurve: Motion.curve.categoryFadeOut }
            NumberAnimation { target: slide; property: pageSwap.axis; to: -24 * Theme.u * pageSwap.distance; duration: Motion.ms.categoryOut; easing.bezierCurve: Motion.curve.categoryOut }
        }
        ScriptAction {
            script: {
                settingsPage.helpRow = null
                scroller.place = 0
                scroller.contentY = 0
                settingsPage.shownCategory = settingsPage.category
                slide.x = slide.y = 0
                slide[pageSwap.axis] = 34 * Theme.u * pageSwap.distance
            }
        }
        ParallelAnimation {
            NumberAnimation { target: page; property: "opacity"; to: 1; duration: Motion.ms.categoryFadeIn; easing.bezierCurve: Motion.curve.categoryFadeIn }
            NumberAnimation { target: slide; property: pageSwap.axis; to: 0; duration: Motion.ms.categoryIn; easing.bezierCurve: Motion.curve.categoryIn }
        }
    }

    // Categories
    Item {
        id: rail
        x: 56 * Theme.u
        y: 36 * Theme.u
        width: 262 * Theme.u
        height: parent.height

        PushButton {
            id: backButton
            text: qsTr("Back")
            icon: "chevron_left"
            iconSize: 16
            padding: 16 * Theme.u
            implicitHeight: 44 * Theme.u
            radius: 14 * Theme.u
            activeFocusOnTab: false
            onClicked: window.goBack()
        }

        Txt {
            id: title
            anchors.top: backButton.bottom
            anchors.topMargin: 22 * Theme.u
            x: 4 * Theme.u
            text: settingsPage.objectName
            size: 38
            font.weight: Font.Light
        }

        Item {
            id: navigationArea
            anchors.top: title.bottom
            anchors.topMargin: 18 * Theme.u
            width: parent.width

            readonly property real pitch: 56 * Theme.u

            Rectangle {
                property real position: settingsPage.category
                y: position * navigationArea.pitch
                width: parent.width
                height: 50 * Theme.u
                radius: 16 * Theme.u
                color: "#ffffff"
                Behavior on position { NumberAnimation { duration: Motion.ms.categoryMark; easing.bezierCurve: Motion.curve.categoryMark } }
            }

            Repeater {
                id: navigation
                model: settingsPage.categories.length

                Item {
                    y: index * navigationArea.pitch
                    width: navigationArea.width
                    height: 50 * Theme.u
                    activeFocusOnTab: true

                    Keys.onUpPressed: {
                        if (index > 0) {
                            settingsPage.selectCategory(index - 1)
                            settingsPage.focusNavigation()
                        }
                    }
                    Keys.onDownPressed: {
                        if (index < navigation.count - 1) {
                            settingsPage.selectCategory(index + 1)
                            settingsPage.focusNavigation()
                        }
                    }
                    Keys.onRightPressed: settingsPage.focusPage()
                    Keys.onReturnPressed: settingsPage.focusPage()
                    Keys.onEnterPressed: settingsPage.focusPage()

                    Txt {
                        x: 18 * Theme.u
                        height: parent.height
                        width: parent.width - 36 * Theme.u
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        text: settingsPage.categories[index].name
                        size: 17
                        font.weight: Font.DemiBold
                        color: index === settingsPage.category ? Theme.textDark : navMouse.containsMouse ? Theme.text : Theme.textSoft
                        Behavior on color { ColorAnimation { duration: Motion.ms.categoryColor; easing.bezierCurve: Motion.curve.categoryColor } }
                    }

                    MouseArea {
                        id: navMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            settingsPage.selectCategory(index)
                            settingsPage.focusNavigation()
                        }
                    }
                }
            }
        }
    }

    // Rows of the selected category
    Item {
        id: page
        anchors.left: rail.right
        anchors.leftMargin: 68 * Theme.u
        anchors.right: parent.right
        anchors.rightMargin: 56 * Theme.u
        anchors.top: parent.top
        anchors.topMargin: 44 * Theme.u
        anchors.bottom: parent.bottom
        transform: Translate { id: slide }

        Keys.onUpPressed: Nav.step(pageLoader.item, -1)
        Keys.onDownPressed: Nav.step(pageLoader.item, 1)
        Keys.onLeftPressed: settingsPage.focusNavigation()

        Txt {
            id: pageTitle
            text: settingsPage.categories[settingsPage.shownCategory].name
            size: 28
            font.bold: true
        }

        Txt {
            id: pageHint
            anchors.top: pageTitle.bottom
            anchors.topMargin: 5 * Theme.u
            width: parent.width
            wrapMode: Text.Wrap
            text: settingsPage.categories[settingsPage.shownCategory].hint
            size: 15
            color: Theme.textDim
        }

        Flickable {
            id: scroller
            anchors.top: pageHint.bottom
            anchors.topMargin: 16 * Theme.u
            anchors.bottom: helpArea.top
            anchors.bottomMargin: 10 * Theme.u
            width: parent.width
            contentHeight: pageLoader.height
            boundsBehavior: Flickable.DragOverBounds
            clip: true

            // Scale of the rows and height of this area when they were last arranged
            property real arrangedScale: 1
            property real arrangedHeight: 0
            // Position in units of Theme.u. Not updated while the window is resized: the
            // area grows before the rows do, and Flickable then moves them to its limit.
            property real place: 0

            function arrange() {
                if (arrangedScale !== Theme.u || arrangedHeight !== height) {
                    scrollAnimation.stop()
                    arrangedScale = Theme.u
                    arrangedHeight = height
                    var kept = place
                    contentY = Math.max(0, Math.min(kept * Theme.u, contentHeight - height))
                    place = kept
                }
            }

            onContentYChanged: {
                if (arrangedScale === Theme.u && arrangedHeight === height) {
                    place = contentY / Theme.u
                }
            }
            onHeightChanged: Qt.callLater(arrange)
            onContentHeightChanged: {
                // Keep the same rows in view when the window is resized
                var resized = arrangedScale !== Theme.u
                if (resized) {
                    arrange()
                }

                // Room for the rows that are still unfolding
                if (settingsPage.helpRow && settingsPage.helpRow.open) {
                    settingsPage.revealRow(settingsPage.helpRow, resized)
                }
            }

            NumberAnimation {
                id: scrollAnimation
                target: scroller
                property: "contentY"
                duration: Motion.ms.settingsScroll
                easing.bezierCurve: Motion.curve.settingsScroll
            }

            Loader {
                id: pageLoader
                width: parent.width
                sourceComponent: settingsPage.categories[settingsPage.shownCategory].page
            }

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }

        // Fade out the rows at the bottom instead of cutting them off
        Rectangle {
            anchors.bottom: scroller.bottom
            width: parent.width
            height: 28 * Theme.u
            opacity: scroller.contentHeight - scroller.height - scroller.contentY > 2 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms.helpIn; easing.bezierCurve: Motion.curve.helpIn } }
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(5 / 255, 9 / 255, 27 / 255, 0) }
                GradientStop { position: 1; color: Qt.rgba(5 / 255, 9 / 255, 27 / 255, 1) }
            }
        }

        // Explains the current row
        Txt {
            id: helpArea
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18 * Theme.u
            width: parent.width
            height: 62 * Theme.u
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            size: 13.5
            color: Theme.textDim
            property string wanted: settingsPage.helpRow ? settingsPage.helpRow.help : ""
            onWantedChanged: helpSwap.restart()

            SequentialAnimation {
                id: helpSwap
                NumberAnimation { target: helpArea; property: "opacity"; to: 0; duration: Motion.ms.helpOut; easing.bezierCurve: Motion.curve.helpOut }
                ScriptAction { script: helpArea.text = helpArea.wanted }
                NumberAnimation { target: helpArea; property: "opacity"; to: 1; duration: Motion.ms.helpIn; easing.bezierCurve: Motion.curve.helpIn }
            }
        }
    }

    HintBar {
        x: 56 * Theme.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24 * Theme.u
        hints: [{ "button": "B", "text": qsTr("Back"), "action": window.goBack }]
    }

    Component {
        id: videoPage

        Column {
            spacing: 6 * Theme.u

            ChoiceRow {
                label: qsTr("Resolution")
                options: settingsPage.resolutionOptions()
                value: StreamingPreferences.width + "x" + StreamingPreferences.height
                onPicked: function(value) {
                    var option = options[indexOf(value)]
                    if (option.confirm) {
                        customResolutionDialog.open()
                    }
                    else {
                        settingsPage.setResolution(option.width, option.height)
                    }
                }
            }
            ChoiceRow {
                label: qsTr("Frame rate")
                options: settingsPage.frameRateOptions()
                value: StreamingPreferences.fps
                onPicked: function(value) {
                    if (options[indexOf(value)].confirm) {
                        customFpsDialog.open()
                    }
                    else {
                        settingsPage.setFrameRate(value)
                    }
                }
            }
            ChoiceRow {
                label: qsTr("Video bitrate")
                help: qsTr("Lower the bitrate on slower connections. Raise the bitrate to increase image quality.") + " " +
                      qsTr("The exact value follows from your resolution and frame rate.")
                options: [
                    { "text": qsTr("Low"), "value": StreamingPreferences.BQ_LOW },
                    { "text": qsTr("High"), "value": StreamingPreferences.BQ_HIGH },
                    { "text": qsTr("Max"), "value": StreamingPreferences.BQ_MAX }
                ]
                valueText: (valueIndex >= 0 ? options[valueIndex].text + "  ·  " : "") + qsTr("%1 Mbps").arg(StreamingPreferences.bitrateKbps / 1000)

                // Nothing is selected for bitrates that were set by hand
                value: StreamingPreferences.autoAdjustBitrate ? StreamingPreferences.bitrateQuality : -1
                onPicked: function(value) {
                    StreamingPreferences.bitrateQuality = value
                    StreamingPreferences.autoAdjustBitrate = true
                    StreamingPreferences.updateAutoBitrate()
                }
            }
            ChoiceRow {
                label: qsTr("Display mode")
                help: qsTr("Fullscreen generally provides the best performance, but borderless windowed may work better with features like macOS Spaces, Alt+Tab, screenshot tools, on-screen overlays, etc.")
                visible: SystemProperties.hasDesktopEnvironment
                enabled: !SystemProperties.rendererAlwaysFullScreen
                options: settingsPage.displayModeOptions()
                value: StreamingPreferences.windowMode
                onPicked: function(value) { StreamingPreferences.windowMode = value }
            }
            ToggleRow {
                label: qsTr("V-Sync")
                help: qsTr("Disabling V-Sync allows sub-frame rendering latency, but it can display visible tearing")
                checked: StreamingPreferences.enableVsync
                onToggled: function(on) { StreamingPreferences.enableVsync = on }
            }
            ToggleRow {
                label: qsTr("Frame pacing")
                help: qsTr("Frame pacing reduces micro-stutter by delaying frames that come in too early")
                enabled: StreamingPreferences.enableVsync
                checked: StreamingPreferences.enableVsync && StreamingPreferences.framePacing
                onToggled: function(on) { StreamingPreferences.framePacing = on }
            }
            ToggleRow {
                label: qsTr("Enable HDR")
                help: enabled ? qsTr("The stream will be HDR-capable, but some games may require an HDR monitor on your host PC to enable HDR mode.")
                              : qsTr("HDR streaming is not supported on this PC.")
                enabled: SystemProperties.supportsHdr
                checked: enabled && StreamingPreferences.enableHdr
                onToggled: function(on) { StreamingPreferences.enableHdr = on }
            }
            ToggleRow {
                label: qsTr("Show performance stats while streaming")
                help: qsTr("Display real-time stream performance information while streaming.") + " " +
                      qsTr("You can toggle it at any time while streaming using Ctrl+Alt+Shift+S or Select+L1+R1+X.") + " " +
                      qsTr("The performance overlay is not supported on Steam Link or Raspberry Pi.")
                checked: StreamingPreferences.showPerformanceOverlay
                onToggled: function(on) { StreamingPreferences.showPerformanceOverlay = on }
            }
            ChoiceRow {
                label: qsTr("Video codec")
                options: [
                    { "text": qsTr("Automatic"), "value": StreamingPreferences.VCC_AUTO },
                    { "text": qsTr("H.264"), "value": StreamingPreferences.VCC_FORCE_H264 },
                    { "text": qsTr("HEVC (H.265)"), "value": StreamingPreferences.VCC_FORCE_HEVC },
                    { "text": qsTr("AV1"), "value": StreamingPreferences.VCC_FORCE_AV1 }
                ]
                value: StreamingPreferences.videoCodecConfig
                onPicked: function(value) { StreamingPreferences.videoCodecConfig = value }
            }
            ChoiceRow {
                label: qsTr("Video decoder")
                options: [
                    { "text": qsTr("Automatic"), "value": StreamingPreferences.VDS_AUTO },
                    { "text": qsTr("Force software decoding"), "value": StreamingPreferences.VDS_FORCE_SOFTWARE },
                    { "text": qsTr("Force hardware decoding"), "value": StreamingPreferences.VDS_FORCE_HARDWARE }
                ]
                value: StreamingPreferences.videoDecoderSelection
                onPicked: function(value) { StreamingPreferences.videoDecoderSelection = value }
            }
            ChoiceRow {
                label: qsTr("Renderer")
                visible: SystemProperties.isDarwin
                options: [
                    { "text": qsTr("Automatic"), "value": StreamingPreferences.RS_AUTO },
                    { "text": "Vulkan", "value": StreamingPreferences.RS_VULKAN },
                    { "text": "Metal", "value": StreamingPreferences.RS_METAL },
                    { "text": "AVSampleBufferDisplayLayer", "value": StreamingPreferences.RS_AVSBDL }
                ]
                value: StreamingPreferences.rendererSelection
                onPicked: function(value) { StreamingPreferences.rendererSelection = value }
            }
            ToggleRow {
                label: qsTr("Enable YUV 4:4:4")
                help: qsTr("Good for streaming desktop and text-heavy games, but not recommended for fast-paced games.")
                checked: StreamingPreferences.enableYUV444
                onToggled: function(on) {
                    StreamingPreferences.enableYUV444 = on
                    StreamingPreferences.updateAutoBitrate()
                }
            }
            ToggleRow {
                label: qsTr("Unlock bitrate limit (Experimental)")
                help: qsTr("This unlocks extremely high video bitrates for use with Sunshine hosts. It should only be used when streaming over an Ethernet LAN connection.")
                checked: StreamingPreferences.unlockBitrate
                onToggled: function(on) {
                    StreamingPreferences.unlockBitrate = on
                    if (StreamingPreferences.autoAdjustBitrate) {
                        StreamingPreferences.updateAutoBitrate()
                    }
                    else if (!on) {
                        StreamingPreferences.bitrateKbps = Math.min(StreamingPreferences.bitrateKbps, 150000)
                    }
                }
            }
        }
    }

    Component {
        id: audioPage

        Column {
            spacing: 6 * Theme.u

            ChoiceRow {
                label: qsTr("Audio configuration")
                options: [
                    { "text": qsTr("Stereo"), "value": StreamingPreferences.AC_STEREO },
                    { "text": qsTr("5.1 surround sound"), "value": StreamingPreferences.AC_51_SURROUND },
                    { "text": qsTr("7.1 surround sound"), "value": StreamingPreferences.AC_71_SURROUND }
                ]
                value: StreamingPreferences.audioConfig
                onPicked: function(value) { StreamingPreferences.audioConfig = value }
            }
            ToggleRow {
                label: qsTr("Mute host PC speakers while streaming")
                help: qsTr("You must restart any game currently in progress for this setting to take effect")
                checked: !StreamingPreferences.playAudioOnHost
                onToggled: function(on) { StreamingPreferences.playAudioOnHost = !on }
            }
            ToggleRow {
                label: qsTr("Mute audio stream when Moonlight is not the active window")
                help: qsTr("Mutes Moonlight's audio when you Alt+Tab out of the stream or click on a different window.")
                visible: SystemProperties.hasDesktopEnvironment
                checked: StreamingPreferences.muteOnFocusLoss
                onToggled: function(on) { StreamingPreferences.muteOnFocusLoss = on }
            }
        }
    }

    Component {
        id: hostPage

        Column {
            spacing: 6 * Theme.u

            ToggleRow {
                label: qsTr("Optimize game settings for streaming")
                checked: StreamingPreferences.gameOptimizations
                onToggled: function(on) { StreamingPreferences.gameOptimizations = on }
            }
            ToggleRow {
                label: qsTr("Quit app on host PC after ending stream")
                help: qsTr("This will close the app or game you are streaming when you end your stream. You will lose any unsaved progress!")
                checked: StreamingPreferences.quitAppAfter
                onToggled: function(on) { StreamingPreferences.quitAppAfter = on }
            }
            ToggleRow {
                label: qsTr("Automatically find PCs on the local network (Recommended)")
                checked: StreamingPreferences.enableMdns
                onToggled: function(on) {
                    StreamingPreferences.enableMdns = on

                    // Restart polling so the mDNS change takes effect
                    if (window.pollingActive) {
                        ComputerManager.stopPollingAsync()
                        ComputerManager.startPolling()
                    }
                }
            }
            ToggleRow {
                label: qsTr("Automatically detect blocked connections (Recommended)")
                checked: StreamingPreferences.detectNetworkBlocking
                onToggled: function(on) { StreamingPreferences.detectNetworkBlocking = on }
            }
        }
    }

    Component {
        id: interfacePage

        Column {
            spacing: 6 * Theme.u

            ChoiceRow {
                label: qsTr("Language")
                options: [
                    { "text": qsTr("Automatic"), "value": StreamingPreferences.LANG_AUTO },
                    { "text": "Deutsch", "value": StreamingPreferences.LANG_DE },
                    { "text": "English", "value": StreamingPreferences.LANG_EN },
                    { "text": "Français", "value": StreamingPreferences.LANG_FR },
                    { "text": "简体中文", "value": StreamingPreferences.LANG_ZH_CN },
                    { "text": "Norwegian Bokmål", "value": StreamingPreferences.LANG_NB_NO },
                    { "text": "русский", "value": StreamingPreferences.LANG_RU },
                    { "text": "Español", "value": StreamingPreferences.LANG_ES },
                    { "text": "日本語", "value": StreamingPreferences.LANG_JA },
                    { "text": "Tiếng Việt", "value": StreamingPreferences.LANG_VI },
                    { "text": "ภาษาไทย", "value": StreamingPreferences.LANG_TH },
                    { "text": "한국어", "value": StreamingPreferences.LANG_KO },
                    { "text": "Magyar", "value": StreamingPreferences.LANG_HU },
                    { "text": "Nederlands", "value": StreamingPreferences.LANG_NL },
                    { "text": "Svenska", "value": StreamingPreferences.LANG_SV },
                    { "text": "Türkçe", "value": StreamingPreferences.LANG_TR },
                    { "text": "繁體中文", "value": StreamingPreferences.LANG_ZH_TW },
                    { "text": "Português", "value": StreamingPreferences.LANG_PT },
                    { "text": "Português do Brasil", "value": StreamingPreferences.LANG_PT_BR },
                    { "text": "Ελληνικά", "value": StreamingPreferences.LANG_EL },
                    { "text": "Italiano", "value": StreamingPreferences.LANG_IT },
                    { "text": "Język polski", "value": StreamingPreferences.LANG_PL },
                    { "text": "Čeština", "value": StreamingPreferences.LANG_CS },
                    { "text": "Български", "value": StreamingPreferences.LANG_BG },
                    { "text": "தமிழ்", "value": StreamingPreferences.LANG_TA }
                    // These translations aren't complete enough yet: Українська (LANG_UK), हिन्दी (LANG_HI),
                    // עִבְרִית (LANG_HE), کرمانجیی خواروو (LANG_CKB), Lietuvių kalba (LANG_LT), Eesti (LANG_ET),
                    // Esperanto (LANG_EO)
                ]
                value: StreamingPreferences.language
                onPicked: function(value) { settingsPage.retranslate(value) }
            }
            ChoiceRow {
                label: qsTr("GUI display mode")
                visible: SystemProperties.hasDesktopEnvironment
                options: [
                    { "text": qsTr("Windowed"), "value": StreamingPreferences.UI_WINDOWED },
                    { "text": qsTr("Maximized"), "value": StreamingPreferences.UI_MAXIMIZED },
                    { "text": qsTr("Fullscreen"), "value": StreamingPreferences.UI_FULLSCREEN }
                ]
                value: StreamingPreferences.uiDisplayMode
                onPicked: function(value) { StreamingPreferences.uiDisplayMode = value }
            }
            ToggleRow {
                label: qsTr("Show connection quality warnings")
                checked: StreamingPreferences.connectionWarnings
                onToggled: function(on) { StreamingPreferences.connectionWarnings = on }
            }
            ToggleRow {
                label: qsTr("Show configuration warnings")
                checked: StreamingPreferences.configurationWarnings
                onToggled: function(on) { StreamingPreferences.configurationWarnings = on }
            }
            ToggleRow {
                label: qsTr("Discord Rich Presence integration")
                help: qsTr("Updates your Discord status to display the name of the game you're streaming.")
                visible: SystemProperties.hasDiscordIntegration
                checked: StreamingPreferences.richPresence
                onToggled: function(on) { StreamingPreferences.richPresence = on }
            }
            ToggleRow {
                label: qsTr("Keep the display awake while streaming")
                help: qsTr("Prevents the screensaver from starting or the display from going to sleep while streaming.")
                checked: StreamingPreferences.keepAwake
                onToggled: function(on) { StreamingPreferences.keepAwake = on }
            }
        }
    }

    Component {
        id: inputPage

        Column {
            spacing: 6 * Theme.u

            ToggleRow {
                label: qsTr("Optimize mouse for remote desktop instead of games")
                help: qsTr("This enables seamless mouse control without capturing the client's mouse cursor. It is ideal for remote desktop usage but will not work in most games.") + " " +
                      qsTr("You can toggle this while streaming using Ctrl+Alt+Shift+M.") + " " +
                      qsTr("NOTE: Due to a bug in GeForce Experience, this option may not work properly if your host PC has multiple monitors.")
                checked: StreamingPreferences.absoluteMouseMode
                onToggled: function(on) { StreamingPreferences.absoluteMouseMode = on }
            }
            ChoiceRow {
                label: qsTr("Capture system keyboard shortcuts")
                help: qsTr("This enables the capture of system-wide keyboard shortcuts like Alt+Tab that would normally be handled by the client OS while streaming.") + " " +
                      qsTr("NOTE: Certain keyboard shortcuts like Ctrl+Alt+Del on Windows cannot be intercepted by any application, including Moonlight.")
                enabled: SystemProperties.hasDesktopEnvironment
                options: [
                    { "text": qsTr("Off"), "value": StreamingPreferences.CSK_OFF },
                    { "text": qsTr("in fullscreen"), "value": StreamingPreferences.CSK_FULLSCREEN },
                    { "text": qsTr("always"), "value": StreamingPreferences.CSK_ALWAYS }
                ]
                value: enabled ? StreamingPreferences.captureSysKeysMode : StreamingPreferences.CSK_ALWAYS
                onPicked: function(value) { StreamingPreferences.captureSysKeysMode = value }
            }
            ToggleRow {
                label: qsTr("Use touchscreen as a virtual trackpad")
                help: qsTr("When checked, the touchscreen acts like a trackpad. When unchecked, the touchscreen will directly control the mouse pointer.")
                checked: !StreamingPreferences.absoluteTouchMode
                onToggled: function(on) { StreamingPreferences.absoluteTouchMode = !on }
            }
            ToggleRow {
                label: qsTr("Swap left and right mouse buttons")
                checked: StreamingPreferences.swapMouseButtons
                onToggled: function(on) { StreamingPreferences.swapMouseButtons = on }
            }
            ToggleRow {
                label: qsTr("Reverse mouse scrolling direction")
                checked: StreamingPreferences.reverseScrollDirection
                onToggled: function(on) { StreamingPreferences.reverseScrollDirection = on }
            }
        }
    }

    Component {
        id: controllerPage

        Column {
            spacing: 6 * Theme.u

            ToggleRow {
                label: qsTr("Swap A/B and X/Y gamepad buttons")
                help: qsTr("This switches gamepads into a Nintendo-style button layout")
                checked: StreamingPreferences.swapFaceButtons
                onToggled: function(on) { StreamingPreferences.swapFaceButtons = on }
            }
            ToggleRow {
                label: qsTr("Force gamepad #1 always connected")
                help: qsTr("Forces a single gamepad to always stay connected to the host, even if no gamepads are actually connected to this PC.") + " " +
                      qsTr("Only enable this option when streaming a game that doesn't support gamepads being connected after startup.")
                checked: !StreamingPreferences.multiController
                onToggled: function(on) { StreamingPreferences.multiController = !on }
            }
            ToggleRow {
                label: qsTr("Enable mouse control with gamepads by holding the 'Start' button")
                checked: StreamingPreferences.gamepadMouse
                onToggled: function(on) { StreamingPreferences.gamepadMouse = on }
            }
            ToggleRow {
                label: qsTr("Process gamepad input when Moonlight is in the background")
                help: qsTr("Allows Moonlight to capture gamepad inputs even if it's not the current window in focus")
                visible: SystemProperties.hasDesktopEnvironment
                checked: StreamingPreferences.backgroundGamepad
                onToggled: function(on) { StreamingPreferences.backgroundGamepad = on }
            }
        }
    }

    Component {
        id: aboutPage

        Column {
            spacing: 6 * Theme.u

            ActionRow {
                label: qsTr("Version")
                value: SystemProperties.versionString
            }
            ActionRow {
                label: qsTranslate("main", "Help")
                link: true
                visible: SystemProperties.hasBrowser
                // TODO need to make sure browser is brought to foreground.
                onActivated: Qt.openUrlExternally("https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide")
            }
            ActionRow {
                label: qsTranslate("main", "Join our community on Discord")
                link: true
                visible: SystemProperties.hasBrowser
                onActivated: Qt.openUrlExternally("https://moonlight-stream.org/discord")
            }
        }
    }

    // The dialogs accept empty fields, which keep the current value
    NavigableDialog {
        id: customResolutionDialog
        standardButtons: Dialog.Ok | Dialog.Cancel

        function isInputValid() {
            return (widthField.acceptableInput || !widthField.text) && (heightField.acceptableInput || !heightField.text)
        }

        function validate() {
            standardButton(Dialog.Ok).enabled = isInputValid()
        }

        onOpened: {
            // Force keyboard focus on the textbox so keyboard navigation works
            widthField.forceActiveFocus()
            validate()
        }

        onClosed: {
            widthField.clear()
            heightField.clear()
        }

        onAccepted: {
            // Reject if there's invalid input
            if (isInputValid()) {
                settingsPage.setResolution(widthField.text ? Number.fromLocaleString(Qt.locale(), widthField.text) : StreamingPreferences.width,
                                           heightField.text ? Number.fromLocaleString(Qt.locale(), heightField.text) : StreamingPreferences.height)
            }
        }

        ColumnLayout {
            spacing: 12

            Label {
                text: qsTr("Enter a custom resolution:")
                font.bold: true
            }

            RowLayout {
                TextField {
                    id: widthField
                    maximumLength: 5
                    inputMethodHints: Qt.ImhDigitsOnly
                    placeholderText: StreamingPreferences.width
                    validator: IntValidator{bottom:256; top:8192}
                    focus: true
                    onTextChanged: if (customResolutionDialog.opened) customResolutionDialog.validate()
                    Keys.onReturnPressed: customResolutionDialog.accept()
                    Keys.onEnterPressed: customResolutionDialog.accept()
                }

                Label {
                    text: "x"
                    font.bold: true
                }

                TextField {
                    id: heightField
                    maximumLength: 5
                    inputMethodHints: Qt.ImhDigitsOnly
                    placeholderText: StreamingPreferences.height
                    validator: IntValidator{bottom:256; top:8192}
                    onTextChanged: if (customResolutionDialog.opened) customResolutionDialog.validate()
                    Keys.onReturnPressed: customResolutionDialog.accept()
                    Keys.onEnterPressed: customResolutionDialog.accept()
                }
            }

            Label {
                text: qsTr("Custom resolutions are not officially supported by GeForce Experience, so it will not set your host display resolution. You will need to set it manually while in game.") + "\n\n" +
                      qsTr("Resolutions that are not supported by your client or host PC may cause streaming errors.")
                wrapMode: Label.WordWrap
                color: Theme.textDim
                Layout.maximumWidth: 420
            }
        }
    }

    NavigableDialog {
        id: customFpsDialog
        standardButtons: Dialog.Ok | Dialog.Cancel

        function isInputValid() {
            return fpsField.acceptableInput || !fpsField.text
        }

        function validate() {
            standardButton(Dialog.Ok).enabled = isInputValid()
        }

        onOpened: {
            // Force keyboard focus on the textbox so keyboard navigation works
            fpsField.forceActiveFocus()
            validate()
        }

        onClosed: fpsField.clear()

        onAccepted: {
            if (isInputValid() && fpsField.text) {
                settingsPage.setFrameRate(Number.fromLocaleString(Qt.locale(), fpsField.text))
            }
        }

        ColumnLayout {
            spacing: 12

            Label {
                text: qsTr("Enter a custom frame rate:")
                font.bold: true
            }

            TextField {
                id: fpsField
                maximumLength: 4
                inputMethodHints: Qt.ImhDigitsOnly
                placeholderText: StreamingPreferences.fps
                validator: IntValidator{bottom:10; top:9999}
                focus: true
                onTextChanged: if (customFpsDialog.opened) customFpsDialog.validate()
                Keys.onReturnPressed: customFpsDialog.accept()
                Keys.onEnterPressed: customFpsDialog.accept()
            }
        }
    }
}
