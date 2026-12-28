import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: dialog
    required property LocusTheme theme
    property string acceptText: "OK"
    property string message: ""

    anchors.centerIn: parent
    modal: true
    padding: 22
    topPadding: 8

    palette.windowText: theme.foreground
    palette.text: theme.foreground
    palette.highlight: theme.accent
    palette.highlightedText: theme.accentForeground

    // The text takes its width from the dialog, not from the content item:
    // wrapping against the latter feeds back into the dialog's own height.
    contentItem: Item {
        implicitHeight: body.implicitHeight
        Text {
            id: body
            width: Math.max(0, dialog.width - 44)
            text: dialog.message
            color: dialog.theme.muted
            font.pixelSize: 14
            lineHeight: 1.2
            wrapMode: Text.WordWrap
        }
    }

    background: Rectangle {
        radius: 20
        color: dialog.theme.surface
        border.width: 1
        border.color: dialog.theme.outline
    }
    header: Text {
        leftPadding: 22
        rightPadding: 22
        topPadding: 20
        text: dialog.title
        color: dialog.theme.foreground
        font.family: dialog.theme.displayFamily
        font.weight: Font.Medium
        font.pixelSize: 19
        elide: Text.ElideRight
    }
    footer: RowLayout {
        spacing: 8
        Item { Layout.fillWidth: true }
        LocusButton {
            theme: dialog.theme
            text: "Cancel"
            Layout.bottomMargin: 18
            onClicked: dialog.reject()
        }
        LocusButton {
            theme: dialog.theme
            variant: "primary"
            text: dialog.acceptText
            Layout.bottomMargin: 18
            Layout.rightMargin: 22
            onClicked: dialog.accept()
        }
    }
}
