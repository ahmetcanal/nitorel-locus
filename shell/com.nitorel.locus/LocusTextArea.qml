import QtQuick
import QtQuick.Controls

TextArea {
    id: control

    required property LocusTheme theme

    padding: 14
    font.pixelSize: 14

    color: theme.foreground
    placeholderTextColor: theme.muted
    selectionColor: theme.accent
    selectedTextColor: theme.accentForeground

    wrapMode: TextEdit.Wrap

    background: Rectangle {
        radius: control.theme.radiusMedium
        color: control.theme.field

        border.width: control.activeFocus ? 2 : 1
        Behavior on border.color { ColorAnimation { duration: 110 } }
        border.color: control.activeFocus
            ? control.theme.accent
            : control.theme.outline
    }
}
