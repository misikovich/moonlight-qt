import QtQuick 2.0
import QtQuick.Controls 2.5

import "console"

Dialog {
    modal: true
    anchors.centerIn: Overlay.overlay
    padding: 26 * Theme.u
    font.pixelSize: Math.round(16 * Theme.u)

    background: Rectangle {
        color: Theme.sheet
        radius: 24 * Theme.u
        border.color: Qt.rgba(1, 1, 1, 0.07)
    }

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.66)
        Behavior on opacity { NumberAnimation { duration: 220 } }
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 }
        NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 360; easing.type: Easing.OutQuart }
    }

    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 140 }
        NumberAnimation { property: "scale"; to: 0.96; duration: 140 }
    }

    onClosed: {
        // We must force focus back to the last item. If we don't,
        // gamepad and keyboard navigation will break after a
        // dialog appears.
        stackView.forceActiveFocus()
    }
}
