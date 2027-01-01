import QtQuick
import QtQuick.Controls

Button {
    id: control

    required property LocusTheme theme
    property string variant: "secondary"

    readonly property bool emphasized:
        checked || (variant === "primary" && enabled)

    implicitHeight: 40
    implicitWidth: Math.max(40, implicitContentWidth + 28)

    leftPadding: 14
    rightPadding: 14
    hoverEnabled: true

    font.pixelSize: 13
    font.weight: Font.Medium

    opacity: enabled ? 1 : 0.55
    scale: down ? 0.98 : 1

    Behavior on scale { NumberAnimation { duration: 90 } }

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.emphasized
            ? control.theme.accentForeground
            : control.variant === "glass"
            ? control.theme.heroInk
            : control.variant === "ghost" && !control.hovered
            ? control.theme.muted
            : control.theme.foreground

        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: control.theme.radiusSmall

        color: control.emphasized
            ? control.hovered
                ? control.theme.mix(control.theme.accent, Qt.color("#FFFFFF"), 0.16)
                : control.theme.accent
            : control.variant === "glass"
            ? control.hovered || control.down
                ? control.theme.heroGlassHover : control.theme.heroGlass
            : control.variant === "tab"
            ? control.theme.selection
            : control.down
            ? control.theme.selection
            : control.hovered
            ? control.theme.hover
            : control.variant === "ghost"
            ? Qt.alpha(control.theme.hover, 0)
            : control.theme.elevated

        Behavior on color { ColorAnimation { duration: 110 } }

        border.width: control.visualFocus ? 2 : control.variant === "glass" ? 1 : 0
        border.color: control.visualFocus
            ? control.emphasized ? control.theme.foreground : control.theme.accent
            : control.theme.heroLine
    }
}
