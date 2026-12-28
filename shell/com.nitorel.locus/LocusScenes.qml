pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io

// Living wallpapers. The desktop, not a stored preference, is the source of
// truth for which scene is active, so the page always reads it back.
ColumnLayout {
    id: page
    required property LocusTheme theme
    spacing: 12

    property var scenes: []
    property string current: ""
    property string currentMotion: "still"
    property bool restorable: false
    property string pending: ""
    property string message: ""
    property bool failed: false
    readonly property bool busy: sceneProcess.running

    function reload() {
        if (!listProcess.running)
            listProcess.running = true
    }

    function choose(scene) {
        if (busy)
            return
        pending = scene.id
        failed = false
        message = "Setting " + scene.name + "…"
        sceneProcess.accentAfter = theme.sceneAccent ? scene.accent : ""
        sceneProcess.command = ["locus-scene", "apply", scene.id,
            theme.sceneMotion && scene.live ? "live" : "still"]
        sceneProcess.running = true
    }

    function setMotion(live) {
        theme.setCustomization("sceneMotion", live)
        const active = scenes.find(scene => scene.id === current)
        if (!active)
            return
        choose(active)
        // Changing motion must not recolor a palette adjusted since.
        sceneProcess.accentAfter = ""
    }

    function restore() {
        if (busy)
            return
        pending = ""
        failed = false
        message = "Restoring wallpaper…"
        sceneProcess.accentAfter = ""
        sceneProcess.command = ["locus-scene", "restore"]
        sceneProcess.running = true
    }

    Process {
        id: listProcess
        command: ["locus-scene", "list"]
        stdout: StdioCollector { id: listOutput }
        onExited: function(exitCode, exitStatus) {
            try {
                if (exitCode !== 0)
                    throw new Error("list failed")
                const data = JSON.parse(listOutput.text)
                page.scenes = data.scenes
                page.current = data.current
                if (data.current)
                    page.theme.sceneId = data.current
                page.currentMotion = data.motion
                page.restorable = data.restorable
            } catch (error) {
                page.failed = true
                page.message = "Scenes are unavailable."
            }
        }
    }

    Process {
        id: sceneProcess
        property string accentAfter: ""
        stdout: StdioCollector { id: sceneOutput }
        stderr: StdioCollector { id: sceneErrors }
        onExited: function(exitCode, exitStatus) {
            page.failed = exitCode !== 0
            page.message = exitCode === 0 ? sceneOutput.text.trim()
                : sceneErrors.text.trim() || "Scene could not be applied."
            if (exitCode === 0 && accentAfter)
                page.theme.setAccent(accentAfter)
            page.pending = ""
            page.reload()
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 10
        rowSpacing: 10
        Repeater {
            model: page.scenes
            delegate: AbstractButton {
                id: card
                required property var modelData
                required property int index
                readonly property bool selected: page.current === modelData.id
                readonly property bool lead: index === 0
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                // The first scene spans the row, so five cards leave no hole.
                Layout.columnSpan: lead ? 2 : 1
                Layout.preferredHeight: lead ? 156 : 102
                hoverEnabled: true
                Accessible.name: modelData.name + " scene. " + modelData.description
                onClicked: page.choose(modelData)

                background: Rectangle {
                    radius: page.theme.radiusMedium
                    color: page.theme.field
                }
                contentItem: Item {
                    // `clip` is rectangular; the mask follows the card corners.
                    layer.enabled: true
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: cardMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                    }
                    Item {
                        id: cardMask
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true
                        Rectangle {
                            anchors.fill: parent
                            radius: page.theme.radiusMedium
                        }
                    }
                    Image {
                        id: art
                        anchors.fill: parent
                        source: "assets/scenes/" + card.modelData.id + ".webp"
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        mipmap: true
                        scale: card.hovered || card.activeFocus ? 1.05 : 1
                        Behavior on scale {
                            NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.35; color: "#00060A12" }
                            GradientStop { position: 1; color: "#E0060A12" }
                        }
                    }
                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 12
                        spacing: 2
                        Row {
                            spacing: 7
                            Rectangle {
                                width: 9
                                height: 9
                                radius: 5
                                anchors.verticalCenter: parent.verticalCenter
                                color: card.modelData.accent
                            }
                            Text {
                                text: card.modelData.name
                                color: "#FFFFFF"
                                font.family: page.theme.displayFamily
                                font.pixelSize: card.lead ? 20 : 16
                                font.weight: Font.Medium
                            }
                        }
                        Text {
                            width: parent.width
                            text: card.modelData.description
                            color: "#C9CFDB"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    Rectangle {
                        visible: card.selected || page.pending === card.modelData.id
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 10
                        width: badge.implicitWidth + 16
                        height: 22
                        radius: 11
                        color: page.theme.accent
                        Text {
                            id: badge
                            anchors.centerIn: parent
                            text: page.pending === card.modelData.id ? "Setting…" :
                                page.currentMotion === "live" ? "Live" : "Still"
                            color: page.theme.accentForeground
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
                // Drawn last so the artwork cannot cover the selection ring.
                Rectangle {
                    anchors.fill: parent
                    radius: page.theme.radiusMedium
                    color: "transparent"
                    border.width: card.selected || card.activeFocus ? 2 : 1
                    border.color: card.selected || card.activeFocus ?
                        page.theme.accent : page.theme.outline
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: page.message.length > 0
        text: page.message
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: page.failed ? page.theme.danger : page.theme.muted
        font.pixelSize: 12
    }

    LocusDivider { theme: page.theme }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        LocusToggleRow {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            theme: page.theme
            title: "Living motion"
            detail: "4K loop, still on battery"
            checked: page.theme.sceneMotion
            onRequested: function(value) { page.setMotion(value) }
        }
        LocusToggleRow {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            theme: page.theme
            title: "Match accent"
            detail: "Scenes bring their own color"
            checked: page.theme.sceneAccent
            onRequested: function(value) { page.theme.setCustomization("sceneAccent", value) }
        }
    }
    LocusButton {
        theme: page.theme
        visible: page.restorable
        text: "Restore previous wallpaper"
        onClicked: page.restore()
    }
}
