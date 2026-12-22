import QtQuick 2.9
import "."

// Shows a value, or opens something
SettingRow {
    id: row

    property string value
    property bool link: false

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 22 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10 * Theme.u

        Txt {
            text: row.value
            color: Theme.textSoft
            anchors.verticalCenter: parent.verticalCenter
        }
        Icon {
            visible: row.link
            name: "chevron_right"
            size: 16 * Theme.u
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
