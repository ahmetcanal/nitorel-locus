pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

// Saved records of one Nitorel app, readable without opening the app.
ColumnLayout {
    id: recent

    required property LocusTheme theme
    // "dump", "marks" or "day"
    required property string source
    property string title: ""
    property string emptyText: ""
    property bool active: false
    property bool accessReady: false
    property string accountSubject: ""
    property int sessionGeneration: 0

    property var items: []
    property string note: ""
    property string openId: ""
    property bool reload: false

    signal sessionRejected(string state, string subject)
    signal linkOpened()

    readonly property var moods: ({
        toprak: "Toprak", su: "Su", denge: "Denge",
        ruzgar: "Rüzgar", ates: "Ateş", isik: "Işık"
    })

    spacing: 8

    function load() {
        if (!active || !accessReady || !accountSubject)
            return
        if (reader.running) {
            reload = true
            return
        }
        reader.subject = accountSubject
        reader.generation = sessionGeneration
        reader.stdinEnabled = true
        reader.running = true
    }

    onActiveChanged: Qt.callLater(load)
    onAccessReadyChanged: Qt.callLater(load)
    onAccountSubjectChanged: {
        items = []
        note = ""
        openId = ""
        Qt.callLater(load)
    }

    Process {
        id: reader
        property string subject: ""
        property int generation: 0
        command: ["bash", "-c", 'exec "locus-mcp" recent']
        stdinEnabled: false
        onStarted: {
            write(JSON.stringify({ subject: subject, source: recent.source }))
            stdinEnabled = false
        }
        stdout: StdioCollector { id: output }
        onExited: function(exitCode, exitStatus) {
            stdinEnabled = false
            const again = recent.reload
            recent.reload = false

            // A reply for another account or session is never shown.
            if (generation !== recent.sessionGeneration ||
                subject !== recent.accountSubject) {
                Qt.callLater(recent.load)
                return
            }

            let data = {}
            try {
                data = JSON.parse(output.text)
            } catch (error) {
                console.warn("LOCUS_RECENT", "response_parse_failed")
            }

            if (exitCode === 0 && data.state === "ready" &&
                Array.isArray(data.items)) {
                recent.items = data.items
                recent.note = ""
            } else if (["reauth_required", "account_mismatch",
                        "logout_pending"].indexOf(data.state) >= 0) {
                recent.sessionRejected(data.state, subject)
            } else {
                recent.note = data.state === "offline"
                    ? "No connection. Saved items will show when you are online."
                    : "Saved items could not be loaded."
            }

            if (again)
                Qt.callLater(recent.load)
        }
    }

    Process {
        id: opener
    }

    // Trailing [[links]] are shown as labels beside the text.
    function split(text) {
        const tail = text.match(/(\s*\[\[[^\]\n]+\]\])+\s*$/)
        const labels = tail
            ? tail[0].match(/[^\[\]\n]+(?=\]\])/g) : []
        const body = tail ? text.slice(0, tail.index).trim() : text
        return body ? { body: body, labels: labels }
            : { body: labels.join(", "), labels: [] }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: recent.accessReady
        spacing: 8
        Text {
            text: recent.title
            color: recent.theme.foreground
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            text: recent.items.length === 0 ? ""
                : recent.items.length + (recent.items.length === 20 ? "+" : "")
            color: recent.theme.muted
            font.pixelSize: 13
        }
    }

    Text {
        Layout.fillWidth: true
        visible: recent.accessReady && text.length > 0
        text: recent.note || (recent.items.length > 0 ? ""
            : reader.running ? "Loading…" : recent.emptyText)
        color: recent.theme.muted
        font.pixelSize: 13
        wrapMode: Text.WordWrap
    }

    Flickable {
        id: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        // The scroll bar sits in the margin, clear of the rows.
        Layout.rightMargin: -14
        clip: true
        contentWidth: width - 14
        contentHeight: sheet.height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LocusScrollBar { theme: recent.theme }

        Rectangle {
            id: sheet
            width: scroll.contentWidth
            height: rows.implicitHeight
            visible: recent.items.length > 0
            radius: recent.theme.radiusMedium
            color: recent.theme.surface
            border.width: 1
            border.color: recent.theme.outline

            Column {
                id: rows
                width: parent.width

                Repeater {
                    model: recent.items
                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool expanded: recent.openId === modelData.id
                        readonly property string heading:
                            modelData.title || recent.moods[modelData.mood] || ""
                        readonly property var parts: recent.split(modelData.text)

                        width: rows.width
                        height: Math.max(44, content.implicitHeight + 24)

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: recent.theme.radiusSmall
                            // Fades from its own color: "transparent" is black and flashes gray.
                            color: row.expanded ? recent.theme.selection
                                : hover.containsMouse ? recent.theme.hover
                                : Qt.alpha(recent.theme.hover, 0)
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }
                        Rectangle {
                            visible: row.index > 0
                            x: 14
                            width: parent.width - 28
                            height: 1
                            color: recent.theme.outline
                        }

                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: recent.openId = row.expanded ? "" : row.modelData.id
                        }

                        Column {
                            id: content
                            anchors.left: parent.left
                            anchors.right: labels.left
                            anchors.leftMargin: 14
                            anchors.rightMargin: labels.width > 0 ? 12 : 0
                            y: 12
                            spacing: 4

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: row.heading
                                textFormat: Text.PlainText
                                color: recent.theme.foreground
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                                maximumLineCount: row.expanded ? 6 : 1
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: row.parts.body
                                textFormat: Text.PlainText
                                color: row.heading ? recent.theme.muted : recent.theme.foreground
                                font.pixelSize: row.heading ? 13 : 14
                                lineHeight: row.expanded ? 1.2 : 1
                                wrapMode: Text.Wrap
                                maximumLineCount: row.expanded ? 200 : 1
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: row.expanded && text.length > 0
                                text: row.modelData.link
                                textFormat: Text.PlainText
                                color: recent.theme.muted
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            LocusButton {
                                theme: recent.theme
                                visible: row.expanded && row.modelData.link !== ""
                                text: "Open page"
                                onClicked: {
                                    opener.command = ["xdg-open", row.modelData.link]
                                    opener.running = true
                                    recent.linkOpened()
                                }
                            }
                        }

                        Row {
                            id: labels
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            y: 10
                            spacing: 6
                            Repeater {
                                model: row.parts.labels.slice(0, 2)
                                delegate: Rectangle {
                                    id: chip
                                    required property string modelData
                                    width: Math.min(130, chipText.implicitWidth + 16)
                                    height: 23
                                    radius: 7
                                    color: recent.theme.elevated
                                    Text {
                                        id: chipText
                                        anchors.centerIn: parent
                                        width: Math.min(implicitWidth, 114)
                                        text: chip.modelData
                                        textFormat: Text.PlainText
                                        color: recent.theme.muted
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
