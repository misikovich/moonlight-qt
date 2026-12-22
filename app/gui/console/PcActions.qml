import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

import "."
import ".."

// What you can do with a PC besides opening it: the options menu and its dialogs.
// These texts are translated as part of PcView.
Item {
    id: actions

    property PcRegistry registry

    // Opens the menu below an item
    function openMenu(uuid, item) {
        menu.pc = registry.find(uuid)
        if (!menu.pc) {
            return
        }
        menu.initiator = item
        menu.parent = item
        menu.x = (item.width - menu.width) / 2
        menu.y = item.height + 8 * Theme.u
        menu.open()
    }

    function showError(text, helpText) {
        errorDialog.text = text
        errorDialog.helpText = helpText || ""
        errorDialog.open()
    }

    function remove(uuid) {
        var pc = registry.find(uuid)
        if (pc) {
            deletePcDialog.pcUuid = uuid
            deletePcDialog.pcName = pc.name
            deletePcDialog.open()
        }
    }

    Component.onCompleted: {
        registry.model.connectionTestCompleted.connect(testConnectionDialog.connectionTestComplete)
    }

    NavigableMenu {
        id: menu
        property var pc: null

        MenuItem {
            text: menu.pc ? qsTranslate("PcView", "PC Status: %1").arg(menu.pc.online ? qsTranslate("PcView", "Online") : qsTranslate("PcView", "Offline")) : ""
            enabled: false
        }
        NavigableMenuItem {
            text: qsTranslate("PcView", "View All Apps")
            visible: !!menu.pc && menu.pc.online && menu.pc.paired
            onTriggered: window.openPc(menu.pc.uuid, true)
        }
        NavigableMenuItem {
            text: qsTranslate("PcView", "Wake PC")
            visible: !!menu.pc && !menu.pc.online && menu.pc.wakeable
            onTriggered: registry.model.wakeComputer(registry.row(menu.pc.uuid))
        }
        NavigableMenuItem {
            text: qsTranslate("PcView", "Test Network")
            onTriggered: {
                registry.model.testConnectionForComputer(registry.row(menu.pc.uuid))
                testConnectionDialog.open()
            }
        }
        NavigableMenuItem {
            text: qsTranslate("PcView", "Rename PC")
            onTriggered: {
                renamePcDialog.pcUuid = menu.pc.uuid
                renamePcDialog.originalName = menu.pc.name
                renamePcDialog.open()
            }
        }
        NavigableMenuItem {
            text: qsTranslate("PcView", "Delete PC")
            onTriggered: actions.remove(menu.pc.uuid)
        }
        NavigableMenuItem {
            text: qsTranslate("PcView", "View Details")
            onTriggered: {
                detailsDialog.text = menu.pc.details
                detailsDialog.open()
            }
        }
    }

    ErrorMessageDialog {
        id: errorDialog

        // Using Setup-Guide here instead of Troubleshooting because it's likely that users
        // will arrive here by forgetting to enable GameStream or not forwarding ports.
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide"
    }

    NavigableMessageDialog {
        id: deletePcDialog
        property string pcUuid
        property string pcName
        text: qsTranslate("PcView", "Are you sure you want to remove '%1'?").arg(pcName)
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: registry.model.deleteComputer(pcUuid)
    }

    NavigableMessageDialog {
        id: testConnectionDialog
        closePolicy: Popup.CloseOnEscape
        standardButtons: Dialog.Ok

        onAboutToShow: {
            text = qsTranslate("PcView", "Moonlight is testing your network connection to determine if any required ports are blocked.") + "\n\n" + qsTranslate("PcView", "This may take a few seconds…")
            showSpinner = true
        }

        function connectionTestComplete(result, blockedPorts)
        {
            if (result === -1) {
                text = qsTranslate("PcView", "The network test could not be performed because none of Moonlight's connection testing servers were reachable from this PC. Check your Internet connection or try again later.")
                imageSrc = "qrc:/res/baseline-warning-24px.svg"
            }
            else if (result === 0) {
                text = qsTranslate("PcView", "This network does not appear to be blocking Moonlight. If you still have trouble connecting, check your PC's firewall settings.") + "\n\n" + qsTranslate("PcView", "If you are trying to stream over the Internet, install the Moonlight Internet Hosting Tool on your gaming PC and run the included Internet Streaming Tester to check your gaming PC's Internet connection.")
                imageSrc = "qrc:/res/baseline-check_circle_outline-24px.svg"
            }
            else {
                text = qsTranslate("PcView", "Your PC's current network connection seems to be blocking Moonlight. Streaming over the Internet may not work while connected to this network.") + "\n\n" + qsTranslate("PcView", "The following network ports were blocked:") + "\n"
                text += blockedPorts
                imageSrc = "qrc:/res/baseline-error_outline-24px.svg"
            }

            // Stop showing the spinner and show the image instead
            showSpinner = false
        }
    }

    NavigableDialog {
        id: renamePcDialog
        property string originalName
        property string pcUuid

        standardButtons: Dialog.Ok | Dialog.Cancel

        onOpened: {
            // Force keyboard focus on the textbox so keyboard navigation works
            editText.forceActiveFocus()
        }

        onClosed: editText.clear()

        onAccepted: {
            if (editText.text) {
                registry.model.renameComputer(pcUuid, editText.text)
            }
        }

        ColumnLayout {
            Label {
                text: qsTranslate("PcView", "Enter the new name for this PC:")
                font.bold: true
            }

            TextField {
                id: editText
                placeholderText: renamePcDialog.originalName
                Layout.fillWidth: true
                Layout.minimumWidth: 320
                focus: true
                Keys.onReturnPressed: renamePcDialog.accept()
                Keys.onEnterPressed: renamePcDialog.accept()
            }
        }
    }

    NavigableMessageDialog {
        id: detailsDialog
        imageSrc: "qrc:/res/baseline-help_outline-24px.svg"
        standardButtons: Dialog.Ok
    }
}
