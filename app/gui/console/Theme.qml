pragma Singleton
import QtQuick 2.9

// Colors, sizes and motion shared by the console-style UI
QtObject {
    // Size of the window, set by main.qml
    property real windowWidth: 1280
    property real windowHeight: 720

    // Everything is designed for 1280x720 and scales with the window
    readonly property real u: Math.max(0.62, Math.min(4, Math.min(windowWidth / 1280, windowHeight / 720)))

    // Whether hints show gamepad buttons or keyboard keys. Set by main.qml.
    property bool gamepad: false

    readonly property color background: "#04081a"
    readonly property color panel: "#141d3f"
    readonly property color card: "#1a2857"
    readonly property color cardAsleep: "#111a3a"
    // Neutral tones of the PC panel, menus and dialogs
    readonly property color sheet: "#1b1b1d"
    readonly property color sheetTile: "#36363a"
    readonly property color sheetOutline: "#5c5c62"
    readonly property color sheetTextSoft: "#c9c9ce"
    readonly property color sheetTextDim: "#a2a2a9"

    readonly property color outline: "#3b4a7d"
    readonly property color accent: "#3560e6"
    readonly property color toggle: "#4c7dff"
    readonly property color online: "#4ade80"
    readonly property color asleep: "#8b98c4"
    readonly property color danger: "#ff8a8f"

    readonly property color text: "#f5f7ff"
    readonly property color textSoft: "#c9d3f0"
    readonly property color textDim: "#a9b4d6"
    readonly property color textDark: "#0b1020"

    // Translucent fills, from resting to hovered
    readonly property color fill: Qt.rgba(1, 1, 1, 0.055)
    readonly property color fillHover: Qt.rgba(1, 1, 1, 0.11)
    readonly property color fillStrong: Qt.rgba(1, 1, 1, 0.13)
    readonly property color fillStrongHover: Qt.rgba(1, 1, 1, 0.21)

    // Fast start and a long, soft landing
    readonly property var easeOut: [0.22, 1, 0.36, 1, 1, 1]

    readonly property int fast: 160
    readonly property int medium: 320
    readonly property int slow: 520

    function icon(name) {
        return "qrc:/res/console/" + name + ".svg"
    }

    // Source for the art provider, which takes the hexadecimal UTF-8 text of the URL
    function art(kind, url) {
        var bytes = unescape(encodeURIComponent("" + url))
        var hex = ""
        for (var i = 0; i < bytes.length; i++) {
            hex += ("0" + bytes.charCodeAt(i).toString(16)).slice(-2)
        }
        return "image://console/" + kind + "/" + hex
    }
}
