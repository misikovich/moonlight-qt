import QtQuick 2.0
import QtQuick.Controls 2.5
import QtQuick.Layouts 1.2

import "console"

NavigableDialog {
    id: dialog

    property alias text: dialogLabel.dialogText
    property alias showSpinner: dialogSpinner.visible
    property alias imageSrc: dialogImage.source

    property string helpText
    property string helpUrl : "https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting"
    property string helpTextSeparator : " "

    onOpened: {
        // Force keyboard focus on the label so keyboard navigation works
        if (dialogButtonBox.count > 0) {
            dialogButtonBox.itemAt(dialogButtonBox.count - 1).forceActiveFocus(Qt.TabFocus)
        }
    }

    RowLayout {
        spacing: 16 * Theme.u

        BusyIndicator {
            id: dialogSpinner
            visible: false
            running: visible
        }

        Image {
            id: dialogImage
            source: (standardButtons & Dialog.Yes) ?
                        "qrc:/res/baseline-help_outline-24px.svg" :
                        "qrc:/res/baseline-error_outline-24px.svg"
            sourceSize {
                // The icon should be square so use the height as the width too
                width: 44 * Theme.u
                height: 44 * Theme.u
            }
            visible: !showSpinner
        }

        Label {
            property string dialogText

            id: dialogLabel
            text: dialogText + ((helpText && (standardButtons & Dialog.Help)) ? (helpTextSeparator + helpText) : "")
            wrapMode: Text.Wrap
            elide: Label.ElideRight

            // Cap the width so the dialog doesn't grow horizontally forever. This
            // will cause word wrap to kick in.
            Layout.maximumWidth: 480 * Theme.u
            Layout.maximumHeight: 440 * Theme.u
        }
    }

    footer: DialogButtonBox {
        id: dialogButtonBox
        standardButtons: dialog.standardButtons
        alignment: Qt.AlignRight
        spacing: 10 * Theme.u
        leftPadding: 26 * Theme.u
        rightPadding: 26 * Theme.u
        topPadding: 4 * Theme.u
        bottomPadding: 24 * Theme.u
        implicitHeight: 72 * Theme.u
        background: null

        delegate: Button {
            id: dialogButton
            flat: true
            topInset: 0
            bottomInset: 0
            implicitHeight: 44 * Theme.u
            leftPadding: 22 * Theme.u
            rightPadding: 22 * Theme.u

            background: Rectangle {
                radius: 14 * Theme.u
                color: dialogButton.activeFocus ? "#ffffff" : dialogButton.hovered ? Theme.fillStrongHover : Theme.fillStrong
                Behavior on color { ColorAnimation { duration: Motion.ms.dialogButton; easing.bezierCurve: Motion.curve.dialogButton } }
            }
            contentItem: Text {
                text: dialogButton.text
                font.family: dialogButton.font.family
                font.pixelSize: Math.round(15 * Theme.u)
                font.weight: Font.DemiBold
                color: dialogButton.activeFocus ? Theme.textDark : Theme.text
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocus)
            Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus(Qt.TabFocus)
        }

        onHelpRequested: {
            Qt.openUrlExternally(helpUrl)
            close()
        }
    }
}
