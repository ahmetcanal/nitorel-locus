import QtQuick

// A key cap with an optional label.
Row {
    id: hint
    required property LocusTheme theme
    property string keys: ""
    property string label: ""
    spacing: 7

    Rectangle {
        width: Math.max(height, cap.implicitWidth + 14)
        height: 23
        radius: 7
        color: hint.theme.elevated
        Text {
            id: cap
            anchors.centerIn: parent
            text: hint.keys
            color: hint.theme.foreground
            font.pixelSize: 11
            font.weight: Font.Medium
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: text.length > 0
        text: hint.label
        color: hint.theme.muted
        font.pixelSize: 12
    }
}
