import QtQuick 2.9
import QtQuick.Controls 2.5
import "."
import ".."

// Opens and closes the motion panel, which isn't loaded before it is needed
Item {
    Shortcut {
        // Also works while a popup is open
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Shift+D"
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
