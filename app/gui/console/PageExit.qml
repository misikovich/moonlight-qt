import QtQuick 2.9
import "."

// A page that leaves the StackView. PageEnter puts it back in place when it returns.
Transition {
    id: exit
    property int direction: 1

    ParallelAnimation {
        NumberAnimation { property: "opacity"; to: 0; duration: Motion.ms.pageOut; easing.bezierCurve: Motion.curve.pageOut }
        NumberAnimation {
            property: "x"
            to: Motion.style.pages === "slide" ? -90 * Theme.u * exit.direction : 0
            duration: Motion.ms.pageOut
            easing.bezierCurve: Motion.curve.pageOut
        }
        NumberAnimation {
            property: "scale"
            to: Motion.style.pages === "zoom" ? 1 + 0.07 * exit.direction : 1
            duration: Motion.ms.pageOut
            easing.bezierCurve: Motion.curve.pageOut
        }
    }
}
