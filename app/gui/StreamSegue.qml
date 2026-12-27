import QtQuick 2.0
import QtQuick.Controls 2.2
import QtQuick.Window 2.2

import SdlGamepadKeyNavigation 1.0
import Session 1.0
import SystemProperties 1.0

import "console"

Item {
    id: streamSegue

    property Session session
    property string appName
    property string art
    property string stageText : isResume ? qsTr("Resuming %1...").arg(appName) :
                                           qsTr("Starting %1...").arg(appName)
    property bool isResume : false
    property bool quitAfter : false

    // The Quick Menu reconnects through this view as well
    property bool leaving: false

    function stageStarting(stage)
    {
        stageText = qsTr("Starting %1...").arg(stage)
    }

    function stageFailed(stage, errorCode, failingPorts)
    {
        // Display the error dialog after Session::exec() returns
        streamSegueErrorDialog.text = qsTr("Starting %1 failed: Error %2").arg(stage).arg(errorCode)

        if (failingPorts) {
            streamSegueErrorDialog.text += "\n\n" + qsTr("Check your firewall and port forwarding rules for port(s): %1").arg(failingPorts)
        }
    }

    function connectionStarted()
    {
        // Session::exec() waits for this and then hides the window
        curtain.closed = true
    }

    function streamClosing()
    {
        // Show the window again below the stream, unless we are about to exit
        if (!quitAfter) {
            window.visible = true
        }
    }

    function displayLaunchError(text)
    {
        // Display the error dialog after Session::exec() returns
        streamSegueErrorDialog.text = text
        console.error(text)
    }

    function quitStarting()
    {
        // Reuse this segue view so we stay alive until sessionFinished() fires
        stageText = qsTranslate("QuitSegue", "Quitting %1...").arg(appName)
        leaving = true
        hintText.visible = false

        // Show the Qt window again to show quit status
        window.visible = true
        curtain.closed = false
    }

    function sessionFinished(portTestResult)
    {
        // Don't show the connection progress again while we fade back
        if (curtain.closed) {
            stageView.visible = false
            hintText.visible = false
        }

        // Reconnect if new settings were applied from the stream menu
        var nextSession = session.takeRestartSession()
        if (nextSession && !streamSegueErrorDialog.text) {
            // Show the Qt window again while we reconnect
            window.visible = true
            curtain.closed = false

            // The new session waits for this one to be cleaned up in initialize().
            // Pass a URL so the new segue is created in the StackView's context,
            // since ours is destroyed along with this segue.
            stackView.replace(streamSegue, "qrc:/gui/StreamSegue.qml", {
                                  "appName": appName,
                                  "art": art,
                                  "session": nextSession,
                                  "isResume": true,
                                  "quitAfter": quitAfter
                              }, StackView.Immediate)
            return
        }

        if (portTestResult !== 0 && portTestResult !== -1 && streamSegueErrorDialog.text) {
            streamSegueErrorDialog.text += "\n\n" + qsTr("This PC's Internet connection is blocking Moonlight. Streaming over the Internet may not work while connected to this network.")
        }

        // Re-enable GUI gamepad usage now
        SdlGamepadKeyNavigation.enable()

        // Pop the StreamSegue off the stack if this is a GUI-based app launch
        if (!quitAfter) {
            // The curtain already does the transition after a stream
            stackView.pop(curtain.closed ? StackView.Immediate : StackView.PopTransition)
        }

        if (quitAfter && !streamSegueErrorDialog.text) {
            // If this was a CLI launch without errors, exit now
            Qt.quit()
        }
        else {
            // Show the Qt window again after streaming
            window.visible = true
            curtain.closed = false

            // Display any launch errors. We do this after
            // the Qt UI is visible again to prevent losing
            // focus on the dialog which would impact gamepad
            // users.
            if (streamSegueErrorDialog.text) {
                streamSegueErrorDialog.quitAfter = quitAfter
                streamSegueErrorDialog.open()
            }
        }
    }

    StackView.onDeactivating: {
        // Show the toolbar again when popped off the stack
        toolBar.visible = true

        // Re-enable GUI gamepad usage now
        SdlGamepadKeyNavigation.enable()

        // Disconnect signals from the Session object
        if (session) {
            session.stageStarting.disconnect(stageStarting)
            session.stageFailed.disconnect(stageFailed)
            session.connectionStarted.disconnect(connectionStarted)
            session.streamClosing.disconnect(streamClosing)
            session.displayLaunchError.disconnect(displayLaunchError)
            session.quitStarting.disconnect(quitStarting)
            session.sessionFinished.disconnect(sessionFinished)
        }
    }

    // Hide the toolbar while we fade in, so nothing is
    // moving anymore when we start loading
    StackView.onActivating: {
        toolBar.visible = false
        backdrop.show("", false)
    }

    StackView.onActivated: {
        toolBar.visible = false

        // Hook up our signals
        session.stageStarting.connect(stageStarting)
        session.stageFailed.connect(stageFailed)
        session.connectionStarted.connect(connectionStarted)
        session.streamClosing.connect(streamClosing)
        session.displayLaunchError.connect(displayLaunchError)
        session.quitStarting.connect(quitStarting)
        session.sessionFinished.connect(sessionFinished)

        // Ensure the SystemProperties async thread is finished,
        // since it may currently be using the SDL video subsystem
        SystemProperties.waitForAsyncLoad()

        // Kick off the stream
        streamLoader.active = true
    }

    Timer {
        id: startSessionTimer
        onTriggered: {
            // Garbage collect QML stuff before we start streaming,
            // since we'll probably be streaming for a while and we
            // won't be able to GC during the stream.
            gc()

            // Run the streaming session to completion
            session.start()
        }
    }

    Loader {
        id: streamLoader
        active: false
        asynchronous: true

        onLoaded: {
            // Set the hint text. We do this here rather than
            // in the hintText control itself to synchronize
            // with Session.exec() which requires no concurrent
            // gamepad usage.
            var hasGamepads = SdlGamepadKeyNavigation.getConnectedGamepads() > 0
            hintText.text = qsTr("Tip:") + " " + qsTr("Press %1 to open the stream menu").arg(hasGamepads ?
                                                  qsTr("Select+L1+R1+Y") : qsTr("Ctrl+Alt+Shift+O"))

            // Stop GUI gamepad usage now
            SdlGamepadKeyNavigation.disable()

            // Initialize the session and probe for host/client capabilities
            if (!session.initialize(window)) {
                sessionFinished(0);
                return;
            }

            // The loading bar shows up only after session.initialize() has completed
            // to prevent active animations from running during decoder probing,
            // which causes re-entrant event loop livelocks with libdecor-gtk.
            stageView.running = true

            // Don't wait unless we have toasts to display
            startSessionTimer.interval = 0

            if (session.launchWarnings.length > 0) {
                for (var i = 0; i < session.launchWarnings.length; i++) {
                    console.warn(session.launchWarnings[i])
                }
                toasts.show(session.launchWarnings)
                startSessionTimer.interval = toasts.timeout + 500
            }

            // Start the timer to wait for toasts (or start the session immediately)
            startSessionTimer.start()
        }

        sourceComponent: Item {}
    }

    StageView {
        id: stageView
        anchors.fill: parent
        title: appName
        text: stageText
        glow: art
        busy: !leaving
        quiet: !leaving
        running: false
    }

    Toast {
        id: toasts
    }

    Txt {
        id: hintText
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 34 * Theme.u
        anchors.horizontalCenter: parent.horizontalCenter
        size: 14
        color: Theme.textDim
    }
}
