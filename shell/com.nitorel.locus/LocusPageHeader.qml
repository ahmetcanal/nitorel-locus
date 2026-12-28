import QtQuick
import QtQuick.Layouts

// Sits on the scene strip drawn by the window, so it uses the strip's ink.
RowLayout {
    id: header
    required property LocusTheme theme
    property string title: ""
    property string subtitle: ""
    property url iconSource: ""
    // Space between the header and the page, clearing the strip's lower edge.
    property int gap: 18
    spacing: 14
    Layout.fillWidth: true
    Layout.preferredHeight: 48
    Layout.bottomMargin: gap

    Image {
        source: header.iconSource
        visible: source.toString().length > 0
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 1
        Text {
            Layout.fillWidth: true
            text: header.title
            font.family: header.theme.displayFamily
            font.weight: Font.Medium
            font.pixelSize: 25
            font.letterSpacing: -0.5
            color: header.theme.heroInk
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: header.subtitle
            color: header.theme.heroMuted
            font.pixelSize: 12
            elide: Text.ElideRight
        }
    }
}
