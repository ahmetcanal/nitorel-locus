pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Ui as OmarchyUi
import qs.Commons as Commons

OmarchyUi.BarWidget {
    id: root
    moduleName: "com.nitorel.locus"

    // Use only the bar API shared by the 4.5 and 4.6 plugin facades.
    readonly property var barApi: bar
    readonly property bool acceptsUnderFullscreen: true
    readonly property color labelColor: barApi && barApi.barForeground !== undefined
        ? barApi.barForeground : Commons.Color.foreground

    property var contexts: []

    function toggleLocus() {
        if (barApi && typeof barApi.run === "function")
            barApi.run("omarchy-shell shell toggle com.nitorel.locus '{}'")
    }

    function showLocusTooltip(text) {
        if (barApi && typeof barApi.showTooltip === "function")
            barApi.showTooltip(root, text)
    }

    function hideLocusTooltip() {
        if (barApi && typeof barApi.hideTooltip === "function")
            barApi.hideTooltip(root)
    }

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

    implicitWidth: root.vertical ? root.barSize : strip.implicitWidth + 4
    implicitHeight: root.vertical ? strip.implicitHeight + 4 : root.barSize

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
            radius: 10

            color: logoMouse.containsMouse
                ? Commons.Style.hoverFill : "transparent"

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

                onClicked: root.toggleLocus()
                onEntered: root.showLocusTooltip("Nitorel Locus")
                onExited: root.hideLocusTooltip()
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
                radius: 10

                // Each space keeps its own color, as on the launcher.
                readonly property color tint: modelData.color || "#B8A3FF"

                color: selected ? Qt.rgba(tint.r, tint.g, tint.b, 0.24)
                    : pointer.containsMouse ? Commons.Style.hoverFill
                    : Qt.alpha(Commons.Style.hoverFill, 0)

                Behavior on color {
                    enabled: !Commons.Style.reduceMotion
                    ColorAnimation { duration: 120 }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 5

                    Image {
                        width: root.unit - 8
                        height: width

                        source: "assets/" +
                            context.modelData.icon + (context.modelData.icon.endsWith(".webp") ? "" : ".svg")

                        fillMode: Image.PreserveAspectFit
                        opacity: context.selected ||
                            pointer.containsMouse ? 1 : 0.72
                    }

                    Text {
                        id: label
                        visible: context.selected && !root.vertical
                        anchors.verticalCenter: parent.verticalCenter

                        text: context.modelData.name
                        color: root.labelColor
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

                    onEntered: root.showLocusTooltip(context.modelData.name)
                    onExited: root.hideLocusTooltip()
                }
            }
        }
    }
}
