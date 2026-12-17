import QtQuick
import QtQuick.Controls

TextField {
    id: control

    required property LocusTheme theme

    implicitHeight: 44

    leftPadding: 14
    rightPadding: 14
    topPadding: 10
    bottomPadding: 10

    font.pixelSize: 14

    color: theme.foreground
    placeholderTextColor: theme.muted
    selectionColor: theme.accent
    selectedTextColor: theme.accentForeground

    opacity: enabled ? 1 : 0.55

    background: Rectangle {
        radius: control.theme.radiusMedium
        color: control.theme.surface

        border.width: control.activeFocus ? 2 : 1
        border.color: control.activeFocus
            ? control.theme.accent
            : control.theme.outline
    }
}
