import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Ui
import qs.Commons

BarWidget {
    id: root
    moduleName: "com.nitorel.locus"

    property var contexts: []

    Process {
        id: catalogReader

        running: true

        command: [
            "bash", "-c",
            'exec "locus-catalog"'
        ]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const entries = JSON.parse(text)

                    root.contexts = entries
                        .filter(entry =>
                            entry.category === "WORKSPACES")
                        .map(entry => ({
                            id: entry.id,
                            name: entry.name,
                            icon: entry.icon,
                            color: entry.color,
                            slot: Number(entry.shortcut) || 10
                        }))
                } catch (error) {
                    console.warn("Locus: workspace catalog unavailable")
                }
            }
        }
    }

    readonly property var hostWindow: root.QsWindow.window

    readonly property var monitor: {
        var screen = hostWindow ? hostWindow.screen : null
        return screen ? Hyprland.monitorFor(screen) : null
    }

    readonly property int workspaceId:
        monitor && monitor.activeWorkspace
        ? monitor.activeWorkspace.id : -1

    readonly property int activeSlot:
        workspaceId > 0 ? ((workspaceId - 1) % 10) + 1 : -1

    readonly property real unit: Math.max(24, barSize - 4)

    implicitWidth: vertical ? barSize : strip.implicitWidth + 4
    implicitHeight: vertical ? strip.implicitHeight + 4 : barSize

    Flow {
        id: strip
        anchors.centerIn: parent

        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight

        width: root.vertical ? root.unit : implicitWidth
        height: root.vertical ? implicitHeight : root.unit

        spacing: 3

        Rectangle {
            width: root.unit
            height: root.unit
            radius: 8

            color: logoMouse.containsMouse
                ? Style.hoverFill : "transparent"

            Image {
                anchors.centerIn: parent
                width: parent.width - 6
                height: width
                source: "assets/locus.svg"
                fillMode: Image.PreserveAspectFit
            }

            MouseArea {
                id: logoMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onClicked: {
                    if (root.bar)
                        root.bar.run(
                            "omarchy-shell shell toggle com.nitorel.locus '{}'"
                        )
                }

                onEntered: if (root.bar)
                    root.bar.showTooltip(root, "Nitorel Locus")

                onExited: if (root.bar)
                    root.bar.hideTooltip(root)
            }
        }

        Repeater {
            model: root.contexts

            Rectangle {
                id: context
                required property var modelData

                readonly property bool selected:
                    root.activeSlot === modelData.slot

                width: root.unit +
                    (selected && !root.vertical
                    ? label.implicitWidth + 10 : 0)

                height: root.unit
                radius: 8

                color: selected ? Style.selectedFill
                    : pointer.containsMouse ? Style.hoverFill
                    : "transparent"

                border.width: selected ? 1 : 0
                border.color: Style.selectedBorderColor

                Behavior on color {
                    enabled: !Style.reduceMotion
                    ColorAnimation { duration: 120 }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 5

                    Image {
                        width: root.unit - 8
                        height: width

                        source: "assets/" +
                            context.modelData.icon + (modelData.icon.endsWith(".webp") ? "" : ".svg")

                        fillMode: Image.PreserveAspectFit
                        opacity: context.selected ||
                            pointer.containsMouse ? 1 : 0.72
                    }

                    Text {
                        id: label
                        visible: context.selected && !root.vertical
                        anchors.verticalCenter: parent.verticalCenter

                        text: context.modelData.name
                        color: Color.foreground
                        font.family: "Inter"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        if (!root.monitor) return

                        Hyprland.dispatch(
                            "o.workspaces.focus(" +
                            context.modelData.slot + ", " +
                            JSON.stringify(root.monitor.name) + ")"
                        )
                    }

                    onEntered: if (root.bar)
                        root.bar.showTooltip(
                            root, context.modelData.name
                        )

                    onExited: if (root.bar)
                        root.bar.hideTooltip(root)
                }
            }
        }
    }
}
