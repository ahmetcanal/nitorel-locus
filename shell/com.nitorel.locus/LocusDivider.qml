import QtQuick
import QtQuick.Layouts
Rectangle {
    required property LocusTheme theme
    Layout.fillWidth: true
    Layout.preferredHeight: 1
    color: theme.outline
}
