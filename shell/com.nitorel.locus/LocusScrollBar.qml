import QtQuick
import QtQuick.Controls

// Thin bar for the gutter beside the content; shown while scrolling.
ScrollBar {
    id: bar
    required property LocusTheme theme

    policy: ScrollBar.AsNeeded
    minimumSize: 0.08
    implicitWidth: 10
    padding: 3
    background: null
    contentItem: Rectangle {
        implicitWidth: 4
        radius: 2
        color: bar.theme.foreground
        opacity: bar.size >= 1 ? 0 : bar.pressed ? 0.55 : bar.active ? 0.3 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
}
