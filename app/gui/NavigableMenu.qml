import QtQuick 2.0
import QtQuick.Controls 2.2

import "console"

Menu {
    property var initiator

    margins: 16 * Theme.u
    padding: 6 * Theme.u
    font.pixelSize: Math.round(16 * Theme.u)
    background: Rectangle {
        implicitWidth: 270 * Theme.u
        color: Theme.sheet
        radius: 18 * Theme.u
        border.color: Qt.rgba(1, 1, 1, 0.09)
    }

    onOpened: {
        // If the initiating object currently has keyboard focus,
        // give focus to the first visible and enabled menu item
        if (initiator.focus) {
            for (var i = 0; i < count; i++) {
                var item = itemAt(i)
                if (item.visible && item.enabled) {
                    item.forceActiveFocus(Qt.TabFocusReason)
                    break
                }
            }
        }
    }
}
