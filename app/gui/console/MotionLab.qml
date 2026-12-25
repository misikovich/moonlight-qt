import QtQuick 2.9
import QtQuick.Controls 2.5

import MotionStore 1.0

import "."
import ".."

// Opens and closes the motion panel, which isn't loaded before it is needed.
// Only dev builds have it.
Item {
    Shortcut {
        // Also works while a popup is open
        context: Qt.ApplicationShortcut
        // Qt calls the Command key "Ctrl" on macOS and the Control key "Meta". Accept both there.
        sequences: Qt.platform.os === "osx" ? ["Ctrl+Shift+M", "Meta+Shift+M"] : ["Ctrl+Shift+M"]
        enabled: MotionStore.toolsEnabled
        onActivated: loader.active = !loader.active
    }

    Loader {
        id: loader
        active: false
        sourceComponent: MotionPanel {
            sample: sampleDialog
            onCloseRequested: loader.active = false
        }
    }

    // Not in the panel, or it would open above it
    NavigableMessageDialog {
        id: sampleDialog
        standardButtons: Dialog.Ok | Dialog.Cancel
        text: "This is a sample dialog."
    }
}
