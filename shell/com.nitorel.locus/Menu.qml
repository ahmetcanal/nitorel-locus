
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

    function showAgents() {
        panelMode = "agents"
        Qt.callLater(function() {
            agentsPanel.focusEditor()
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

                // Same order as on screen, so the first tile is selected first.
                // Array.sort is not stable in QML, so concatenate instead.
                root.entries = root.groups.reduce((list, group) => list.concat(
                    data.filter(entry => root.groupOf(entry) === group.key)), [])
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

    // Panels that open in place come first; the rest leave Locus.
    readonly property var groups: [
        { key: "quick", title: "Open here" },
        { key: "apps", title: "Launch" },
        { key: "spaces", title: "Workspaces" }
    ]

    function groupOf(entry) {
        return entry.category === "WORKSPACES" ? "spaces"
            : entry.action === "launch" ? "apps" : "quick"
    }

    Process {
        id: sceneReader
        command: ["locus-scene", "list"]
        stdout: StdioCollector { id: sceneOutput }
        onExited: function(exitCode, exitStatus) {
            try {
                const current = JSON.parse(sceneOutput.text).current
                if (exitCode === 0 && current)
                    locusTheme.sceneId = current
            } catch (error) {
                console.warn("LOCUS_SCENE", "state=unavailable")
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
        hint = ""
        selected = 0
        opened = true
        if (!sceneReader.running)
            sceneReader.running = true
        Qt.callLater(function() {
            search.forceActiveFocus()
        })
    }

    function close() {
        if (capturePanel.saving || marksPanel.saving ||
            habitPanel.saving || dayPanel.saving || knowledgePanel.saving || agentsPanel.busy)
            return
        opened = false
    }

    // Continue in the Nitorel app or, on request, in the default browser.
    function leave(app, web) {
        close()
        // A save in progress keeps Locus open.
        if (!opened)
            Commons.Util.execDetached("locus-launch " + app + (web ? " --web" : ""))
    }

    // The app behind the open page.
    readonly property string pageApp: ({
        capture: "dump", marks: "marks", habit: "habit", day: "day"
    })[panelMode] || ""

    // Explains the button under the pointer.
    property string hint: ""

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

        if (results[index].action === "agents-panel") {
            showAgents()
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

                // Eases in on open; closing stays immediate.
                opacity: root.opened ? 1 : 0
                scale: root.opened ? 1 : 0.97
                Behavior on opacity {
                    enabled: root.opened && !Commons.Style.reduceMotion
                    NumberAnimation { duration: 140 }
                }
                Behavior on scale {
                    enabled: root.opened && !Commons.Style.reduceMotion
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                MouseArea {
                    anchors.fill: parent
                }

                LocusSceneStrip {
                    theme: locusTheme
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 8
                    height: root.panelMode === "launcher" ? 176 : 80
                    Behavior on height {
                        enabled: root.opened && !Commons.Style.reduceMotion
                        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                    }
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
                    shown: root.opened && visible
                    onLinkOpened: root.close()
                    anchors.fill: parent
                    anchors.margins: 24
                    onBackRequested: root.showLauncher()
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
                    shown: root.opened && visible
                    onLinkOpened: root.close()

                    anchors.fill: parent
                    anchors.margins: 24

                    onBackRequested: root.showLauncher()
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
                    shown: visible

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

                        root.leave(source, false)
                    }
                }

                AgentsPanel {
                    id: agentsPanel
                    theme: locusTheme
                    visible: root.opened && root.panelMode === "agents"
                    anchors.fill: parent
                    anchors.margins: 24
                    onBackRequested: root.showLauncher()
                }

                SettingsPanel {
                    id: settingsPanel
                    theme: locusTheme
                    visible: root.opened && root.panelMode === "settings"
                    anchors.fill: parent
                    anchors.margins: 24
                    onBackRequested: root.showLauncher()
                }

                Row {
                    visible: root.pageApp !== ""
                    z: 2
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 30
                    anchors.rightMargin: 24
                    spacing: 6
                    LocusLinkButton {
                        theme: locusTheme
                        glass: true
                        text: "App"
                        appName: root.pageApp
                        onClicked: root.leave(root.pageApp, false)
                    }
                    LocusLinkButton {
                        theme: locusTheme
                        glass: true
                        web: true
                        text: "Web"
                        appName: root.pageApp
                        onClicked: root.leave(root.pageApp, true)
                    }
                }

                LocusSignIn {
                    theme: locusTheme
                    z: 1
                    visible: ["capture", "marks", "habit", "day",
                              "knowledge-search"].indexOf(root.panelMode) >= 0 &&
                        ["signed_out", "reauth_required"].indexOf(
                            accountProfile.sessionState) >= 0
                    anchors.fill: parent
                    anchors.topMargin: 92
                    anchors.margins: 8
                    radius: Math.max(8, locusTheme.radiusLarge - 8)
                    onSignInRequested: accountProfile.run("login")
                    onBackRequested: root.showLauncher()
                }

                ColumnLayout {
                    id: content
                    visible: root.panelMode === "launcher"
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        LocusPageHeader {
                            theme: locusTheme
                            gap: 0
                            title: "nitorel.locus"
                            iconSource: "assets/locus.svg"
                        }
                        Profile {
                            id: accountProfile
                            theme: locusTheme
                            Layout.preferredWidth: Math.min(176, content.width * 0.34)
                            Layout.preferredHeight: 42
                            active: root.opened
                            onSettingsRequested: root.showSettings()
                            onBrowserRequested: root.close()
                        }
                        LocusButton {
                            theme: locusTheme
                            Layout.preferredHeight: 42
                            text: "Settings"
                            variant: "glass"
                            onClicked: root.showSettings()
                        }
                    }

                    LocusTextField {
                        id: search
                        theme: locusTheme
                        Layout.fillWidth: true
                        Layout.topMargin: 34
                        Layout.preferredHeight: 54
                        placeholderText: "Search apps and workspaces"
                        font.pixelSize: 17
                        leftPadding: 18
                        color: locusTheme.heroInk
                        placeholderTextColor: locusTheme.heroMuted
                        background: Rectangle {
                            radius: locusTheme.radiusMedium
                            color: locusTheme.heroGlass
                            border.width: 1
                            border.color: search.text.length > 0
                                ? locusTheme.accent : locusTheme.heroLine
                        }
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
                        // Ctrl opens the selected card in the app, Shift on the web.
                        Keys.onReturnPressed: function(event) {
                            const entry = root.results[root.selected]
                            const app = event.modifiers & Qt.ControlModifier
                            const web = event.modifiers & Qt.ShiftModifier
                            if ((app || web) && entry && entry.links)
                                root.leave(entry.id, !app)
                            else
                                root.activate(root.selected)
                        }
                        Keys.onEnterPressed: root.activate(root.selected)
                    }

                    Flickable {
                        id: scroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 40
                        clip: true
                        // The scroll bar sits in the margin, clear of the tiles.
                        Layout.rightMargin: -14
                        contentWidth: width - 14
                        contentHeight: sections.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: LocusScrollBar { theme: locusTheme }

                        // Height left for tiles after three titles and two gaps.
                        readonly property real room: height - 3 * 26 - 2 * 18
                        readonly property bool narrow: width < 620
                        // Launch stays on one row: the heights below leave no room for a second.
                        readonly property int appColumns: Math.max(2, root.entries.filter(
                            entry => root.groupOf(entry) === "apps").length)

                        Column {
                            id: sections
                            width: scroll.contentWidth
                            spacing: 18
                            Repeater {
                                id: sectionRepeater
                                model: root.groups
                                delegate: Column {
                                    id: section
                                    required property var modelData
                                    property alias cardRepeater: cardRepeater
                                    readonly property string kind: modelData.key
                                    property var items: root.results.filter(
                                        entry => root.groupOf(entry) === section.kind)
                                    visible: items.length > 0
                                    width: sections.width
                                    spacing: 9
                                    Text {
                                        height: 17
                                        text: section.modelData.title
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: root.muted
                                    }
                                    Grid {
                                        id: tiles
                                        width: parent.width
                                        columns: section.kind === "quick" ? Math.max(1, root.entries.filter(
                                            entry => root.groupOf(entry) === "quick").length)
                                            : section.kind === "apps" ? scroll.appColumns : 6
                                        spacing: 8
                                        readonly property int tileHeight: Math.round(
                                            section.kind === "quick"
                                            ? Math.max(100, Math.min(190, scroll.room * 0.41))
                                            : section.kind === "apps"
                                            ? Math.max(54, Math.min(84, scroll.room * 0.21))
                                            : Math.max(88, Math.min(170, scroll.room * 0.36)))
                                        Repeater {
                                            id: cardRepeater
                                            model: section.items
                                            delegate: Rectangle {
                                                id: tile
                                                required property var modelData
                                                property int resultIndex: root.results.findIndex(e => e.id === tile.modelData.id)
                                                readonly property bool current: resultIndex >= 0 && root.selected === resultIndex
                                                width: Math.floor((tiles.width - (tiles.columns - 1)*tiles.spacing)/tiles.columns)
                                                height: tiles.tileHeight
                                                radius: locusTheme.radiusMedium
                                                color: current ? locusTheme.selection : locusTheme.surface
                                                border.width: current ? 2 : 1
                                                border.color: current ? locusTheme.accent : locusTheme.outline
                                                Behavior on color { ColorAnimation { duration: 110 } }

                                                Accessible.role: Accessible.Button
                                                Accessible.name: modelData.name
                                                Accessible.description: modelData.detail || ""

                                                // Quick actions: artwork above the name.
                                                Image {
                                                    visible: section.kind !== "spaces"
                                                    x: scroll.narrow ? 10 : 13
                                                    y: section.kind === "quick" ? 13 : (tile.height - height) / 2
                                                    width: section.kind === "quick"
                                                        ? Math.max(18, Math.min(68, tile.height * 0.40,
                                                            (tile.width - (tile.modelData.links ? 49 : 24)) / 1.08))
                                                        : scroll.narrow ? 26 : 32
                                                    height: width
                                                    source: visible ? "assets/" + tile.modelData.icon + (tile.modelData.icon.endsWith(".webp") ? "" : ".svg") : ""
                                                    fillMode: Image.PreserveAspectFit
                                                    mipmap: true
                                                    scale: tile.current ? 1.08 : 1
                                                    Behavior on scale {
                                                        enabled: !Commons.Style.reduceMotion
                                                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                                                    }
                                                }
                                                // Workspaces: the number is the shortcut.
                                                Text {
                                                    visible: section.kind === "spaces"
                                                    x: scroll.narrow ? 10 : 13
                                                    y: 9
                                                    text: tile.modelData.shortcut === "0" ? "10" : tile.modelData.shortcut
                                                    color: locusTheme.legible(tile.modelData.color)
                                                    font.family: locusTheme.displayFamily
                                                    font.weight: Font.Medium
                                                    font.pixelSize: Math.min(44, tile.height * 0.34)
                                                    font.letterSpacing: -1
                                                }
                                                Column {
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.leftMargin: section.kind === "apps"
                                                        ? (scroll.narrow ? 42 : 55) : scroll.narrow ? 10 : 13
                                                    // Names beside the link buttons stay clear of them.
                                                    anchors.rightMargin: section.kind === "apps" &&
                                                        tile.modelData.links === true ? 37 : 5
                                                    anchors.bottom: section.kind === "apps" ? undefined : parent.bottom
                                                    anchors.bottomMargin: 12
                                                    anchors.verticalCenter: section.kind === "apps" ? parent.verticalCenter : undefined
                                                    spacing: 1
                                                    Text {
                                                        width: parent.width
                                                        text: tile.modelData.name
                                                        textFormat: Text.PlainText
                                                        color: root.paper
                                                        font.pixelSize: scroll.narrow ? 12 : 14
                                                        font.weight: Font.DemiBold
                                                        lineHeight: 1.05
                                                        wrapMode: section.kind === "spaces" ? Text.NoWrap : Text.WordWrap
                                                        maximumLineCount: section.kind === "spaces" ? 1 : 2
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        visible: section.kind === "spaces" && !scroll.narrow
                                                        text: tile.modelData.detail || ""
                                                        textFormat: Text.PlainText
                                                        color: root.muted
                                                        font.pixelSize: 11
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    // Follow the pointer only once it moves: a tile that
                                                    // opens under a resting pointer must not take over.
                                                    property point origin: Qt.point(-1, -1)
                                                    onEntered: origin = Qt.point(-1, -1)
                                                    onPositionChanged: function(mouse) {
                                                        const at = mapToItem(card, mouse.x, mouse.y)
                                                        if (origin.x >= 0 && (at.x !== origin.x || at.y !== origin.y) && tile.resultIndex >= 0)
                                                            root.selected = tile.resultIndex
                                                        origin = Qt.point(at.x, at.y)
                                                    }
                                                    onClicked: root.activate(tile.resultIndex)
                                                }
                                                // The card opens here; these leave Locus.
                                                Column {
                                                    id: links
                                                    visible: tile.modelData.links === true
                                                    // Launch tiles are short, so the pair is centered and tighter.
                                                    readonly property bool tight: section.kind === "apps"
                                                    y: tight ? (tile.height - height) / 2 : 7
                                                    anchors.right: parent.right
                                                    anchors.rightMargin: 7
                                                    spacing: tight ? 0 : 2
                                                    Repeater {
                                                        model: [false, true]
                                                        delegate: LocusLinkButton {
                                                            required property bool modelData
                                                            theme: locusTheme
                                                            web: modelData
                                                            height: links.tight
                                                                ? Math.min(28, (tile.height - 6) / 2) : 28
                                                            appName: tile.modelData.name
                                                            onHoveredChanged: {
                                                                if (hovered)
                                                                    root.hint = hint
                                                                else if (root.hint === hint)
                                                                    root.hint = ""
                                                            }
                                                            onClicked: root.leave(tile.modelData.id, web)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: scroll.height * 0.36
                            visible: root.results.length === 0
                            color: root.muted
                            text: root.catalogState === "loading" ? "Loading…" :
                                  root.catalogState === "error" ? "The app list could not be read. Reopen Locus to try again." :
                                  "Nothing matches “" + search.text.trim() + "”"
                            textFormat: Text.PlainText
                            font.pixelSize: 15
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 14
                        Layout.preferredHeight: 24
                        spacing: 14
                        // Describes the selected tile, so tiles can stay short.
                        Text {
                            Layout.fillWidth: true
                            text: root.hint ? root.hint : root.results[root.selected]
                                ? root.results[root.selected].detail || "" : ""
                            textFormat: Text.PlainText
                            color: root.muted
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                        LocusKey {
                            visible: locusTheme.showShortcuts
                            theme: locusTheme
                            keys: "↵"
                            label: "Open"
                        }
                        LocusKey {
                            visible: locusTheme.showShortcuts
                            theme: locusTheme
                            keys: "Esc"
                            label: "Close"
                        }
                    }
                }
            }
        }
    }
}
