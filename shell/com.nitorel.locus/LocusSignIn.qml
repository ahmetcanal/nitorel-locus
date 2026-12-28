import QtQuick
import QtQuick.Layouts

// Covers a page's body while no Nitorel account is connected.
Rectangle {
    id: cover
    required property LocusTheme theme

    signal signInRequested()
    signal backRequested()

    // Opaque: the page below cannot be used until the session is back.
    color: Qt.rgba(theme.background.r, theme.background.g, theme.background.b, 1)

    MouseArea { anchors.fill: parent }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(380, parent.width - 48)
        spacing: 10

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Sign in to Nitorel"
            color: cover.theme.foreground
            font.family: cover.theme.displayFamily
            font.weight: Font.Medium
            font.pixelSize: 25
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Dump, Marks, Habit, Day and search then work here without opening the app. Your browser opens once to confirm. Drafts are kept."
            color: cover.theme.muted
            font.pixelSize: 14
            lineHeight: 1.25
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 10
            spacing: 8
            LocusButton {
                theme: cover.theme
                text: "Back"
                onClicked: cover.backRequested()
            }
            LocusButton {
                theme: cover.theme
                variant: "primary"
                text: "Sign in"
                onClicked: cover.signInRequested()
            }
        }
    }
}
