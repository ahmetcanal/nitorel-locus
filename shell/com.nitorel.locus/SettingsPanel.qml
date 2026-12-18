pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell.Io

ColumnLayout {
    id: panel

    required property LocusTheme theme
    signal backRequested()

    spacing: 14
    property string activeTab: "appearance"

    property string configMessage: ""
    property bool configError: false
    property bool restartRequired: false

    function runConfig(action, source) {
        if (configProcess.running || restartRequired)
            return

        panel.theme.preferences.sync()
        configMessage = "Working..."
        configError = false

        configProcess.command = source
            ? ["locus-config", action, source]
            : ["locus-config", action]

        configProcess.running = true
    }

    Process {
        id: configProcess

        stdout: StdioCollector {
            id: configOutput
        }

        stderr: StdioCollector {
            id: configErrors
        }

        onExited: function(exitCode, exitStatus) {
            panel.configError = exitCode !== 0
            panel.configMessage = exitCode === 0
                ? configOutput.text.trim()
                : configErrors.text.trim() || "Operation failed."

            if (exitCode === 0 && command[1] === "restore")
                panel.restartRequired = true
        }
    }

    FileDialog {
        id: restoreDialog
        title: "Restore Locus configuration"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Configuration files (*.ini)"]

        onAccepted: {
            const path = decodeURIComponent(
                selectedFile.toString().replace(/^file:\/\//, "")
            )
            panel.runConfig("restore", path)
        }
    }


    onVisibleChanged: {
        if (visible)
            activeTab = "appearance"
    }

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


    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { key: "appearance", label: "Appearance" },
                { key: "behavior", label: "Behavior" },
                { key: "data", label: "Local Data" }
            ]

            delegate: LocusButton {
                required property var modelData
                theme: panel.theme
                text: modelData.label
                Layout.fillWidth: true
                variant: panel.activeTab === modelData.key
                    ? "primary" : "ghost"
                enabled: !panel.restartRequired
                onClicked: panel.activeTab = modelData.key
            }
        }
    }


    ColumnLayout {
        Layout.fillWidth: true
        visible: panel.activeTab === "appearance"
        spacing: 14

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
                implicitHeight: 110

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
                        Layout.preferredHeight: 56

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
                                    color: panel.theme.accent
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

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: "Accent color"
            color: panel.theme.foreground
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }

        Text {
            text: "Personalize the entire Locus interface."
            color: panel.theme.muted
            font.pixelSize: 12
        }

        RowLayout {
            spacing: 12

            Repeater {
                model: [
                    "#B8A3FF",
                    "#82AFFF",
                    "#79C9A1",
                    "#E9A86C",
                    "#E88EA9",
                    "#83CCD1",
                    "#B8BDC8"
                ]

                delegate: AbstractButton {
                    id: swatch
                    required property string modelData

                    implicitWidth: 34
                    implicitHeight: 34

                    Accessible.name: "Theme color " + modelData

                    onClicked:
                        panel.theme.setAccent(modelData)

                    background: Rectangle {
                        radius: 17
                        color: swatch.modelData

                        border.width:
                            panel.theme.accentHex.toLowerCase()
                            === swatch.modelData.toLowerCase()
                            || swatch.activeFocus ? 3 : 0

                        border.color: panel.theme.foreground
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            LocusTextField {
                id: hexInput
                theme: panel.theme
                Layout.fillWidth: true
                text: panel.theme.accentHex
                placeholderText: "#B8A3FF"
                maximumLength: 7

                onAccepted:
                    panel.theme.setAccent(text)
            }

            AbstractButton {
                implicitWidth: 84
                implicitHeight: 40

                onClicked:
                    panel.theme.setAccent(hexInput.text)

                background: Rectangle {
                    radius: panel.theme.radiusSmall
                    color: panel.theme.selection
                    border.color: panel.theme.outline
                }

                contentItem: Text {
                    text: "Apply"
                    color: panel.theme.foreground
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    Text {
        text: "Personalization"
        color: panel.theme.foreground
        font.pixelSize: 16
        font.weight: Font.DemiBold
    }

    Repeater {
        model: [
            {
                key: "opacity",
                label: "Panel opacity",
                minimum: 70,
                maximum: 100,
                step: 1,
                suffix: "%"
            },
            {
                key: "radius",
                label: "Corner radius",
                minimum: 8,
                maximum: 32,
                step: 1,
                suffix: " px"
            },
            {
                key: "width",
                label: "Launcher width",
                minimum: 560,
                maximum: 900,
                step: 20,
                suffix: " px"
            }
        ]

        delegate: RowLayout {
            id: settingRow
            required property var modelData

            Layout.fillWidth: true
            spacing: 12

            Text {
                text: settingRow.modelData.label
                color: panel.theme.foreground
                Layout.preferredWidth: 130
                font.pixelSize: 13
            }

            Slider {
                id: control

                Layout.fillWidth: true
                from: settingRow.modelData.minimum
                to: settingRow.modelData.maximum
                stepSize: settingRow.modelData.step

                value: {
                    switch (settingRow.modelData.key) {
                    case "opacity":
                        return panel.theme.panelOpacity * 100
                    case "radius":
                        return panel.theme.radiusLarge
                    default:
                        return panel.theme.launcherWidth
                    }
                }

                onMoved: panel.theme.setCustomization(
                    settingRow.modelData.key,
                    settingRow.modelData.key === "opacity"
                        ? value / 100 : value
                )

                background: Rectangle {
                    x: control.leftPadding
                    y: control.topPadding +
                        control.availableHeight / 2 - height / 2
                    width: control.availableWidth
                    height: 4
                    radius: 2
                    color: panel.theme.outline

                    Rectangle {
                        width: control.visualPosition * parent.width
                        height: parent.height
                        radius: 2
                        color: panel.theme.accent
                    }
                }

                handle: Rectangle {
                    x: control.leftPadding +
                        control.visualPosition *
                        (control.availableWidth - width)
                    y: control.topPadding +
                        control.availableHeight / 2 - height / 2
                    width: 16
                    height: 16
                    radius: 8
                    color: panel.theme.accent
                }
            }

            Text {
                Layout.preferredWidth: 55
                horizontalAlignment: Text.AlignRight
                text: Math.round(control.value) +
                    settingRow.modelData.suffix
                color: panel.theme.muted
                font.pixelSize: 12
            }
        }
    }


    }


    ColumnLayout {
        Layout.fillWidth: true
        visible: panel.activeTab === "behavior"
        spacing: 14


        Text {
            text: "Keyboard shortcuts"
            color: panel.theme.foreground
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }

        RowLayout {
            Layout.fillWidth: true

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "Show keyboard shortcuts"
                    color: panel.theme.foreground
                    font.pixelSize: 14
                }

                Text {
                    text: "Display subtle shortcut hints on cards."
                    color: panel.theme.muted
                    font.pixelSize: 12
                }
            }

            LocusButton {
                theme: panel.theme
                text: panel.theme.showShortcuts ? "On" : "Off"
                variant: panel.theme.showShortcuts
                    ? "primary" : "secondary"

                onClicked: panel.theme.setCustomization(
                    "shortcuts", !panel.theme.showShortcuts
                )
            }
        }

    }


    ColumnLayout {
        Layout.fillWidth: true
        visible: panel.activeTab === "data"
        spacing: 14


        Text {
            text: "Local configuration"
            color: panel.theme.foreground
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
    Text {
        Layout.fillWidth: true
        text: panel.theme.settingsPath
        color: panel.theme.muted
        font.pixelSize: 11
        wrapMode: Text.WrapAnywhere
    }

    RowLayout {
        Layout.fillWidth: true

        LocusButton {
            theme: panel.theme
            text: "Open settings file"
            onClicked: {
                panel.theme.preferences.sync()
                Qt.openUrlExternally(
                    panel.theme.settingsPath
                )
            }
        }

        LocusButton {
            theme: panel.theme
            text: "Reset appearance"
            enabled: !panel.restartRequired
            onClicked: panel.theme.resetAppearance()
        }
    }


    }


    ColumnLayout {
        Layout.fillWidth: true
        visible: panel.activeTab === "data"
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: panel.theme.outline
        }

        Text {
            text: "Configuration management"
            color: panel.theme.foreground
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            text: "Validate, back up or restore your local Locus preferences."
            color: panel.theme.muted
            font.pixelSize: 12
            wrapMode: Text.WordWrap
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            LocusButton {
                theme: panel.theme
                text: "Validate configuration"
                Layout.fillWidth: true
                enabled: !configProcess.running && !panel.restartRequired
                onClicked: panel.runConfig("validate", "")
            }

            LocusButton {
                theme: panel.theme
                text: "Create backup"
                Layout.fillWidth: true
                enabled: !configProcess.running && !panel.restartRequired
                onClicked: panel.runConfig("backup", "")
            }

            LocusButton {
                theme: panel.theme
                text: "Restore backup"
                Layout.fillWidth: true
                enabled: !configProcess.running && !panel.restartRequired
                onClicked: restoreDialog.open()
            }

            LocusButton {
                theme: panel.theme
                text: "Open configuration folder"
                Layout.fillWidth: true
                onClicked: Qt.openUrlExternally(
                    panel.theme.settingsPath.replace(/settings\\.ini$/, "")
                )
            }
        }

        Text {
            Layout.fillWidth: true
            visible: panel.configMessage.length > 0
            text: panel.configMessage
            color: panel.configError
                ? panel.theme.danger : panel.theme.success
            font.pixelSize: 12
            wrapMode: Text.WrapAnywhere
        }

        Text {
            Layout.fillWidth: true
            visible: panel.restartRequired
            text: "Restart Omarchy Shell before changing any settings."
            color: panel.theme.warning
            wrapMode: Text.WordWrap
        }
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
