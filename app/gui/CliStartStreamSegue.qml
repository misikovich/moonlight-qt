import QtQuick 2.0
import QtQuick.Controls 2.2

import ComputerManager 1.0

import "console"

Item {
    function onSearchingComputer() {
        stageView.text = qsTr("Establishing connection to PC...")
    }

    function onSearchingApp() {
        stageView.text = qsTr("Loading app list...")
    }

    function onSessionCreated(appName, session) {
        stackView.push("qrc:/gui/StreamSegue.qml", {
            "opacity": 0,
            "appName": appName,
            "session": session,
            "quitAfter": true
        })
    }

    function onLaunchFailed(message) {
        errorDialog.text = message
        errorDialog.open()
        console.error(message)
    }

    function onAppQuitRequired(appName) {
        quitAppDialog.appName = appName
        quitAppDialog.open()
    }

    StackView.onActivated: {
        toolBar.visible = false

        if (!launcher.isExecuted()) {
            launcher.searchingComputer.connect(onSearchingComputer)
            launcher.searchingApp.connect(onSearchingApp)
            launcher.sessionCreated.connect(onSessionCreated)
            launcher.failed.connect(onLaunchFailed)
            launcher.appQuitRequired.connect(onAppQuitRequired)
            launcher.execute(ComputerManager)
        }
    }

    StageView {
        id: stageView
        anchors.fill: parent
        title: "Moonlight"
        busy: false
    }

    ErrorMessageDialog {
        id: errorDialog

        onClosed: {
            Qt.quit();
        }
    }

    NavigableMessageDialog {
        id: quitAppDialog
        text:qsTr("Are you sure you want to quit %1? Any unsaved progress will be lost.").arg(appName)
        standardButtons: Dialog.Yes | Dialog.No
        property string appName : ""

        function quitApp() {
            stageView.text = qsTranslate("QuitSegue", "Quitting %1...").arg(appName)
            launcher.quitRunningApp()
        }

        onAccepted: quitApp()
        onRejected: Qt.quit()
    }
}
