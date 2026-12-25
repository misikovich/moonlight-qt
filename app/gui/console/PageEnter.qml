import QtQuick 2.9
import "."

// A page that appears in the StackView. Direction is 1 when going forward and -1 when going back.
Transition {
    id: enter
    property int direction: 1

    SequentialAnimation {
        PropertyAction { property: "opacity"; value: 0 }
        PauseAnimation { duration: Motion.ms.pageDelay }
        ParallelAnimation {
            NumberAnimation { property: "opacity"; to: 1; duration: Motion.ms.pageIn; easing.bezierCurve: Motion.curve.pageIn }
            NumberAnimation {
                property: "x"
                from: Motion.style.pages === "slide" ? 90 * Theme.u * enter.direction : 0
                to: 0
                duration: Motion.ms.pageIn
                easing.bezierCurve: Motion.curve.pageIn
            }
            NumberAnimation {
                property: "scale"
                from: Motion.style.pages === "zoom" ? 1 - 0.07 * enter.direction : 1
                to: 1
                duration: Motion.ms.pageIn
                easing.bezierCurve: Motion.curve.pageIn
            }
        }
    }
}
