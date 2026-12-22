import QtQuick 2.0
import QtQuick.Controls 2.2

import ComputerManager 1.0
import Session 1.0

import "console"

Item {
    property string appName
    property var quitRunningAppFn
    property Session nextSession : null
    property string nextAppName : ""
    property string nextArt : ""

    property string stageText : qsTr("Quitting %1...").arg(appName)

    function quitAppCompleted(error)
    {
        // Display a failed dialog if we got an error, and wait for it to close before popping
        if (error !== undefined) {
            nextSession = null
            stageView.running = false
            errorDialog.text = error
            errorDialog.open()
            console.error(error)
            return
        }

        // If we're supposed to launch another game after this, do so now
        if (nextSession !== null) {
            var sessionToStart = nextSession
            nextSession = null
            stackView.replace("qrc:/gui/StreamSegue.qml", {"opacity": 0, "appName": nextAppName, "art": nextArt, "session": sessionToStart})
        }
        else {
            // Exit this view
            stackView.pop()
        }
    }

    StackView.onActivating: {
        // Hide the toolbar before we start loading
        toolBar.visible = false
        backdrop.show("", false)
    }

    StackView.onActivated: {
        toolBar.visible = false

        // Connect the quit completion signal
        ComputerManager.quitAppCompleted.connect(quitAppCompleted)

        // Start the quit operation if requested
        if (quitRunningAppFn) {
            quitRunningAppFn()
        }
    }

    StackView.onDeactivating: {
        // Show the toolbar again
        toolBar.visible = true

        // Disconnect the signal
        ComputerManager.quitAppCompleted.disconnect(quitAppCompleted)
    }

    StageView {
        id: stageView
        anchors.fill: parent
        title: appName
        text: stageText
        busy: false
    }

    ErrorMessageDialog {
        id: errorDialog
        onClosed: {
            stackView.pop()
        }
    }
}
