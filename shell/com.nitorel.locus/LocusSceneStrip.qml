import QtQuick
import QtQuick.Effects

// The active scene, cropped to a rounded strip behind the page header.
Item {
    id: strip
    required property LocusTheme theme
    readonly property real corner: Math.max(8, theme.radiusLarge - 8)

    layer.enabled: true
    layer.smooth: true
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: stripMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    Item {
        id: stripMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            radius: strip.corner
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "#080B12"
    }
    Image {
        // Anchored to a fixed height so the art does not zoom between pages.
        width: parent.width
        height: Math.max(parent.height, width * 9 / 16)
        y: (parent.height - height) * 0.42
        source: "assets/scenes/" + strip.theme.sceneId + ".webp"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#D9080B12" }
            GradientStop { position: 0.45; color: "#66080B12" }
            GradientStop { position: 1; color: "#00080B12" }
        }
    }
}
