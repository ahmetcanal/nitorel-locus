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
    spacing: 12

    property string activeTab: "appearance"
    property string configMessage: ""
    property bool configError: false
    property bool restartRequired: false
    property string restorePath: ""
    property string desktopMessage: ""
    property bool desktopError: false
    property bool sliderDragging: false
    property string islandMessage: ""
    property bool islandError: false

    function runIsland(action) {
        if (!panel.editable)
            return
        panel.islandError = false
        panel.islandMessage = "Updating bar…"
        islandProcess.command = ["locus-island", action]
        islandProcess.running = true
    }

    Process {
        id: islandProcess
        stdout: StdioCollector { id: islandOutput }
        stderr: StdioCollector { id: islandErrors }
        onExited: function(exitCode, exitStatus) {
            panel.islandError = exitCode !== 0
            panel.islandMessage = exitCode === 0
                ? islandOutput.text.trim()
                : islandErrors.text.trim() || "Bar operation failed."
        }
    }
    readonly property bool editable:
        !restartRequired && !configProcess.running && !desktopProcess.running && !islandProcess.running

    function runDesktop(action, appearance, color) {
        if (!panel.editable)
            return
        desktopMessage = action === "status" ? "" : "Updating desktop…"
        desktopError = false
        desktopProcess.command = action === "apply"
            ? ["locus-desktop-theme", "apply", appearance, color]
            : ["locus-desktop-theme", action]
        desktopProcess.running = true
    }

    function applyDesktop() {
        panel.runDesktop("apply", panel.theme.dark ? "dark" : "light",
                         panel.theme.accentHex)
    }

    function chooseMode(value) {
        panel.theme.setMode(value)
    }

    function chooseAccent(value) {
        return panel.theme.setAccent(value)
    }

    Process {
        id: desktopProcess
        stdout: StdioCollector { id: desktopOutput }
        stderr: StdioCollector { id: desktopErrors }
        onExited: function(exitCode, exitStatus) {
            panel.desktopError = exitCode !== 0
            panel.desktopMessage = exitCode === 0 ? desktopOutput.text.trim()
                : desktopErrors.text.trim() || "Desktop theme failed."
        }
    }

    function fileUrl(path) {
        return path.startsWith("file:") ? path : "file://" + path
    }

    function runConfig(action, source) {
        if (!editable)
            return
        panel.theme.preferences.sync()
        panel.configMessage = "Working…"
        panel.configError = false
        configProcess.command = source
            ? ["locus-config", action, source] : ["locus-config", action]
        configProcess.running = true
    }

    function applyHex() {
        if (!panel.chooseAccent(hexInput.text)) {
            panel.configError = true
            panel.configMessage = "Enter a valid six-digit HEX color."
        } else {
            panel.configError = false
            panel.configMessage = ""
        }
    }

    onVisibleChanged: {
        if (!visible) panel.sliderDragging = false
        if (visible) {
            activeTab = restartRequired || configProcess.running ? "data" : "appearance"
            if (view) view.contentY = 0
            if (hexInput) hexInput.text = panel.theme.accentHex
            if (panel.theme.themeScope === "desktop")
                Qt.callLater(function() {
                    if (panel.visible && panel.editable)
                        panel.runDesktop("status", "", "")
                })
        }
    }
    onActiveTabChanged: if (view) view.contentY = 0

    Connections {
        target: panel.theme
        function onAccentHexChanged() {
            if (hexInput) hexInput.text = panel.theme.accentHex
        }
    }

    Process {
        id: configProcess
        stdout: StdioCollector { id: configOutput }
        stderr: StdioCollector { id: configErrors }
        onExited: function(exitCode, exitStatus) {
            panel.configError = exitCode !== 0
            panel.configMessage = exitCode === 0 ? configOutput.text.trim() :
                configErrors.text.trim() || "Operation failed."
            if (exitCode === 0 && command[1] === "restore") {
                panel.restartRequired = true
                panel.activeTab = "data"
            }
        }
    }

    FileDialog {
        id: restorePicker
        title: "Choose a Locus configuration backup"
        fileMode: FileDialog.OpenFile
        nameFilters: ["INI configuration (*.ini)"]
        onAccepted: {
            panel.restorePath = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
            restoreConfirm.open()
        }
    }

    Dialog {
        id: restoreConfirm
        title: "Restore settings?"
        modal: true
        width: Math.min(360, panel.width - 16)
        standardButtons: Dialog.Ok | Dialog.Cancel
        palette.window: panel.theme.background
        palette.windowText: panel.theme.foreground
        palette.button: panel.theme.surface
        palette.buttonText: panel.theme.foreground
        palette.highlight: panel.theme.accent
        contentItem: Text {
            text: "Your current settings will be backed up first. Restart Omarchy Shell after restoring."
            color: panel.theme.foreground
            wrapMode: Text.WordWrap
        }
        onAccepted: panel.runConfig("restore", panel.restorePath)
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Settings"
        subtitle: ""
        iconSource: "assets/locus.svg"
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        color: panel.theme.field
        radius: panel.theme.radiusMedium
        border.width: 1
        border.color: panel.theme.outline
        RowLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 3
            Repeater {
                model: [
                    { key: "appearance", name: "Appearance" },
                    { key: "window", name: "Window" },
                    { key: "behavior", name: "Desktop" },
                    { key: "data", name: "Data" }
                ]
                delegate: LocusButton {
                    required property var modelData
                    theme: panel.theme
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    text: modelData.name
                    variant: panel.activeTab === modelData.key ? "tab" : "ghost"
                    enabled: panel.editable
                    onClicked: panel.activeTab = modelData.key
                }
            }
        }
    }

    Flickable {
        id: view
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 0
        Layout.preferredHeight: 1
        contentWidth: width
        contentHeight: body.height + 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: !panel.sliderDragging
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            palette.highlight: panel.theme.accent
        }

        ColumnLayout {
            id: body
            width: Math.max(0, view.width - 12)
            height: implicitHeight
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                visible: panel.activeTab === "appearance"
                enabled: panel.editable
                spacing: 12

                Text {
                    text: "Color mode"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: panel.theme.foreground
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { key:"system", name:"System", icon:"◐" },
                            { key:"light", name:"Light", icon:"☀" },
                            { key:"dark", name:"Dark", icon:"☾" }
                        ]
                        delegate: AbstractButton {
                            id: modeOption
                            required property var modelData
                            readonly property bool selected: panel.theme.mode === modelData.key
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 122
                            padding: 8
                            hoverEnabled: true
                            Accessible.name: modelData.name + " appearance"
                            onClicked: panel.chooseMode(modelData.key)
                            background: Rectangle {
                                radius: panel.theme.radiusMedium
                                color: modeOption.selected ? panel.theme.selection :
                                    modeOption.hovered ? panel.theme.hover : panel.theme.surface
                                border.width: modeOption.selected || modeOption.activeFocus ? 2 : 1
                                border.color: modeOption.selected || modeOption.activeFocus ?
                                    panel.theme.accent : panel.theme.outline
                            }
                            contentItem: ColumnLayout {
                                spacing: 7
                                LocusThemePreview {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 76
                                    accent: panel.theme.accentSeed
                                    night: modeOption.modelData.key === "dark"
                                    split: modeOption.modelData.key === "system"
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Text {
                                        text: modeOption.modelData.icon
                                        color: panel.theme.accentInk
                                        font.pixelSize: 14
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modeOption.modelData.name
                                        color: panel.theme.foreground
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        radius: 9
                                        color: modeOption.selected ? panel.theme.accent : "transparent"
                                        border.width: 1
                                        border.color: modeOption.selected ? panel.theme.accent : panel.theme.outline
                                        Text {
                                            anchors.centerIn: parent
                                            visible: modeOption.selected
                                            text: "✓"
                                            color: panel.theme.accentForeground
                                            font.pixelSize: 11
                                            font.weight: Font.Bold
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                LocusDivider { theme: panel.theme }
                Text {
                    text: "Accent color"
                    color: panel.theme.foreground
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["#B8A3FF","#82AFFF","#79C9A1","#E9A86C","#E88EA9","#83CCD1","#B8BDC8"]
                        delegate: AbstractButton {
                            id: swatch
                            required property string modelData
                            implicitWidth: 29
                            implicitHeight: 29
                            Accessible.name: modelData + " accent color"
                            onClicked: panel.chooseAccent(modelData)
                            background: Rectangle {
                                radius: width/2
                                color: swatch.modelData
                                border.width: swatch.activeFocus || panel.theme.accentHex.toUpperCase() === swatch.modelData ? 3 : 1
                                border.color: panel.theme.foreground
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                RowLayout {
                    Layout.fillWidth: true
                    LocusTextField {
                        id: hexInput
                        Layout.fillWidth: true
                        theme: panel.theme
                        maximumLength: 7
                        placeholderText: "#B8A3FF"
                        onAccepted: panel.applyHex()
                    }
                    LocusButton {
                        theme: panel.theme
                        text: "Apply"
                        variant: "primary"
                        onClicked: panel.applyHex()
                    }
                }
                LocusDivider { theme: panel.theme }
                RowLayout {
                    Layout.fillWidth: true
                    visible: panel.theme.themeScope === "desktop"
                    Text {
                        Layout.fillWidth: true
                        text: panel.desktopMessage || "Desktop theme"
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: panel.desktopError ? panel.theme.danger : panel.theme.muted
                        font.pixelSize: 12
                    }
                    LocusButton {
                        theme: panel.theme
                        text: "Apply to desktop"
                        variant: "primary"
                        onClicked: panel.applyDesktop()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: panel.configMessage
                    visible: panel.configError && panel.configMessage.length > 0
                    color: panel.theme.danger
                    wrapMode: Text.WordWrap
                    font.pixelSize: 12
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: panel.activeTab === "window"
                enabled: panel.editable
                spacing: 10

                Text {
                    text: "Window size"
                    color: panel.theme.foreground
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [
                            { name:"Compact", w:560, h:620 },
                            { name:"Balanced", w:720, h:720 },
                            { name:"Spacious", w:900, h:860 }
                        ]
                        delegate: LocusButton {
                            required property var modelData
                            theme: panel.theme
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: modelData.name
                            variant: panel.theme.launcherWidth === modelData.w &&
                                panel.theme.launcherHeight === modelData.h ? "tab" : "secondary"
                            onClicked: panel.theme.setWindowSize(modelData.w, modelData.h)
                        }
                    }
                }
                Repeater {
                    model: [
                        { key:"width", name:"Width", low:560, high:900 },
                        { key:"height", name:"Height", low:620, high:860 }
                    ]
                    delegate: RowLayout {
                        id: dimension
                        required property var modelData
                        readonly property int current: modelData.key === "width" ?
                            panel.theme.launcherWidth : panel.theme.launcherHeight
                        Layout.fillWidth: true
                        spacing: 8
                        function adjust(delta) {
                            const next = Math.max(modelData.low, Math.min(modelData.high, current + delta))
                            if (modelData.key === "width")
                                panel.theme.setWindowSize(next, panel.theme.launcherHeight)
                            else
                                panel.theme.setWindowSize(panel.theme.launcherWidth, next)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: dimension.modelData.name
                            color: panel.theme.foreground
                            font.pixelSize: 13
                        }
                        LocusButton {
                            theme: panel.theme
                            text: "−"
                            Accessible.name: "Decrease " + dimension.modelData.name
                            enabled: dimension.current > dimension.modelData.low
                            onClicked: dimension.adjust(-20)
                        }
                        Rectangle {
                            Layout.preferredWidth: 88
                            Layout.preferredHeight: 38
                            radius: panel.theme.radiusSmall
                            color: panel.theme.field
                            border.color: panel.theme.outline
                            Text {
                                anchors.centerIn: parent
                                text: dimension.current + " px"
                                color: panel.theme.foreground
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }
                        }
                        LocusButton {
                            theme: panel.theme
                            text: "+"
                            Accessible.name: "Increase " + dimension.modelData.name
                            enabled: dimension.current < dimension.modelData.high
                            onClicked: dimension.adjust(20)
                        }
                    }
                }
                LocusDivider { theme: panel.theme }
                Text {
                    text: "Surface"
                    color: panel.theme.foreground
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: [
                        {key:"opacity", name:"Opacity", low:70, high:100, step:1, suffix:"%"},
                        {key:"radius", name:"Corners", low:8, high:32, step:1, suffix:" px"}
                    ]
                    delegate: RowLayout {
                        id: surfaceSetting
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            Layout.preferredWidth: 66
                            text: surfaceSetting.modelData.name
                            color: panel.theme.foreground
                            font.pixelSize: 13
                        }
                        Slider {
                            id: surfaceSlider
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            from: surfaceSetting.modelData.low
                            to: surfaceSetting.modelData.high
                            stepSize: surfaceSetting.modelData.step
                            snapMode: Slider.SnapAlways
                            value: surfaceSetting.modelData.key === "opacity" ?
                                panel.theme.panelOpacity * 100 : panel.theme.radiusLarge
                            onMoved: panel.theme.setCustomization(surfaceSetting.modelData.key,
                                surfaceSetting.modelData.key === "opacity" ? value / 100 : value)
                            onPressedChanged: panel.sliderDragging = pressed
                            background: Rectangle {
                                x: surfaceSlider.leftPadding
                                y: surfaceSlider.topPadding + surfaceSlider.availableHeight / 2 - height / 2
                                width: surfaceSlider.availableWidth
                                height: 4
                                radius: 2
                                color: panel.theme.outline
                                Rectangle {
                                    width: surfaceSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2
                                    color: panel.theme.accent
                                }
                            }
                            handle: Rectangle {
                                x: surfaceSlider.leftPadding + surfaceSlider.visualPosition *
                                    (surfaceSlider.availableWidth - width)
                                y: surfaceSlider.topPadding + surfaceSlider.availableHeight / 2 - height / 2
                                width: 17
                                height: 17
                                radius: 9
                                color: panel.theme.accent
                                border.color: panel.theme.outline
                            }
                        }
                        Text {
                            Layout.preferredWidth: 50
                            text: Math.round(surfaceSlider.value) + surfaceSetting.modelData.suffix
                            color: panel.theme.muted
                            horizontalAlignment: Text.AlignRight
                            font.pixelSize: 12
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: panel.activeTab === "behavior"
                enabled: panel.editable
                spacing: 12
                Text {
                    text: "Theme scope"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: panel.theme.foreground
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { key: "locus", name: "Locus only" },
                            { key: "desktop", name: "Entire desktop" }
                        ]
                        delegate: LocusButton {
                            required property var modelData
                            theme: panel.theme
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: modelData.name
                            variant: panel.theme.themeScope === modelData.key ? "tab" : "ghost"
                            onClicked: {
                                panel.theme.setThemeScope(modelData.key)
                                if (modelData.key === "desktop")
                                    panel.runDesktop("status", "", "")
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: panel.theme.themeScope === "desktop"
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        LocusButton {
                            theme: panel.theme
                            text: "Apply to desktop"
                            variant: "primary"
                            onClicked: panel.applyDesktop()
                        }
                        Item { Layout.fillWidth: true }
                        LocusButton {
                            theme: panel.theme
                            text: "Restore previous theme"
                            onClicked: panel.runDesktop("restore", "", "")
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: panel.desktopMessage || "Preview above, then apply to Omarchy."
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        color: panel.desktopError ? panel.theme.danger : panel.theme.muted
                        font.pixelSize: 12
                    }
                    LocusDivider { theme: panel.theme }
                }
                Text {
                    text: "Desktop bar"
                    color: panel.theme.foreground
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: islandContent.implicitHeight + 24
                    radius: panel.theme.radiusMedium
                    color: panel.theme.surface
                    border.color: panel.theme.outline
                    ColumnLayout {
                        id: islandContent
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: "Nitorel Island"
                            color: panel.theme.foreground
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Three floating islands, with your existing widgets and wallpaper visible between them."
                            color: panel.theme.muted
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            LocusButton {
                                theme: panel.theme
                                variant: "primary"
                                text: "Use Island"
                                onClicked: panel.runIsland("apply")
                            }
                            LocusButton {
                                theme: panel.theme
                                text: "Restore bar"
                                onClicked: panel.runIsland("restore")
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: panel.islandMessage.length > 0
                    text: panel.islandMessage
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: panel.islandError ? panel.theme.danger : panel.theme.muted
                    font.pixelSize: 12
                }
                LocusDivider { theme: panel.theme }

                Text {
                    text: "Keyboard"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: panel.theme.foreground
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    radius: panel.theme.radiusMedium
                    color: panel.theme.surface
                    border.width: 1
                    border.color: panel.theme.outline
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: "Shortcut hints"; color: panel.theme.foreground; font.pixelSize: 14; font.weight: Font.Medium }
                            Text { text: "Show subtle shortcut labels on launcher tiles."; color: panel.theme.muted; font.pixelSize: 12 }
                        }
                        LocusButton {
                            theme: panel.theme
                            text: panel.theme.showShortcuts ? "On" : "Off"
                            variant: panel.theme.showShortcuts ? "primary" : "secondary"
                            Accessible.name: "Toggle keyboard shortcut hints"
                            onClicked: panel.theme.setCustomization("shortcuts", !panel.theme.showShortcuts)
                        }
                    }
                }
                Text {
                    text: "Launcher controls"
                    color: panel.theme.foreground
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: [
                        {name:"Open or close Locus", key:"Super + N"},
                        {name:"Navigate", key:"Arrow keys"},
                        {name:"Open selection", key:"Enter"},
                        {name:"Back or close", key:"Esc"},
                        {name:"Save in quick entry", key:"Ctrl + Enter"}
                    ]
                    delegate: RowLayout {
                        id: shortcutRow
                        required property var modelData
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: shortcutRow.modelData.name
                            color: panel.theme.foreground
                            font.pixelSize: 13
                        }
                        Rectangle {
                            implicitWidth: keyLabel.implicitWidth + 20
                            implicitHeight: 29
                            radius: 6
                            color: panel.theme.field
                            border.width: 1
                            border.color: panel.theme.outline
                            Text {
                                id: keyLabel
                                anchors.centerIn: parent
                                text: shortcutRow.modelData.key
                                color: panel.theme.shortcut
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: panel.activeTab === "data"
                spacing: 12
                Text {
                    text: "Local configuration"
                    color: panel.theme.foreground
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: pathContent.implicitHeight + 24
                    radius: panel.theme.radiusMedium
                    color: panel.theme.field
                    border.width: 1
                    border.color: panel.theme.outline
                    ColumnLayout {
                        id: pathContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 4
                        Text {
                            text: "settings.ini"
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            color: panel.theme.foreground
                        }
                        Text {
                            Layout.fillWidth: true
                            text: panel.theme.settingsPath.replace(/^file:\/\//, "")
                            wrapMode: Text.WrapAnywhere
                            color: panel.theme.muted
                            font.pixelSize: 12
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "Appearance and launcher settings only. Account credentials and Nitorel content are not included."
                    color: panel.theme.muted
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 8
                    columnSpacing: 8
                    LocusButton {
                        theme: panel.theme
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: "Open settings file"
                        enabled: panel.editable
                        onClicked: {
                            panel.theme.preferences.sync()
                            Qt.openUrlExternally(panel.fileUrl(panel.theme.settingsPath))
                        }
                    }
                    LocusButton {
                        theme: panel.theme
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: "Open folder"
                        onClicked: Qt.openUrlExternally(panel.fileUrl(panel.theme.settingsPath).replace(/settings\.ini$/, ""))
                    }
                    LocusButton {
                        theme: panel.theme
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: "Validate"
                        enabled: panel.editable
                        onClicked: panel.runConfig("validate", "")
                    }
                    LocusButton {
                        theme: panel.theme
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: "Create backup"
                        variant: "primary"
                        enabled: panel.editable
                        onClicked: panel.runConfig("backup", "")
                    }
                    LocusButton {
                        theme: panel.theme
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: "Restore backup…"
                        enabled: panel.editable
                        onClicked: restorePicker.open()
                    }
                }
                Rectangle {
                    visible: panel.configMessage.length > 0 || panel.restartRequired
                    Layout.fillWidth: true
                    implicitHeight: resultLabel.implicitHeight + 24
                    color: panel.theme.surface
                    radius: panel.theme.radiusMedium
                    border.width: 1
                    border.color: panel.theme.outline
                    Text {
                        id: resultLabel
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        text: panel.restartRequired ? "Restored. Restart Omarchy Shell before editing settings." : panel.configMessage
                        color: panel.configError ? panel.theme.danger : panel.restartRequired ? panel.theme.warning : panel.theme.foreground
                        wrapMode: Text.WrapAnywhere
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    LocusDivider { theme: panel.theme }
    RowLayout {
        Layout.fillWidth: true
        LocusButton {
            theme: panel.theme
            text: "←  Back"
            enabled: !configProcess.running
            onClicked: panel.backRequested()
        }
        Item { Layout.fillWidth: true }
        LocusButton {
            theme: panel.theme
            visible: panel.activeTab === "appearance" || panel.activeTab === "window" || panel.activeTab === "data"
            text: "Reset Locus appearance"
            variant: "ghost"
            enabled: panel.editable
            onClicked: panel.theme.resetAppearance()
        }
    }
    Shortcut {
        sequence: "Escape"
        enabled: panel.visible && !configProcess.running
        onActivated: panel.backRequested()
    }
}
