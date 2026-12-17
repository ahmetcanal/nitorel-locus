pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: panel

    required property LocusTheme theme
    signal backRequested()

    spacing: 20

    RowLayout {
        Layout.fillWidth: true

        Text {
            text: "Settings"
            color: panel.theme.foreground
            font.pixelSize: 24
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }

        Text {
            text: "NITOREL LOCUS"
            color: panel.theme.muted
            font.pixelSize: 10
            font.letterSpacing: 1.5
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: panel.theme.outline
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "Appearance"
            color: panel.theme.foreground
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }

        Text {
            text: "Choose how Nitorel Locus looks."
            color: panel.theme.muted
            font.pixelSize: 13
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Repeater {
            model: [
                { key: "system", label: "System" },
                { key: "light", label: "Light" },
                { key: "dark", label: "Dark" }
            ]

            delegate: AbstractButton {
                id: option

                required property var modelData

                readonly property bool selected:
                    panel.theme.mode === modelData.key

                readonly property bool previewDark:
                    modelData.key === "dark" ||
                    (modelData.key === "system" &&
                     panel.theme.systemDark)

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 148

                Accessible.name: modelData.label + " theme"

                onClicked: panel.theme.setMode(modelData.key)

                background: Rectangle {
                    radius: 12
                    color: option.selected
                        ? panel.theme.selection
                        : option.hovered
                        ? panel.theme.hover
                        : panel.theme.surface

                    border.width: option.selected ||
                        option.activeFocus ? 2 : 1

                    border.color: option.selected ||
                        option.activeFocus
                        ? panel.theme.accent
                        : panel.theme.outline
                }

                contentItem: ColumnLayout {
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 82

                        radius: 7
                        clip: true

                        color: option.previewDark
                            ? "#0A0D14" : "#F7F7FA"

                        Row {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            Rectangle {
                                width: parent.width * 0.27
                                height: parent.height
                                radius: 4

                                color: option.previewDark
                                    ? "#171D29" : "#E5E5ED"

                                Column {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 6

                                    Repeater {
                                        model: 4

                                        Rectangle {
                                            width: parent.width
                                            height: 4
                                            radius: 2
                                            color: "#9692A5"
                                        }
                                    }
                                }
                            }

                            Column {
                                width: parent.width * 0.58
                                spacing: 6

                                Rectangle {
                                    width: parent.width
                                    height: 7
                                    radius: 3
                                    color: "#A58AD9"
                                }

                                Repeater {
                                    model: 3

                                    Rectangle {
                                        width: parent.width
                                        height: 12
                                        radius: 3

                                        color: option.previewDark
                                            ? "#252D3D" : "#E5E5ED"
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: option.modelData.label
                        color: panel.theme.foreground
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: panel.theme.mode === "system"
            ? "Following your system appearance."
            : "Using " + panel.theme.mode + " appearance."

        color: panel.theme.muted
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: panel.theme.outline
    }

    AbstractButton {
        id: backButton

        implicitWidth: 100
        implicitHeight: 40
        Accessible.name: "Back to launcher"

        onClicked: panel.backRequested()

        background: Rectangle {
            radius: 8
            color: backButton.hovered
                ? panel.theme.hover
                : panel.theme.surface

            border.color: backButton.activeFocus
                ? panel.theme.accent
                : panel.theme.outline
        }

        contentItem: Text {
            text: "Back"
            color: panel.theme.foreground
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 13
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: panel.visible
        onActivated: panel.backRequested()
    }
}
