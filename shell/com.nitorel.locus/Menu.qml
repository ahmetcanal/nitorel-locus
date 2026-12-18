
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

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
        Util.execDetached(command)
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
            color: Qt.rgba(0, 0, 0, 0.28)

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            Rectangle {
                id: card

                anchors.centerIn: parent
                width: Math.min(locusTheme.launcherWidth, parent.width - 32)
                height: Math.min(
                    (root.panelMode === "capture"
                        ? capturePanel.implicitHeight
                        : root.panelMode === "marks"
                        ? marksPanel.implicitHeight
                        : root.panelMode === "habit"
                        ? habitPanel.implicitHeight
                        : root.panelMode === "day"
                        ? dayPanel.implicitHeight
                        : root.panelMode === "knowledge-search"
                        ? knowledgePanel.implicitHeight
                        : root.panelMode === "settings"
                        ? settingsPanel.implicitHeight
                        : content.implicitHeight) + 48,
                    parent.height - 32
                )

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
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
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

                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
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

                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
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

                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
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

                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 24

                    onBackRequested: root.showLauncher()

                    onOpenRequested: function(source) {
                        if (["dump", "marks", "day"].indexOf(source) < 0)
                            return

                        root.close()
                        Util.execDetached("locus-launch " + source)
                    }
                }

                Flickable {
                    id: settingsScroll

                    visible: root.opened &&
                        root.panelMode === "settings"

                    anchors.fill: parent
                    anchors.margins: 24

                    contentWidth: width
                    contentHeight: settingsPanel.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        palette.highlight: locusTheme.accent
                    }

                    SettingsPanel {
                        id: settingsPanel
                        theme: locusTheme
                        width: settingsScroll.width - 12

                        onBackRequested: root.showLauncher()
                    }
                }

                Column {
                    id: content
                    visible: root.panelMode === "launcher"

                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 12

                    Item {
                        width: parent.width
                        height: 44

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 14

                        Image {
                            width: 48
                            height: 40
                            source: "assets/locus.svg"
                            fillMode: Image.PreserveAspectFit
                        }

                        Column {
                            spacing: 4

                            Text {
                                text: "nitorel.locus"
                                color: root.paper
                                font.family: "Fraunces"
                                font.pixelSize: 24
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: "A place for thought."
                                color: root.muted
                                font.pixelSize: 12
                            }
                        }

                        }

                        Profile {
                            id: accountProfile
                            theme: locusTheme
                            onSettingsRequested: root.showSettings()
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(240, parent.width * 0.42)
                            active: root.opened
                        }
                    }

                    LocusTextField {
                        theme: locusTheme
                        id: search

                        width: parent.width
                        height: 44

                        placeholderText:
                            "Search your knowledge workspace..."

                        color: root.paper
                        placeholderTextColor: root.muted
                        font.pixelSize: 15
                        leftPadding: 16

                        background: Rectangle {
                            color: root.surface
                            radius: locusTheme.radiusMedium
                            border.width: 1
                            border.color: search.activeFocus
                                ? root.accent : root.outline
                        }

                        onTextChanged: {
                            root.selected = 0
                            scroll.contentY = 0
                        }

                        Keys.onEscapePressed: root.close()


Keys.onDownPressed: root.moveSelection(0, 1)
                        Keys.onUpPressed: root.moveSelection(0, -1)

                        Keys.onLeftPressed: function(event) {
                            if (search.text.length === 0) {
                                root.moveSelection(-1, 0)
                                event.accepted = true
                            } else {
                                event.accepted = false
                            }
                        }

                        Keys.onRightPressed: function(event) {
                            if (search.text.length === 0) {
                                root.moveSelection(1, 0)
                                event.accepted = true
                            } else {
                                event.accepted = false
                            }
                        }

                        onAccepted: root.activate(root.selected)
                    }

                    Flickable {
                        id: scroll

                        width: parent.width
                        height: Math.min(
                            sections.implicitHeight,
                            Math.max(80, window.height - 250)
                        )

                        contentWidth: width
                        contentHeight: sections.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                        }

                        Column {
                            id: sections

                            width: scroll.width - 10
                            spacing: 14

                            Repeater {
                                id: sectionRepeater
                                model: [
                                    "APPLICATIONS",
                                    "WORKSPACES"
                                ]

                                delegate: Column {
                                    id: section
                                    property alias cardRepeater: cardRepeater

                                    required property string modelData

                                    property var items:
                                        root.results.filter(function(e) {
                                            return e.category === section.modelData
                                        })

                                    width: sections.width
                                    spacing: 10
                                    visible: items.length > 0

                                    Text {
                                        text: section.modelData
                                        color: root.muted
                                        font.pixelSize: 11
                                        font.letterSpacing: 1.8
                                    }

                                    Grid {
                                        id: tiles

                                        width: parent.width
                                        columns: width >= 420 ? 3 : 2
                                        spacing: 8

                                        Repeater {
                                            id: cardRepeater
                                            model: section.items

                                            delegate: Rectangle {
                                                id: tile

                                                required property var modelData

                                                property int resultIndex:
                                                    root.results.findIndex(function(entry) {
                                                        return entry.command === tile.modelData.command
                                                    })

                                                width: Math.floor(
                                                    (tiles.width -
                                                    (tiles.columns - 1) *
                                                    tiles.spacing) /
                                                    tiles.columns
                                                )

                                                height: section.modelData ===
                                                    "APPLICATIONS" ? 72 : 56

                                                radius: locusTheme.radiusMedium

                                                color: resultIndex >= 0 && root.selected === resultIndex
                                                    ? locusTheme.selection : locusTheme.surface

                                                border.width: 1

                                                border.color:
                                                    resultIndex >= 0 && root.selected === resultIndex
                                                    ? locusTheme.accent
                                                    : locusTheme.outline

                                                Column {
                                                    anchors.centerIn: parent
                                                    spacing: 6

                                                    Image {
                                                        anchors.horizontalCenter:
                                                            parent.horizontalCenter

                                                        width: section.modelData ===
                                                            "APPLICATIONS" ? 46 : 30

                                                        height: width

                                                        source: "assets/" +
                                                            tile.modelData.icon + (tile.modelData.icon.endsWith(".webp") ? "" : ".svg")

                                                        fillMode:
                                                            Image.PreserveAspectFit
                                                    }

                                                    Text {
                                                        width: tile.width - 16

                                                        text: tile.modelData.name
                                                        color: root.paper
                                                        font.pixelSize: 13
                                                        font.weight: Font.Medium

                                                        horizontalAlignment:
                                                            Text.AlignHCenter

                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Text {
                                                    anchors.top: parent.top
                                                    anchors.right: parent.right
                                                    anchors.margins: 8

                                                    visible:
                                                        locusTheme.showShortcuts && tile.modelData.shortcut !== ""

                                                    text: tile.modelData.shortcut
                                                    color: locusTheme.shortcut
                                                    font.pixelSize: 10
                                                    font.weight: Font.Normal
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    hoverEnabled: true

                                                    onEntered:
                                                        {
                                                            if (tile.resultIndex >= 0)
                                                                root.selected = tile.resultIndex
                                                        }

                                                    onClicked:
                                                        root.activate(tile.resultIndex)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: root.results.length === 0
                        text: "No matching applications or spaces"
                        color: root.muted
                        font.pixelSize: 13
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: root.outline
                    }

                    Text {
                        text: "↑ ↓ ← → Navigate    ↵ Open    Esc Close     ·     Nitorel Locus"
                        color: root.muted
                        font.pixelSize: 12
                    }
                }
            }
        }
    }
}
