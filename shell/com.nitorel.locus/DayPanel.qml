pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

ColumnLayout {
    id: panel

    required property LocusTheme theme

    signal backRequested()
    signal linkOpened()
    // True while this page is on screen.
    property bool shown: false
    signal sessionRejected(string state, string subject)

    property string accountSubject: ""
    required property bool accessReady
    required property int sessionGeneration
    property int requestSessionGeneration: -1
    property string draftSubject: ""
    property string draftDate: ""
    property string mood: ""
    property var pending: null
    property bool saving: false
    property int entryCount: -1
    property bool moreEntries: false
    property string statusMessage: ""
    property string responseText: ""

    readonly property bool locked: saving || pending !== null

    readonly property bool draftHidden:
        !!draftSubject && draftSubject !== accountSubject


    spacing: 12

    function today() {
        return Qt.formatDate(new Date(), "yyyy-MM-dd")
    }

    function focusEditor() {
        editor.forceActiveFocus()
    }

    function newId() {
        return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx"
            .replace(/[xy]/g, function(c) {
                let r = Math.floor(Math.random() * 16)
                return (c === "x" ? r : (r & 3) | 8)
                    .toString(16)
            })
    }

    function bindDraft() {
        if (!draftSubject && accountSubject) {
            draftSubject = accountSubject
            draftDate = today()
        }
    }

    function request(command, payload) {
        if (!accessReady)
            return

        if (saving)
            return

        worker.requestCommand = command
        worker.payload = JSON.stringify(payload)
        responseText = ""
        saving = true
        statusMessage = "Connecting..."
        worker.stdinEnabled = true
        requestSessionGeneration = sessionGeneration
        worker.running = true
    }

    function load() {
        if (!accessReady)
            return

        if (saving || pending)
            return

        entryCount = -1
        moreEntries = false

        if (!accountSubject) {
            statusMessage = "Verify your Nitorel account first."
            return
        }

        request("day-list", {
            subject: accountSubject,
            date: today()
        })
    }

    function submit() {
        if (!accessReady)
            return

        if (saving || !accountSubject)
            return

        if (pending) {
            if (pending.subject !== accountSubject) {
                statusMessage = "Account changed. Retry blocked."
                return
            }

            request("day-create", pending)
            return
        }

        if (editor.text.length > 50000) {
            statusMessage = "Entry exceeds 50000 characters."
            return
        }

        if (!editor.text.trim() && !mood)
            return

        bindDraft()

        if (draftSubject !== accountSubject) {
            statusMessage = "Draft belongs to another account."
            return
        }

        if (draftDate !== today()) {
            statusMessage = "Draft belongs to another date."
            return
        }

        pending = {
            subject: draftSubject,
            date: draftDate,
            id: newId(),
            text: editor.text,
            mood: mood || null
        }

        request("day-create", pending)
    }

    function clearDraft() {
        editor.clear()
        mood = ""
        pending = null
        draftSubject = ""
        draftDate = ""
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(load)
        else {
            entryCount = -1
            moreEntries = false
        }
    }

    onAccessReadyChanged: {
        if (accessReady && visible && !saving && !pending)
            Qt.callLater(load)
    }

    onAccountSubjectChanged: {
        entryCount = -1
        moreEntries = false

        if (visible && !saving && !pending)
            Qt.callLater(load)
    }

    Process {
        id: worker

        property string requestCommand: ""
        property string payload: ""

        command: [
            "bash", "-c",
            'exec "locus-mcp" "$1"',
            "locus", requestCommand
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


            let result = {}

            try {
                result = JSON.parse(panel.responseText)
            } catch (e) {
                panel.statusMessage = "Invalid server response."
                return
            }

            let sent = JSON.parse(payload)

            if (sent.subject !== panel.accountSubject) {
                panel.entryCount = -1
                panel.statusMessage = "Account changed."
                return
            }

            if (exitCode === 0 &&
                requestCommand === "day-list" &&
                result.state === "ready" &&
                result.date === sent.date &&
                Array.isArray(result.entries)) {

                panel.entryCount = result.entries.length
                panel.moreEntries = result.more === true
                panel.statusMessage = "Up to date"
                return
            }

            if (exitCode === 0 &&
                requestCommand === "day-create" &&
                result.state === "saved" &&
                result.id === sent.id &&
                result.date === sent.date) {

                panel.clearDraft()
                panel.load()
                recentList.load()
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
                    : "Connection unavailable. Retry when online."
                return
            }

            if (result.state === "reauth_required") {
                panel.statusMessage = "Sign in again."
                return
            }

            if (result.state === "logout_pending") {
                panel.statusMessage = "Resolve incomplete sign-out."
                return
            }

            if (result.code === "locked") {
                panel.statusMessage = "Journal is locked. Open Day."
                return
            }

            panel.statusMessage = panel.pending
                ? "Save not confirmed. Draft retained."
                : "Unable to load journal."
        }
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Nitorel Day"
        subtitle: Qt.formatDate(new Date(), "dd MMMM yyyy")
        iconSource: "assets/day.webp"
    }
    Flickable {
        id: pageScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: pageBody.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            palette.highlight: panel.theme.accent
        }
        Column {
            id: pageBody
            width: pageScroll.width
            spacing: 10
            Text {
                text: panel.entryCount < 0
                    ? "Journal status unavailable"
                    : panel.entryCount === 0
                        ? "No entries today"
                        : panel.entryCount +
                            (panel.moreEntries ? "+" : "") +
                            " entries today"

                color: panel.theme.muted
                font.pixelSize: 13
            }

            ScrollView {
                width: parent.width
                height: panel.draftHidden ? 0 : Math.max(150, pageScroll.height * 0.36)
                visible: !panel.draftHidden
                clip: true

                LocusTextArea {
                    theme: panel.theme
                    id: editor

                    placeholderText: "How was your day?"
                    wrapMode: TextEdit.Wrap
                    color: panel.theme.foreground

                    readOnly: panel.locked ||
                        !panel.accountSubject ||
                        (!!panel.draftSubject &&
                         panel.draftSubject !== panel.accountSubject)


                    onTextChanged: {
                        if (text.length > 0)
                            panel.bindDraft()
                    }

                }
            }

            Text {
                visible: !panel.draftHidden
                text: "Mood · optional"
                color: panel.theme.muted
                font.pixelSize: 12
            }

            Grid {
                width: parent.width
                visible: !panel.draftHidden
                columns: 3
                spacing: 6

                Repeater {
                    model: [
                        { key: "toprak", label: "Toprak" },
                        { key: "su", label: "Su" },
                        { key: "denge", label: "Denge" },
                        { key: "ruzgar", label: "Rüzgar" },
                        { key: "ates", label: "Ateş" },
                        { key: "isik", label: "Işık" }
                    ]

                    delegate: LocusButton {
                        theme: panel.theme
                        required property var modelData

                        width: (pageBody.width - 12) / 3
                        height: 36
                        text: modelData.label
                        checkable: true
                        checked: panel.mood === modelData.key

                        enabled: !panel.locked &&
                            !!panel.accountSubject &&
                            (!panel.draftSubject ||
                             panel.draftSubject === panel.accountSubject)

                        onClicked: {
                            panel.bindDraft()
                            panel.mood = panel.mood === modelData.key
                                ? "" : modelData.key
                        }
                    }
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                text: panel.statusMessage
                color: panel.theme.muted
                wrapMode: Text.WordWrap
                font.pixelSize: 12
            }

            LocusRecent {
                id: recentList
                theme: panel.theme
                width: parent.width
                topPadding: 8
                source: "day"
                title: "Today"
                emptyText: "Entries you write today appear here."
                active: panel.shown
                accessReady: panel.accessReady
                accountSubject: panel.accountSubject
                sessionGeneration: panel.sessionGeneration
                onSessionRejected: function(state, subject) {
                    panel.sessionRejected(state, subject)
                }
                onLinkOpened: panel.linkOpened()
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
            variant: "ghost"
            text: "Clear"
            enabled: !panel.saving &&
                (!!editor.text || !!panel.mood || !!panel.pending)

            onClicked: discardDialog.open()
        }

        LocusButton {
            theme: panel.theme
            variant: "primary"
            text: panel.pending ? "Retry" : "Save entry"

            enabled: panel.accessReady && !panel.saving &&
                !!panel.accountSubject &&
                editor.text.length <= 50000 &&
                (!panel.draftSubject ||
                 panel.draftSubject === panel.accountSubject) &&
                (!!editor.text.trim() || !!panel.mood)

            onClicked: panel.submit()
        }
    }

    LocusDialog {
        id: discardDialog
        theme: panel.theme
        acceptText: "Discard draft"
        width: 360
        title: "Discard local draft?"

        message: "The local draft will be cleared. "
                + "An unconfirmed save may already exist on the server."

        onAccepted: panel.clearDraft()
    }

    Shortcut {
        sequence: "Ctrl+Return"
        enabled: panel.accessReady && panel.visible && !panel.saving
        onActivated: panel.submit()
    }

    Keys.onEscapePressed: function(event) {
        if (!panel.saving) {
            event.accepted = true
            panel.backRequested()
        }
    }
}
