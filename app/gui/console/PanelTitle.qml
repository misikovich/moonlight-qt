import QtQuick 2.9
import "."

// Page title with a back button
Row {
    id: title
    property string text
    signal back()

    x: -8 * Theme.u
    spacing: 8 * Theme.u

    PushButton {
        kind: "ghost"
        icon: "chevron_left"
        implicitHeight: 44 * Theme.u
        radius: 14 * Theme.u
        activeFocusOnTab: false
        onClicked: title.back()
    }

    Txt {
        width: Math.min(implicitWidth, title.parent.width - 52 * Theme.u)
        anchors.verticalCenter: parent.verticalCenter
        text: title.text
        size: 22
        font.bold: true
        elide: Text.ElideRight
    }
}
