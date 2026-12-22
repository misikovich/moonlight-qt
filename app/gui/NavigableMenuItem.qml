import QtQuick 2.0
import QtQuick.Controls 2.2

import "console"

MenuItem {
    // Ensure focus can't be given to an invisible item
    enabled: visible
    height: visible ? implicitHeight : 0
    focusPolicy: visible ? Qt.TabFocus : Qt.NoFocus

    leftPadding: 16 * Theme.u
    rightPadding: 16 * Theme.u

    contentItem: Txt {
        text: parent.text
        size: 16
        opacity: parent.enabled ? 1 : 0.4
        rightPadding: parent.checkable ? 52 * Theme.u : 0
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    indicator: Toggle {
        x: parent.width - width - 12 * Theme.u
        anchors.verticalCenter: parent.verticalCenter
        visible: parent.checkable
        checked: parent.checked
        opacity: parent.enabled ? 1 : 0.4
        scale: 0.85
    }

    background: Rectangle {
        implicitHeight: 46 * Theme.u
        radius: 12 * Theme.u
        color: parent.highlighted || parent.activeFocus || parent.hovered ? Theme.fillStrong : "transparent"
    }

    onTriggered: {
        // We must close the context menu first or
        // it can steal focus from any dialogs that
        // onTriggered may spawn.
        menu.close()
    }

    Keys.onReturnPressed: {
        triggered()
    }

    Keys.onEnterPressed: {
        triggered()
    }

    Keys.onEscapePressed: {
        menu.close()
    }
}
