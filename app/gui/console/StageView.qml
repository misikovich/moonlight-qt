import QtQuick 2.9
import "."

// Shown while something is starting or ending
Item {
    id: stage

    property string title
    property string text
    property string glow             // Artwork that sets the color of the glow
    property bool busy: true         // Shows the loading bar
    property bool running: true      // The loading bar fades in when this is set
    property bool quiet: false       // Shows the text only if this takes long, and skips short stages
    property bool completed: false

    Image {
        anchors.horizontalCenter: parent.horizontalCenter
        y: -height * 0.24
        width: parent.width * 0.92
        height: parent.height * 1.2
        source: stage.glow ? Theme.art("glow", stage.glow) : "image://console/glow/26387e"
        opacity: status === Image.Ready ? 0.75 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms.loadingGlow; easing.bezierCurve: Motion.curve.loadingGlow } }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.44 - 27 * Theme.u
        width: parent.width - 112 * Theme.u

        Txt {
            width: parent.width
            text: stage.title
            size: 42
            font.bold: true
            font.letterSpacing: -0.6 * Theme.u
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Item { width: 1; height: 28 * Theme.u }

        // A highlight travels back and forth, since nobody knows how long it takes
        Rectangle {
            id: bar
            visible: stage.busy
            anchors.horizontalCenter: parent.horizontalCenter
            width: 220 * Theme.u
            height: 6 * Theme.u
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.16)
            opacity: stage.running ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms.loadingFade; easing.bezierCurve: Motion.curve.loadingFade } }

            Rectangle {
                id: highlight
                property real position: 0

                x: position * (bar.width - width)
                width: 76 * Theme.u
                height: parent.height
                radius: height / 2
                color: "#ffffff"

                SequentialAnimation on position {
                    running: stage.busy && stage.running && stage.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 1; duration: Motion.ms.loadingBar; easing.bezierCurve: Motion.curve.loadingBar }
                    NumberAnimation { to: 0; duration: Motion.ms.loadingBar; easing.bezierCurve: Motion.curve.loadingBar }
                }
            }
        }

        Item { width: 1; height: (stage.busy ? 22 : 0) * Theme.u }

        // The old text fades out before the new one fades in
        Txt {
            id: stageText
            width: parent.width
            size: 15
            color: Theme.textSoft
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }

    Component.onCompleted: {
        completed = true
        if (!quiet) {
            stageText.text = text
        }
    }

    onRunningChanged: {
        if (completed && running && quiet && !stageText.text) {
            textTimer.start()
        }
    }

    onQuietChanged: {
        if (completed && !quiet) {
            textTimer.stop()
            swapText.restart()
        }
    }

    onTextChanged: {
        if (!completed) {
            return
        }
        if (quiet) {
            // Until the first text is due, the timer keeps counting the whole wait
            if (stageText.text) {
                textTimer.restart()
            }
        }
        else if (!stageText.text) {
            stageText.text = text
        }
        else {
            swapText.restart()
        }
    }

    Timer {
        id: textTimer
        interval: stageText.text ? Motion.ms.loadingTextHold : Motion.ms.loadingTextDelay
        onTriggered: {
            if (stageText.text !== stage.text) {
                swapText.restart()
            }
        }
    }

    SequentialAnimation {
        id: swapText
        NumberAnimation { target: stageText; property: "opacity"; to: 0; duration: Motion.ms.loadingTextOut; easing.bezierCurve: Motion.curve.loadingTextOut }
        ScriptAction { script: stageText.text = stage.text }
        NumberAnimation { target: stageText; property: "opacity"; to: 1; duration: Motion.ms.loadingTextIn; easing.bezierCurve: Motion.curve.loadingTextIn }
    }
}
