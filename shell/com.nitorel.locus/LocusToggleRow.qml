import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

AbstractButton {
    id: row
    required property LocusTheme theme
    property string title: ""
    property string detail: ""
    // `checked` is bound to a stored preference, so the row only reports the
    // requested value and never flips itself.
    signal requested(bool value)

    implicitHeight: 60
    hoverEnabled: true
    leftPadding: 14
    rightPadding: 14
    Accessible.role: Accessible.CheckBox
    Accessible.name: title
    Accessible.checked: checked
    onClicked: row.requested(!row.checked)

    background: Rectangle {
        radius: row.theme.radiusMedium
        color: row.hovered ? row.theme.hover : row.theme.surface
        border.width: row.visualFocus ? 2 : 1
        border.color: row.visualFocus ? row.theme.accent : row.theme.outline
    }
    contentItem: RowLayout {
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                text: row.title
                color: row.theme.foreground
                font.pixelSize: 13
                font.weight: Font.Medium
            }
            Text {
                Layout.fillWidth: true
                text: row.detail
                color: row.theme.muted
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
        Rectangle {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 22
            radius: 11
            color: row.checked ? row.theme.accent : row.theme.elevated
            border.width: 1
            border.color: row.checked ? row.theme.accent : row.theme.outline
            Rectangle {
                width: 16
                height: 16
                radius: 8
                y: 3
                x: row.checked ? 21 : 3
                color: row.checked ? row.theme.accentForeground : row.theme.muted
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }
    }
}
