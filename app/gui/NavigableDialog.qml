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
        Behavior on opacity { NumberAnimation { duration: Motion.ms.dialogShade; easing.bezierCurve: Motion.curve.dialogShade } }
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.ms.dialogFadeIn; easing.bezierCurve: Motion.curve.dialogFadeIn }
        NumberAnimation { property: "scale"; from: Motion.popupScale(Motion.style.dialogs, 0.94); to: 1; duration: Motion.ms.dialogIn; easing.bezierCurve: Motion.curve.dialogIn }
    }

    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: Motion.ms.dialogFadeOut; easing.bezierCurve: Motion.curve.dialogFadeOut }
        NumberAnimation { property: "scale"; to: Motion.popupScale(Motion.style.dialogs, 0.96); duration: Motion.ms.dialogOut; easing.bezierCurve: Motion.curve.dialogOut }
    }

    onClosed: {
        // We must force focus back to the last item. If we don't,
        // gamepad and keyboard navigation will break after a
        // dialog appears.
        stackView.forceActiveFocus()
    }
}
