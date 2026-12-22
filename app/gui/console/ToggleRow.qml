import QtQuick 2.9
import "."

// A setting that is on or off
SettingRow {
    id: row

    property bool checked
    signal toggled(bool on)

    labelRoom: width - 116 * Theme.u
    onActivated: toggled(!checked)

    Toggle {
        anchors.right: parent.right
        anchors.rightMargin: 22 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        checked: row.checked
        pressed: row.pressed
    }
}
