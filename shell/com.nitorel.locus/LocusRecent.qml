pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

// Saved records of one Nitorel app, readable without opening the app.
Column {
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

    Text {
        visible: recent.accessReady
        text: recent.title
        color: recent.theme.muted
        font.pixelSize: 13
        font.weight: Font.Medium
    }

    Text {
        width: parent.width
        visible: recent.accessReady && text.length > 0
        text: recent.note || (recent.items.length > 0 ? ""
            : reader.running ? "Loading…" : recent.emptyText)
        color: recent.theme.muted
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }

    Repeater {
        model: recent.items
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool expanded: recent.openId === modelData.id
            readonly property string heading:
                modelData.title || recent.moods[modelData.mood] || ""

            width: recent.width
            height: content.implicitHeight + 24
            radius: recent.theme.radiusMedium
            color: hover.containsMouse ? recent.theme.hover : recent.theme.surface
            border.width: 1
            border.color: expanded ? recent.theme.accent : recent.theme.outline
            Behavior on color { ColorAnimation { duration: 110 } }

            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: recent.openId = row.expanded ? "" : row.modelData.id
            }

            Column {
                id: content
                x: 14
                y: 12
                width: parent.width - 28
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
                    text: row.modelData.text
                    textFormat: Text.PlainText
                    color: row.heading ? recent.theme.muted : recent.theme.foreground
                    font.pixelSize: 13
                    lineHeight: 1.2
                    wrapMode: Text.Wrap
                    maximumLineCount: row.expanded ? 200 : 2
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
        }
    }
}
