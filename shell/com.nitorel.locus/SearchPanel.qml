pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

ColumnLayout {
    id: panel

    required property LocusTheme theme

    signal backRequested()
    signal sessionRejected(string state, string subject)
    signal openRequested(string source)

    property string accountSubject: ""
    required property bool accessReady
    required property int sessionGeneration
    property int requestSessionGeneration: -1
    property string sourceFilter: "all"
    property string responseText: ""
    property string statusMessage: ""
    property var results: []
    property var sourceStates: ({})
    property bool saving: false
    property int selected: -1
    property int generation: 0
    property string openId: ""

    spacing: 12

    function focusEditor() {
        queryField.forceActiveFocus()
    }

    function reset() {
        generation++
        results = []
        sourceStates = ({})
        selected = -1
        queryField.clear()
        statusMessage = ""
    }

    function search() {
        if (!accessReady)
            return

        let query = queryField.text.trim()

        if (saving || !accountSubject || !query)
            return

        results = []
        sourceStates = ({})
        selected = -1
        responseText = ""

        worker.requestGeneration = generation
        worker.payload = JSON.stringify({
            subject: accountSubject,
            query: query,
            source: sourceFilter
        })

        saving = true
        statusMessage = "Searching..."
        worker.stdinEnabled = true
        requestSessionGeneration = sessionGeneration
        worker.running = true
    }

    function activate(index) {
        if (!accessReady)
            return

        if (saving || !accountSubject ||
            index < 0 || index >= results.length)
            return

        openRequested(results[index].source)
    }

    // Results open in place; the app is only a button away.
    function toggle(index) {
        if (index < 0 || index >= results.length)
            return

        const id = results[index].id
        openId = openId === id ? "" : id
    }

    function moveSelection(delta) {
        if (!results.length)
            return

        selected = Math.max(0, Math.min(
            results.length - 1, selected + delta
        ))

        resultList.positionViewAtIndex(
            selected, ListView.Contain
        )
    }

    onAccountSubjectChanged: reset()

    onVisibleChanged: {
        if (!visible)
            reset()
    }

    Process {
        id: worker

        property string payload: ""
        property int requestGeneration: 0

        command: [
            "bash", "-c",
            'exec "locus-mcp" knowledge-search'
        ]

        stdinEnabled: false

        onStarted: {
            write(payload)
            stdinEnabled = false
        }

        stdout: StdioCollector {
            onStreamFinished: panel.responseText = text
        }

        onExited: function(exitCode, exitStatus) {
            stdinEnabled = false
            panel.saving = false

            if (panel.requestSessionGeneration !== panel.sessionGeneration) {
                panel.statusMessage = "Session changed. Previous response ignored."
                return
            }


            let raw = panel.responseText
            panel.responseText = ""

            let sent = JSON.parse(payload)
            payload = ""

            if (!panel.visible ||
                requestGeneration !== panel.generation ||
                sent.subject !== panel.accountSubject)
                return

            let result

            try {
                result = JSON.parse(raw)
            } catch (e) {
                panel.statusMessage = "Invalid response."
                return
            }

            if (exitCode === 0 &&
                (result.state === "ready" ||
                 result.state === "partial") &&
                Array.isArray(result.results)) {

                panel.results = result.results
                panel.sourceStates = result.sources || ({})
                panel.selected = result.results.length ? 0 : -1

                panel.statusMessage =
                    result.results.length + " results" +
                    (result.state === "partial"
                        ? " · Some sources unavailable" : "")

                return
            }

            if (["reauth_required", "account_mismatch", "logout_pending"].indexOf(result.state) >= 0) {
                panel.sessionRejected(result.state, sent.subject)
                return
            }

            if (result.state === "busy" ||
                result.state === "offline") {
                panel.statusMessage = result.state === "busy"
                    ? "Session busy. Retry shortly."
                    : "Connection unavailable."
                return
            }

            panel.statusMessage =
                result.state === "reauth_required"
                    ? "Sign in again."
                    : result.state === "logout_pending"
                    ? "Resolve incomplete sign-out."
                    : "Search unavailable."
        }
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Knowledge Search"
        subtitle: "Dump · Marks · Day"
        iconSource: "assets/locus.svg"
    }
    Flickable {
        id: pageScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        // The scroll bar sits in the margin, clear of the content.
        Layout.rightMargin: -14
        contentWidth: width - 14
        contentHeight: pageBody.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LocusScrollBar { theme: panel.theme }
        Column {
            id: pageBody
            width: pageScroll.contentWidth
            spacing: 10
            LocusTextField {
                theme: panel.theme
                id: queryField

                width: parent.width
                placeholderText: "Search your knowledge..."
                maximumLength: 200
                enabled: panel.accessReady && !panel.saving && !!panel.accountSubject

                color: panel.theme.foreground


                onTextEdited: {
                    panel.results = []
                    panel.sourceStates = ({})
                    panel.selected = -1
                    panel.statusMessage = ""
                }

                // Editing clears the results, so Enter then searches again.
                onAccepted: panel.results.length > 0
                    ? panel.toggle(panel.selected) : panel.search()

                Keys.onDownPressed: panel.moveSelection(1)
                Keys.onUpPressed: panel.moveSelection(-1)
            }

            Row {
                spacing: 6

                Repeater {
                    model: [
                        { key: "all", label: "All" },
                        { key: "dump", label: "Dump" },
                        { key: "marks", label: "Marks" },
                        { key: "day", label: "Day" }
                    ]

                    delegate: LocusButton {
                        theme: panel.theme
                        required property var modelData

                        text: modelData.label
                        checkable: true
                        checked: panel.sourceFilter === modelData.key
                        enabled: !panel.saving

                        onClicked: {
                            panel.sourceFilter = modelData.key
                            panel.results = []
                            panel.sourceStates = ({})
                            panel.selected = -1
                            panel.statusMessage = ""
                        }
                    }
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                text: panel.statusMessage
                color: panel.theme.muted
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            Text {
                width: parent.width

                text: Object.keys(panel.sourceStates).map(function(key) {
                    let state = panel.sourceStates[key]

                    return key.charAt(0).toUpperCase() + key.slice(1) + ": " +
                        (state.state === "ready"
                            ? state.returned + (state.more ? "+" : "")
                            : "unavailable")
                }).join("  ·  ")

                visible: text.length > 0
                color: panel.theme.muted
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            Item {
                visible: panel.results.length === 0
                width: parent.width
                height: visible ? Math.max(130, pageScroll.height - 148) : 0
                Column {
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 32)
                    spacing: 8
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        color: panel.theme.foreground
                        font.family: panel.theme.displayFamily
                        font.pixelSize: 22
                        font.weight: Font.Medium
                        text: panel.saving ? "Searching…" : !panel.accessReady ? "Verify your account" :
                            queryField.text.trim() ? "Search your knowledge" : "Find something you saved"
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        color: panel.theme.muted
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        text: panel.statusMessage || "Enter a search term and press Enter."
                    }
                }
            }

            ListView {
                id: resultList

                width: parent.width + 14
                height: panel.results.length > 0 ? Math.max(180, pageScroll.height - 148) : 0
                clip: true
                spacing: 6

                ScrollBar.vertical: LocusScrollBar { theme: panel.theme }

                model: panel.results
                currentIndex: panel.selected

                section.property: "source"
                section.delegate: Text {
                    required property string section

                    width: resultList.width - 14
                    height: 24
                    text: section.charAt(0).toUpperCase() + section.slice(1)
                    color: panel.theme.accentInk
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                delegate: Rectangle {
                    id: resultRow

                    required property var modelData
                    required property int index

                    width: resultList.width - 14
                    readonly property bool expanded: panel.openId === modelData.id
                    height: expanded ? resultText.implicitHeight + 24 : 72
                    radius: panel.theme.radiusMedium
                    border.width: 1
                    border.color: panel.selected === index
                        ? panel.theme.accent : panel.theme.outline

                    color: panel.selected === index
                        ? panel.theme.selection : panel.theme.surface

                    Column {
                        id: resultText
                        x: 12
                        y: 12
                        width: parent.width - 24
                        spacing: 4

                        Text {
                            width: parent.width
                            text: resultRow.modelData.title
                            textFormat: Text.PlainText
                            color: panel.theme.foreground
                            font.weight: Font.DemiBold
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            visible: text.length > 0
                            text: resultRow.modelData.excerpt ===
                                resultRow.modelData.title
                                ? "" : resultRow.modelData.excerpt
                            lineHeight: resultRow.expanded ? 1.2 : 1
                            textFormat: Text.PlainText
                            color: panel.theme.muted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: resultRow.expanded ? 200 : 2
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true

                        onEntered: panel.selected = resultRow.index
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.toggle(resultRow.index)
                    }
                }
            }
        }
    }
    LocusDivider { theme: panel.theme }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        LocusButton {
            theme: panel.theme
            text: "Back"
            enabled: !panel.saving
            onClicked: panel.backRequested()
        }

        Item { Layout.fillWidth: true }

        LocusButton {
            theme: panel.theme
            variant: "primary"
            text: "Search"
            enabled: panel.accessReady && !panel.saving &&
                !!panel.accountSubject &&
                !!queryField.text.trim()

            onClicked: panel.search()
        }

        LocusButton {
            theme: panel.theme
            text: "Open in Nitorel"
            enabled: panel.accessReady && !panel.saving && panel.selected >= 0

            onClicked: panel.activate(panel.selected)
        }
    }

    Shortcut {
        sequence: "Ctrl+Return"
        enabled: panel.accessReady && panel.visible && !panel.saving
        onActivated: panel.activate(panel.selected)
    }

    Keys.onEscapePressed: function(event) {
        if (!panel.saving) {
            event.accepted = true
            panel.backRequested()
        }
    }
}
