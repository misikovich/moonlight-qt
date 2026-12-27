import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3
import QtQuick.Window 2.2
import QtQuick.Controls.Material 2.2

import ComputerManager 1.0
import AutoUpdateChecker 1.0
import StreamingPreferences 1.0
import SystemProperties 1.0
import SdlGamepadKeyNavigation 1.0

import "console"

ApplicationWindow {
    property bool pollingActive: false

    // Set by SettingsView to force the back operation to pop all
    // pages except the initial view. This is required when doing
    // a retranslate() because AppView breaks for some reason.
    property bool clearOnBack: false

    id: window
    width: 1280
    height: 720
    color: Theme.background

    Material.background: Theme.sheet
    Material.accent: Theme.toggle

    // Keep the scale of the UI in sync with the window
    Binding { target: Theme; property: "windowWidth"; value: window.width }
    Binding { target: Theme; property: "windowHeight"; value: window.height }

    // PC of the last opened shelf
    property string lastPcUuid

    // This function runs prior to creation of the initial StackView item
    function doEarlyInit() {
        SdlGamepadKeyNavigation.enable()

        // CLI commands find their PC on their own
        if (isGuiLaunch) {
            pcRegistry.initialize()
        }
    }

    // macOS animates into and out of fullscreen, and Qt loses changes
    // of the window state meanwhile. Apply them when that is over.
    Timer {
        property bool changed: false

        id: displayModeTimer
        interval: Qt.platform.os === "osx" ? 1000 : 0
        onTriggered: {
            if (changed) {
                changed = false
                applyDisplayMode()
            }
        }
    }

    // Shows the window according to the user's preferences
    function applyDisplayMode() {
        if (displayModeTimer.running) {
            displayModeTimer.changed = true
            return
        }
        displayModeTimer.start()

        if (SystemProperties.hasDesktopEnvironment) {
            if (StreamingPreferences.uiDisplayMode == StreamingPreferences.UI_MAXIMIZED) {
                window.showMaximized()
            }
            else if (StreamingPreferences.uiDisplayMode == StreamingPreferences.UI_FULLSCREEN) {
                window.showFullScreen()
            }
            else {
                window.showNormal()
            }
        } else {
            window.showFullScreen()
        }
    }

    Component.onCompleted: {
        applyDisplayMode()
        StreamingPreferences.uiDisplayModeChanged.connect(applyDisplayMode)

        if (isGuiLaunch) {
            // Display any modal dialogs for configuration warnings
            if (StreamingPreferences.configurationWarnings) {
                if (SystemProperties.isWow64) {
                    wow64Dialog.open()
                }

                // Hardware acceleration and unmapped gamepads are checked asynchronously
                SystemProperties.hasHardwareAccelerationChanged.connect(hasHardwareAccelerationChanged)
                SystemProperties.unmappedGamepadsChanged.connect(hasUnmappedGamepadsChanged)
            }

            // We still need to load the remaining properties even if config warnings are disabled,
            // since some of them are used by the SettingsView to enable/disable certain options.
            SystemProperties.startAsyncLoad()
        }
    }

    function hasHardwareAccelerationChanged() {
        if (!SystemProperties.hasHardwareAcceleration && StreamingPreferences.videoDecoderSelection !== StreamingPreferences.VDS_FORCE_SOFTWARE) {
            noHwDecoderDialog.open()
        }
    }

    function hasUnmappedGamepadsChanged() {
        if (SystemProperties.unmappedGamepads) {
            unmappedGamepadDialog.unmappedGamepads = SystemProperties.unmappedGamepads
            unmappedGamepadDialog.open()
        }
    }

    // It would be better to use TextMetrics here, but it always lays out
    // the text slightly more compactly than real Text does in ToolTip,
    // causing unexpected line breaks to be inserted
    Text {
        id: tooltipTextLayoutHelper
        visible: false
        font: ToolTip.toolTip.font
        text: ToolTip.toolTip.text
    }

    // This configures the maximum width of the singleton attached QML ToolTip. If left unconstrained,
    // it will never insert a line break and just extend on forever.
    ToolTip.toolTip.contentWidth: Math.min(tooltipTextLayoutHelper.width, 400)

    function goBack() {
        if (stackView.busy) {
            return
        }

        if (clearOnBack) {
            // Pop all items except the first one, and return to the same PC from there
            stackView.get(0).reopenUuid = lastPcUuid
            stackView.pop(null)
            clearOnBack = false
        }
        else {
            stackView.pop()
        }
    }

    // Opens the shelf of a PC that was added before
    function openPc(uuid, showHiddenGames, immediate) {
        var pc = pcRegistry.find(uuid)
        var item = stackView.currentItem
        if (stackView.busy || !pc || !pc.known) {
            return
        }

        lastPcUuid = uuid
        var params = {"computerUuid": uuid, "objectName": pc.name, "showHiddenGames": !!showHiddenGames}
        if (item instanceof PcView) {
            if (!immediate) {
                params.opacity = 0
            }
            stackView.push("qrc:/gui/AppView.qml", params, immediate ? StackView.Immediate : undefined)
        }
        else if (item instanceof AppView &&
                 (item.computerUuid !== uuid || item.showHiddenGames !== params.showHiddenGames)) {
            params.opacity = 0
            stackView.replace(item, "qrc:/gui/AppView.qml", params)
        }
    }

    function openSettings() {
        if (toolBar.visible && stackView.currentItem) {
            navigateTo("qrc:/gui/SettingsView.qml", SettingsView)
        }
    }

    Backdrop {
        id: backdrop
        anchors.fill: parent
        dim: stackView.currentItem instanceof SettingsView ? 0.8 : 0
    }

    StackView {
        id: stackView
        anchors.fill: parent
        focus: true

        // Views fade into each other, on top of the shared background
        pushEnter: PageEnter {}
        pushExit: PageExit {}
        popEnter: PageEnter { direction: -1 }
        popExit: PageExit { direction: -1 }
        replaceEnter: PageEnter {}
        replaceExit: PageExit {}

        Component.onCompleted: {
            // Perform our early initialization before constructing
            // the initial view and pushing it to the StackView
            doEarlyInit()

            // The boot screen covers the time that the first view needs to load
            if (isGuiLaunch) {
                bootScreen.start()
            }
            else {
                push(initialView)
            }
        }

        onCurrentItemChanged: {
            // Ensure focus travels to the next view when going back
            if (currentItem) {
                currentItem.forceActiveFocus()
            }
        }

        Keys.onEscapePressed: {
            if (!toolBar.visible || stackView.busy) {
                return
            }

            if (currentItem && currentItem.handleBack && currentItem.handleBack()) {
                return
            }

            if (depth > 1) {
                goBack()
            }
            else {
                Qt.quit()
            }
        }

        Keys.onBackPressed: {
            if (!toolBar.visible || stackView.busy) {
                return
            }

            if (currentItem && currentItem.handleBack && currentItem.handleBack()) {
                return
            }

            if (depth > 1) {
                goBack()
            }
            else {
                Qt.quit()
            }
        }

        Keys.onMenuPressed: {
            window.openSettings()
        }

        // This is a keypress we've reserved for letting the
        // SdlGamepadKeyNavigation object tell us to show settings
        // when Menu is consumed by a focused control.
        Keys.onHangupPressed: {
            window.openSettings()
        }

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_S && event.modifiers === Qt.NoModifier) {
                event.accepted = true
                window.openSettings()
            }
        }
    }

    // This timer keeps us polling for 5 minutes of inactivity
    // to allow the user to work with Moonlight on a second display
    // while dealing with configuration issues. This will ensure
    // machines come online even if the input focus isn't on Moonlight.
    Timer {
        id: inactivityTimer
        interval: 5 * 60000
        onTriggered: {
            if (!active && pollingActive) {
                ComputerManager.stopPollingAsync()
                pollingActive = false
            }
        }
    }

    onVisibleChanged: {
        // Polling is only managed from the window for a normal GUI launch;
        // CLI commands (stream/quit/pair) manage it via the ComputerSeeker.
        if (isGuiLaunch) {
            // When we become invisible while streaming is going on,
            // stop polling immediately.
            if (!visible) {
                inactivityTimer.stop()

                if (pollingActive) {
                    ComputerManager.stopPollingAsync()
                    pollingActive = false
                }
            }
            else if (active) {
                // When we become visible and active again, start polling
                inactivityTimer.stop()

                // Restart polling if it was stopped
                if (!pollingActive) {
                    ComputerManager.startPolling()
                    pollingActive = true
                }
            }
        }

        // Poll for gamepad input only when the window is in focus
        SdlGamepadKeyNavigation.notifyWindowFocus(visible && active)
    }

    onActiveChanged: {
        // Polling is only managed from the window for a normal GUI launch;
        // CLI commands (stream/quit/pair) manage it via the ComputerSeeker.
        if (isGuiLaunch) {
            if (active) {
                // Stop the inactivity timer
                inactivityTimer.stop()

                // Restart polling if it was stopped
                if (!pollingActive) {
                    ComputerManager.startPolling()
                    pollingActive = true
                }
            }
            else {
                // Start the inactivity timer to stop polling
                // if focus does not return within a few minutes.
                inactivityTimer.restart()
            }
        }

        // Poll for gamepad input only when the window is in focus
        SdlGamepadKeyNavigation.notifyWindowFocus(visible && active)
    }

    function navigateTo(url, objectType)
    {
        if (stackView.busy) {
            return
        }

        var existingItem = stackView.find(function(item, index) {
            return item instanceof objectType
        })

        if (existingItem !== null) {
            // Pop to the existing item
            stackView.pop(existingItem)
        }
        else {
            // Create a new item. It has to be invisible until the transition starts,
            // or it would flash up for a moment.
            stackView.push(url, {"opacity": 0})
        }
    }

    // Views hide this while they are starting or ending a stream
    QtObject {
        id: toolBar
        property bool visible: true
    }

    Header {
        id: header

        property string updateUrl
        readonly property Item view: stackView.currentItem

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 56 * Theme.u
        anchors.rightMargin: 56 * Theme.u
        anchors.topMargin: 28 * Theme.u

        // Keep the name while another view covers the shelf, so it's there when coming back
        pcName: {
            var shelf = !view ? null : stackView.find(function(item) { return item instanceof AppView })
            return shelf && shelf.pc ? shelf.pc.name : ""
        }
        panelOpen: pcPanel.visible
        enabled: toolBar.visible && isGuiLaunch && !!view && !(view instanceof SettingsView)
        opacity: enabled ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms.topBar; easing.bezierCurve: Motion.curve.topBar } }

        onPcClicked: pcPanel.openList()
        onSettingsClicked: window.openSettings()
        onUpdateClicked: {
            if (SystemProperties.hasBrowser) {
                Qt.openUrlExternally(updateUrl)
            }
        }

        function updateAvailable(version, url)
        {
            updateText = qsTr("Update to %1").arg(version)
            updateUrl = url
        }

        Component.onCompleted: {
            AutoUpdateChecker.onUpdateAvailable.connect(updateAvailable)
            AutoUpdateChecker.start()
        }
    }

    Shortcut {
        enabled: header.enabled
        sequences: [StandardKey.New]
        onActivated: pcPanel.openAdd()
    }

    Shortcut {
        enabled: SystemProperties.hasBrowser && toolBar.visible
        sequences: [StandardKey.HelpContents]
        // TODO need to make sure browser is brought to foreground.
        onActivated: Qt.openUrlExternally("https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide");
    }

    Shortcut {
        enabled: header.enabled
        sequence: "Ctrl+,"
        onActivated: window.openSettings()
    }

    // Show the buttons of whatever is used to navigate
    Timer {
        interval: 1500
        repeat: true
        triggeredOnStart: true
        running: toolBar.visible && window.active && !!stackView.currentItem
        onTriggered: Theme.gamepad = SdlGamepadKeyNavigation.getConnectedGamepads() > 0
    }

    PcRegistry {
        id: pcRegistry
    }

    PcActions {
        id: pcActions
        registry: pcRegistry
    }

    PcPanel {
        id: pcPanel
        parent: window.contentItem
        registry: pcRegistry
        actions: pcActions
        currentUuid: stackView.currentItem instanceof AppView ? stackView.currentItem.computerUuid : ""
    }

    // Panel for tuning the animations, on Ctrl+Shift+M
    MotionLab {}

    // Covers everything while the window switches between the UI and a stream
    Rectangle {
        id: curtain

        property bool closed: false

        anchors.fill: parent
        z: 10
        color: "black"
        opacity: closed ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: curtain.closed ? Motion.ms.curtainIn : Motion.ms.curtainOut; easing.bezierCurve: curtain.closed ? Motion.curve.curtainIn : Motion.curve.curtainOut } }
    }

    // The logo fades in and out while the app starts
    Rectangle {
        id: bootScreen
        anchors.fill: parent
        color: Theme.background
        visible: false

        function start() {
            visible = true
            bootAnimation.start()
        }

        Icon {
            id: bootLogo
            anchors.centerIn: parent
            name: "moon"
            size: 86 * Theme.u
            opacity: 0
        }

        MouseArea {
            anchors.fill: parent
        }

        SequentialAnimation {
            id: bootAnimation
            NumberAnimation { target: bootLogo; property: "opacity"; to: 1; duration: Motion.ms.logoIn; easing.bezierCurve: Motion.curve.logoIn }
            PauseAnimation { duration: Motion.ms.logoHold }
            NumberAnimation { target: bootLogo; property: "opacity"; to: 0; duration: Motion.ms.logoOut; easing.bezierCurve: Motion.curve.logoOut }
            ScriptAction { script: stackView.push(initialView) }
            NumberAnimation { target: bootScreen; property: "opacity"; to: 0; duration: Motion.ms.bootOut; easing.bezierCurve: Motion.curve.bootOut }
            PropertyAction { target: bootScreen; property: "visible"; value: false }
        }
    }

    ErrorMessageDialog {
        id: noHwDecoderDialog
        text: qsTr("No functioning hardware accelerated video decoder was detected by Moonlight. " +
                   "Your streaming performance may be severely degraded in this configuration.")
        helpText: qsTr("Click the Help button for more information on solving this problem.")
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Fixing-Hardware-Decoding-Problems"
    }

    NavigableMessageDialog {
        id: wow64Dialog
        standardButtons: Dialog.Ok | Dialog.Cancel
        text: qsTr("This version of Moonlight isn't optimized for your PC. Please download the '%1' version of Moonlight for the best streaming performance.").arg(SystemProperties.friendlyNativeArchName)
        onAccepted: {
            Qt.openUrlExternally("https://github.com/moonlight-stream/moonlight-qt/releases");
        }
    }

    ErrorMessageDialog {
        id: unmappedGamepadDialog
        property string unmappedGamepads : ""
        text: qsTr("Moonlight detected gamepads without a mapping:") + "\n" + unmappedGamepads
        helpTextSeparator: "\n\n"
        helpText: qsTr("Click the Help button for information on how to map your gamepads.")
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Gamepad-Mapping"
    }

    // HACK: This belongs in StreamSegue but keeping a dialog around after the parent
    // dies can trigger bugs in Qt 5.12 that cause the app to crash. For now, we will
    // host this dialog in a QML component that is never destroyed.
    //
    // To repro: Start a stream, cut the network connection to trigger the "Connection
    // terminated" dialog, wait until the app grid times out back to the PC grid, then
    // try to dismiss the dialog.
    ErrorMessageDialog {
        id: streamSegueErrorDialog

        property bool quitAfter: false

        onClosed: {
            if (quitAfter) {
                Qt.quit()
            }

            // StreamSegue assumes its dialog will be re-created each time we
            // start streaming, so fake it by wiping out the text each time.
            text = ""
        }
    }
}
