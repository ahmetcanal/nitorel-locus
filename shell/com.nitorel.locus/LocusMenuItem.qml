import QtQuick
import QtQuick.Controls

MenuItem {
    id: item
    required property LocusTheme theme

    // Hidden entries must not leave a gap in the menu.
    height: visible ? implicitHeight : 0
    implicitHeight: 38
    implicitWidth: 190
    leftPadding: 12
    rightPadding: 12
    font.pixelSize: 13

    contentItem: Text {
        text: item.text
        font: item.font
        color: item.theme.foreground
        opacity: item.enabled ? 1 : 0.42
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: 9
        color: item.highlighted && item.enabled ? item.theme.hover : "transparent"
    }
}
