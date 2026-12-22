import QtQuick 2.9
import "."

// Text sized in design units
Text {
    property real size: 16

    font.pixelSize: Math.max(9, Math.round(size * Theme.u))
    font.family: Qt.application.font.family
    color: Theme.text
    textFormat: Text.PlainText
}
