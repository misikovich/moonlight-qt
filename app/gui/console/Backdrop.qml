import QtQuick 2.9

import BackdropGradient 1.0

import "."

// Full-window background. Moves between the plain navy theme and gradients
// in the colors of the artwork, always from what is currently on screen.
Rectangle {
    id: backdrop

    // Shows a soft glow from below, for screens without artwork
    property bool horizon: false

    // Hides the colors behind screens with a lot of text
    property real dim: 0

    color: Theme.background

    // Takes the colors from the artwork, or shows the plain background if it is empty
    function show(url, withHorizon) {
        gradient.art = url
        horizon = withHorizon
    }

    // The glow is square, so stretch it into a wide arc
    Image {
        width: parent.width * 1.6
        height: parent.height * 1.2
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.55
        source: "image://console/glow/1d3f9e"
        opacity: backdrop.horizon ? 0.75 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms.backdropGlow; easing.bezierCurve: Motion.curve.backdropGlow } }
    }

    Item {
        anchors.fill: parent
        opacity: 1 - backdrop.dim
        Behavior on opacity { NumberAnimation { duration: Motion.ms.backdropDim; easing.bezierCurve: Motion.curve.backdropDim } }

        BackdropGradient {
            id: gradient
            anchors.fill: parent
            followTime: Motion.ms.backdropColors
        }
    }
}
