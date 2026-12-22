import QtQuick 2.9
import "."

Rectangle {
    property alias text: label.text

    width: Math.max(height, label.width + 13 * Theme.u)
    height: 21 * Theme.u
    radius: 6 * Theme.u
    color: "transparent"
    border.color: Theme.textDim
    border.width: Math.max(1, 1.5 * Theme.u)

    Txt {
        id: label
        anchors.centerIn: parent
        size: 11.5
        font.bold: true
        color: Theme.textDim
    }
}
