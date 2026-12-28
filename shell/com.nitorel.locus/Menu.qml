
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons

Item {
    id: root

    LocusTheme {
        id: locusTheme
    }

    function showSettings() {
        panelMode = "settings"
        Qt.callLater(function() {
            settingsPanel.forceActiveFocus()
        })
    }

    property var shell: null
    property var manifest: null
    property var pluginRegistry: null
    property var barWidgetRegistry: null
    property string omarchyPath: ""
    property bool opened: false
    property int selected: 0
    property string panelMode: "launcher"

    function showCapture() {
        panelMode = "capture"
        Qt.callLater(function() {
            capturePanel.focusEditor()
        })
    }

    function showMarks() {
        panelMode = "marks"
        Qt.callLater(function() {
            marksPanel.focusEditor()
        })
    }

    function showHabit() {
        panelMode = "habit"
        Qt.callLater(function() {
            habitPanel.focusEditor()
        })
    }

    function showDay() {
        panelMode = "day"
        Qt.callLater(function() {
            dayPanel.focusEditor()
        })
    }

    function showKnowledgeSearch() {
        panelMode = "knowledge-search"
        Qt.callLater(function() {
            knowledgePanel.focusEditor()
        })
    }

    function showLauncher() {
        panelMode = "launcher"
        Qt.callLater(function() {
            search.forceActiveFocus()
        })
    }

    readonly property color ink: locusTheme.background
    readonly property color surface: locusTheme.surface
    readonly property color paper: locusTheme.foreground
    readonly property color accent: locusTheme.accent
    readonly property color muted: locusTheme.muted
    readonly property color outline: locusTheme.outline

    property var entries: []
    property string catalogState: "loading"

    function reloadCatalog() {
        if (!catalogProcess.running)
            catalogProcess.running = true
    }

    Component.onCompleted: reloadCatalog()

    Process {
        id: catalogProcess

        command: [
            "bash", "-c",
            'exec "locus-catalog"'
        ]

        stdout: StdioCollector {
            id: catalogOutput
        }

        onExited: function(exitCode, exitStatus) {
            try {
                if (exitCode !== 0)
                    throw new Error("Catalog process failed")

                const data = JSON.parse(catalogOutput.text)

                if (!Array.isArray(data) || data.length === 0)
                    throw new Error("Invalid catalog")

                root.entries = data
                root.catalogState = "ready"

                console.log("LOCUS_CATALOG",
                            "state=ready",
                            "entries=" + data.length)
            } catch (error) {
                root.catalogState = "error"
                console.warn("LOCUS_CATALOG", "state=error")
            }
        }
    }

    property var results: entries.filter(function(e) {
        return (e.name + " " + e.detail)
            .toLowerCase()
            .includes(search.text.toLowerCase().trim())
    })


    function visibleCards() {
        var cards = []

        for (var s = 0; s < sectionRepeater.count; s++) {
            var section = sectionRepeater.itemAt(s)

            if (!section || !section.visible)
                continue

            var repeater = section.cardRepeater

            for (var i = 0; i < repeater.count; i++) {
                var tile = repeater.itemAt(i)

                if (!tile || tile.resultIndex < 0)
                    continue

                var point = tile.mapToItem(
                    sections,
                    tile.width / 2,
                    tile.height / 2
                )

                cards.push({
                    index: tile.resultIndex,
                    x: point.x,
                    y: point.y,
                    item: tile
                })
            }
        }

        return cards
    }

    function moveSelection(dx, dy) {
        var cards = visibleCards()

        if (cards.length === 0)
            return

        var current = cards.find(function(card) {
            return card.index === selected
        })

        if (!current) {
            selected = cards[0].index
            return
        }

        var best = null
        var bestScore = Infinity

        for (var i = 0; i < cards.length; i++) {
            var candidate = cards[i]
            var x = candidate.x - current.x
            var y = candidate.y - current.y

            var forward = x * dx + y * dy
            var lateral = Math.abs(x * dy - y * dx)

            if (forward <= 1)
                continue

            if (dx !== 0 && lateral > 10)
                continue

            var score = forward + lateral * 3

            if (score < bestScore) {
                bestScore = score
                best = candidate
            }
        }

        if (!best)
            return

        selected = best.index

        var point = best.item.mapToItem(
            sections, 0, 0
        )

        if (point.y < scroll.contentY) {
            scroll.contentY = Math.max(0, point.y)
        } else if (
            point.y + best.item.height >
            scroll.contentY + scroll.height
        ) {
            scroll.contentY = Math.min(
                Math.max(0, scroll.contentHeight - scroll.height),
                point.y + best.item.height - scroll.height
            )
        }
    }

    function open(payloadJson) {
        panelMode = "launcher"

        search.text = ""
        selected = 0
        opened = true
        Qt.callLater(function() {
            search.forceActiveFocus()
        })
    }

    function close() {
        if (capturePanel.saving || marksPanel.saving ||
            habitPanel.saving || dayPanel.saving || knowledgePanel.saving)
            return
        opened = false
    }

    function ping() {
        return "ok"
    }

    function activate(index) {
        if (index < 0 || index >= results.length)
            return

        var command = results[index].command

        if (results[index].action === "capture") {
            showCapture()
            return
        }

        if (results[index].action === "save-mark") {
            showMarks()
            return
        }

        if (results[index].action === "habit-panel") {
            showHabit()
            return
        }

        if (results[index].action === "day-panel") {
            showDay()
            return
        }

        if (results[index].action === "knowledge-search") {
            showKnowledgeSearch()
            return
        }

        close()
        Commons.Util.execDetached(command)
    }

    PanelWindow {
        id: window

        visible: root.opened
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        exclusionMode: ExclusionMode.Ignore

        WlrLayershell.namespace: "nitorel-locus"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus:
            WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, locusTheme.backdropDim)

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            Rectangle {
                id: card

                anchors.centerIn: parent
                width: Math.max(0, Math.min(locusTheme.launcherWidth, parent.width - 32))
                height: Math.max(0, Math.min(locusTheme.launcherHeight, parent.height - 32))
                clip: true

                radius: locusTheme.radiusLarge
                color: Qt.rgba(
                    root.ink.r,
                    root.ink.g,
                    root.ink.b,
                    locusTheme.panelOpacity
                )
                border.width: 1
                border.color: root.outline

                MouseArea {
                    anchors.fill: parent
                }

                CapturePanel {

                    theme: locusTheme
                    id: capturePanel
                    accountSubject: accountProfile.accountSubject
                    accessReady: accountProfile.accessReady
                    sessionGeneration: accountProfile.sessionGeneration
                    onSessionRejected: function(state, subject) {
                        accountProfile.rejectSession(state, subject)
                    }
                    visible: root.panelMode === "capture"
                    anchors.fill: parent
                    anchors.margins: 24
                    onBackRequested: root.showLauncher()
                    onSaved: root.close()
                }

                MarksPanel {

                    theme: locusTheme
                    id: marksPanel
                    accountSubject: accountProfile.accountSubject
                    accessReady: accountProfile.accessReady
                    sessionGeneration: accountProfile.sessionGeneration
                    onSessionRejected: function(state, subject) {
                        accountProfile.rejectSession(state, subject)
                    }

                    visible: root.panelMode === "marks"

                    anchors.fill: parent
                    anchors.margins: 24

                    onBackRequested: root.showLauncher()
                    onSaved: root.close()
                }

                HabitPanel {

                    theme: locusTheme
                    id: habitPanel
                    accountSubject: accountProfile.accountSubject
                    accessReady: accountProfile.accessReady
                    sessionGeneration: accountProfile.sessionGeneration
                    onSessionRejected: function(state, subject) {
                        accountProfile.rejectSession(state, subject)
                    }

                    visible: root.opened && root.panelMode === "habit"

                    anchors.fill: parent
                    anchors.margins: 24

                    onBackRequested: root.showLauncher()
                }

                DayPanel {

                    theme: locusTheme
                    id: dayPanel
                    accountSubject: accountProfile.accountSubject
                    accessReady: accountProfile.accessReady
                    sessionGeneration: accountProfile.sessionGeneration
                    onSessionRejected: function(state, subject) {
                        accountProfile.rejectSession(state, subject)
                    }

                    visible: root.opened && root.panelMode === "day"

                    anchors.fill: parent
                    anchors.margins: 24

                    onBackRequested: root.showLauncher()
                }

                SearchPanel {

                    theme: locusTheme
                    id: knowledgePanel

                    accountSubject: accountProfile.accountSubject
                    accessReady: accountProfile.accessReady
                    sessionGeneration: accountProfile.sessionGeneration
                    onSessionRejected: function(state, subject) {
                        accountProfile.rejectSession(state, subject)
                    }

                    visible: root.opened &&
                        root.panelMode === "knowledge-search"

                    anchors.fill: parent
                    anchors.margins: 24

                    onBackRequested: root.showLauncher()

                    onOpenRequested: function(source) {
                        if (["dump", "marks", "day"].indexOf(source) < 0)
                            return

                        root.close()
                        Commons.Util.execDetached("locus-launch " + source)
                    }
                }

                SettingsPanel {
                    id: settingsPanel
                    theme: locusTheme
                    visible: root.opened && root.panelMode === "settings"
                    anchors.fill: parent
                    anchors.margins: 24
                    onBackRequested: root.showLauncher()
                }

                ColumnLayout {
                    id: content
                    visible: root.panelMode === "launcher"
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        LocusPageHeader {
                            theme: locusTheme
                            title: "nitorel.locus"
                            subtitle: ""
                            iconSource: "assets/locus.svg"
                        }
                        Profile {
                            id: accountProfile
                            theme: locusTheme
                            Layout.preferredWidth: Math.min(192, content.width * 0.36)
                            Layout.preferredHeight: 40
                            active: root.opened
                            onSettingsRequested: root.showSettings()
                        }
                        LocusButton {
                            theme: locusTheme
                            text: "Settings"
                            variant: "ghost"
                            onClicked: root.showSettings()
                        }
                    }

                    LocusTextField {
                        id: search
                        theme: locusTheme
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        placeholderText: "Search apps and workspaces"
                        font.pixelSize: 15
                        leftPadding: 15
                        onTextChanged: {
                            root.selected = 0
                            scroll.contentY = 0
                        }
                        Keys.onEscapePressed: root.close()
                        Keys.onDownPressed: root.moveSelection(0, 1)
                        Keys.onUpPressed: root.moveSelection(0, -1)
                        Keys.onLeftPressed: function(event) {
                            if (text.length === 0) {
                                root.moveSelection(-1, 0)
                                event.accepted = true
                            } else event.accepted = false
                        }
                        Keys.onRightPressed: function(event) {
                            if (text.length === 0) {
                                root.moveSelection(1, 0)
                                event.accepted = true
                            } else event.accepted = false
                        }
                        onAccepted: root.activate(root.selected)
                    }

                    Flickable {
                        id: scroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: width
                        contentHeight: sections.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            palette.highlight: locusTheme.accent
                        }
                        Column {
                            id: sections
                            width: Math.max(0, scroll.width - 8)
                            spacing: 16
                            Repeater {
                                id: sectionRepeater
                                model: ["APPLICATIONS", "WORKSPACES"]
                                delegate: Column {
                                    id: section
                                    required property string modelData
                                    property alias cardRepeater: cardRepeater
                                    property var items: root.results.filter(e => e.category === section.modelData)
                                    visible: items.length > 0
                                    width: sections.width
                                    spacing: 8
                                    Text {
                                        text: section.modelData === "APPLICATIONS" ? "Applications" : "Workspaces"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: root.muted
                                    }
                                    Grid {
                                        id: tiles
                                        width: parent.width
                                        columns: width >= 620 ? 3 : 2
                                        spacing: 8
                                        Repeater {
                                            id: cardRepeater
                                            model: section.items
                                            delegate: Rectangle {
                                                id: tile
                                                required property var modelData
                                                property int resultIndex: root.results.findIndex(e => e.command === tile.modelData.command)
                                                readonly property bool current: resultIndex >= 0 && root.selected === resultIndex
                                                width: Math.floor((tiles.width - (tiles.columns - 1)*tiles.spacing)/tiles.columns)
                                                height: Math.max(62, Math.min(92, Math.floor((scroll.height - 96)/5)))
                                                radius: locusTheme.radiusMedium
                                                color: current ? locusTheme.selection : pointer.containsMouse ? locusTheme.hover : locusTheme.surface
                                                border.width: 1
                                                border.color: current ? locusTheme.accent : locusTheme.outline
                                                Row {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 11
                                                    anchors.rightMargin: 12
                                                    spacing: 8
                                                    Image {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 34; height: 34
                                                        source: "assets/" + tile.modelData.icon + (tile.modelData.icon.endsWith(".webp") ? "" : ".svg")
                                                        fillMode: Image.PreserveAspectFit
                                                        mipmap: true
                                                    }
                                                    Column {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: Math.max(0, parent.width - 46 - (hint.visible ? hint.width+6 : 0))
                                                        spacing: 3
                                                        Text {
                                                            width: parent.width
                                                            text: tile.modelData.name
                                                            textFormat: Text.PlainText
                                                            color: root.paper
                                                            font.pixelSize: 13
                                                            font.weight: Font.DemiBold
                                                            elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            width: parent.width
                                                            visible: text.length > 0 && tile.height >= 66
                                                            text: tile.modelData.detail || ""
                                                            textFormat: Text.PlainText
                                                            color: root.muted
                                                            font.pixelSize: 11
                                                            elide: Text.ElideRight
                                                            maximumLineCount: 1
                                                        }
                                                    }
                                                    Text {
                                                        id: hint
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        visible: locusTheme.showShortcuts && !!tile.modelData.shortcut
                                                        text: tile.modelData.shortcut || ""
                                                        font.pixelSize: 10
                                                        color: locusTheme.shortcut
                                                    }
                                                }
                                                MouseArea {
                                                    id: pointer
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onEntered: if (tile.resultIndex >= 0) root.selected = tile.resultIndex
                                                    onClicked: root.activate(tile.resultIndex)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: root.results.length === 0
                            color: root.muted
                            text: root.catalogState === "loading" ? "Loading…" :
                                  root.catalogState === "error" ? "Catalog unavailable" : "No matching results"
                            font.pixelSize: 14
                        }
                    }
                    LocusDivider { theme: locusTheme }
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: locusTheme.showShortcuts ? "↑ ↓ ← →  Navigate     ↵  Open     Esc  Close" : ""
                            color: locusTheme.shortcut
                            font.pixelSize: 11
                        }
                        Text {
                            text: root.results.length + " items"
                            color: root.muted
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
