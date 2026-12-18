import QtQuick
import QtQuick.Controls

Button {
    id: control

    required property LocusTheme theme
    property string variant: "secondary"

    readonly property bool emphasized:
        variant === "primary" || checked

    implicitHeight: 38
    implicitWidth: Math.max(38, implicitContentWidth + 28)

    leftPadding: 14
    rightPadding: 14
    hoverEnabled: true

    font.pixelSize: 13
    font.weight: Font.Medium

    opacity: enabled ? 1 : 0.45

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.emphasized
            ? control.theme.accentForeground
            : control.theme.foreground

        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: control.theme.radiusSmall

        color: control.emphasized
            ? control.theme.accent
            : control.variant === "tab"
            ? control.theme.selection
            : control.down
            ? control.theme.selection
            : control.hovered
            ? control.theme.hover
            : control.variant === "ghost"
            ? "transparent"
            : control.theme.elevated

        border.width: control.activeFocus ? 2 : 1

        border.color: control.activeFocus ||
                      control.emphasized
            ? control.theme.accent
            : control.variant === "ghost"
            ? "transparent"
            : control.theme.outline
    }
}
