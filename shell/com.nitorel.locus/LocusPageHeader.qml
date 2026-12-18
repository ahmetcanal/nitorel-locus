import QtQuick
import QtQuick.Layouts

RowLayout {
    id: header
    required property LocusTheme theme
    property string title: ""
    property string subtitle: ""
    property url iconSource: ""
    spacing: 12
    Layout.fillWidth: true
    Layout.preferredHeight: 48

    Image {
        source: header.iconSource
        visible: source.toString().length > 0
        Layout.preferredWidth: 38
        Layout.preferredHeight: 38
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        Text {
            Layout.fillWidth: true
            text: header.title
            font.pixelSize: 23
            font.weight: Font.DemiBold
            color: header.theme.foreground
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: header.subtitle
            color: header.theme.muted
            font.pixelSize: 12
            elide: Text.ElideRight
        }
    }
}
