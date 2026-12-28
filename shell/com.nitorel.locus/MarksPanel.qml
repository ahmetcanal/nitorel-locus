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
    signal saved()

    property string accountSubject: ""
    required property bool accessReady
    required property int sessionGeneration
    property int requestSessionGeneration: -1
    property string draftSubject: ""

    readonly property bool draftHidden:
        !!draftSubject && draftSubject !== accountSubject

    function bindDraft() {
        if (!draftSubject && accessReady && accountSubject)
            draftSubject = accountSubject
    }

    property bool saving: false
    property string operationId: ""
    property var pendingPayload: null
    property string statusMessage: ""

    readonly property bool locked:
        saving || operationId !== ""

    function focusEditor() {
        urlField.forceActiveFocus()
    }

    function submit() {
        if (!accessReady || draftHidden)
            return

        bindDraft()

        if (draftSubject !== accountSubject)
            return

        if (saving)
            return

        if (!accountSubject) {
            statusMessage = "Verify your account first."
            return
        }

        if (operationId !== "" &&
            pendingPayload.subject !== accountSubject) {
            statusMessage = "This link belongs to another account."
            return
        }

        if (operationId === "") {
            const url = urlField.text.trim()

            if (!/^https?:\/\/[^\s]+$/i.test(url)) {
                statusMessage = "Enter a valid HTTP or HTTPS address."
                return
            }

            const tags = tagsField.text.split(",")
                .map(t => t.trim())
                .filter(t => t.length > 0)

            if (tags.length > 20 ||
                tags.some(t => t.length > 60)) {
                statusMessage = "En fazla 20 etiket, her biri 60 karakter."
                return
            }

            operationId = "locus-marks-" + Date.now() + "-" +
                Math.random().toString(36).slice(2) +
                Math.random().toString(36).slice(2)

            pendingPayload = {
                url: url,
                title: titleField.text.trim(),
                note: noteField.text.trim(),
                tags: tags,
                subject: accountSubject,
                operation_id: operationId
            }
        }

        saving = true
        statusMessage = "Saving…"
        requestSessionGeneration = sessionGeneration
        saveProcess.running = true
    }

    Process {
        id: saveProcess

        command: [
            "bash", "-c",
            'exec "locus-mcp" save-mark'
        ]

        stdinEnabled: true
        property string responseText: ""

        onStarted: {
            responseText = ""
            write(JSON.stringify(panel.pendingPayload))
            stdinEnabled = false
        }

        stdout: StdioCollector {
            onStreamFinished: {
                saveProcess.responseText = text
            }
        }

        onExited: function(exitCode, exitStatus) {
            stdinEnabled = true
            panel.saving = false

            if (panel.requestSessionGeneration !== panel.sessionGeneration) {
                panel.statusMessage = "Session changed. Previous response ignored."
                return
            }


            try {
                const data = JSON.parse(responseText)

                if ((panel.pendingPayload && panel.pendingPayload.subject) !== panel.accountSubject ||
                    !panel.accountSubject) {
                    panel.statusMessage = "Account changed. Draft preserved."
                    return
                }


                console.log("LOCUS_MARKS",
                    "exit=" + exitCode,
                    "state=" + data.state,
                    "operationMatch=" +
                    (data.operation_id === panel.operationId))

                if (exitCode === 0 &&
                    data.state === "saved" &&
                    data.id &&
                    data.operation_id === panel.operationId) {

                    panel.operationId = ""
                    panel.pendingPayload = null

                    urlField.clear()
                    titleField.clear()
                    noteField.clear()
                    tagsField.clear()
                    panel.draftSubject = ""

                    panel.statusMessage = "Saved."
                    recentList.load()
                    urlField.forceActiveFocus()
                    panel.saved()
                    return
                }

                if (["reauth_required", "account_mismatch", "logout_pending"].indexOf(data.state) >= 0) {
                    panel.sessionRejected(data.state, panel.pendingPayload.subject)
                    return
                }

                if (data.state === "busy" ||
                    data.state === "offline") {
                    panel.statusMessage = data.state === "busy"
                        ? "Session busy. Try again."
                        : "No connection. Draft kept."
                    return
                }

                if (data.state === "account_mismatch") {
                    panel.statusMessage =
                        "Account mismatch. Link kept."
                    return
                }

                if (data.state === "reauth_required" ||
                    data.state === "logout_pending") {
                    panel.statusMessage =
                        "Verify your session. Link kept."
                    return
                }
            } catch (e) {
                console.warn("LOCUS_MARKS",
                    "response_parse_failed")
            }

            panel.statusMessage =
                "Save not confirmed. Try again."
        }
    }

    spacing: 12

    Keys.onEscapePressed: function(event) {
        if (!panel.saving)
            panel.backRequested()
        event.accepted = true
    }

    Shortcut {
        sequence: "Ctrl+Return"
        enabled: panel.accessReady && panel.visible && !panel.saving
        onActivated: panel.submit()
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Nitorel Marks"
        subtitle: "Save and read your links"
        iconSource: "assets/marks.svg"
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: !panel.draftHidden
        spacing: 8

        LocusTextField {
            theme: panel.theme
            id: urlField
            onTextEdited: panel.bindDraft()
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 44
            maximumLength: 2048
            readOnly: !panel.accessReady || panel.draftHidden || panel.locked
            placeholderText: "Paste a link, https://"
            selectByMouse: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            LocusTextField {
                theme: panel.theme
                id: titleField
                onTextEdited: panel.bindDraft()
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 44
                maximumLength: 500
                readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                placeholderText: "Title"
                selectByMouse: true
            }
            LocusTextField {
                theme: panel.theme
                id: tagsField
                onTextEdited: panel.bindDraft()
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 44
                maximumLength: 1220
                readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                placeholderText: "Tags, separated by commas"
                selectByMouse: true
            }
        }
        ScrollView {
            id: noteScroll
            Layout.fillWidth: true
            Layout.preferredHeight: 72
            clip: true
            ScrollBar.vertical: LocusScrollBar {
                theme: panel.theme
                parent: noteScroll
                x: noteScroll.width - width
                height: noteScroll.height
            }

            LocusTextArea {
                theme: panel.theme
                id: noteField
                readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                placeholderText: "Why are you keeping this?"

                onTextChanged: {
                    if (length > 0)
                        panel.bindDraft()

                    if (length > 10000)
                        remove(10000, length)
                }
            }
        }
        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: panel.statusMessage
            color: panel.theme.muted
            wrapMode: Text.WordWrap
            font.pixelSize: 12
        }
    }

    Text {
        Layout.fillWidth: true
        visible: panel.draftHidden
        text: "This draft belongs to another account."
        color: panel.theme.warning
        wrapMode: Text.WordWrap
    }

    LocusRecent {
        id: recentList
        theme: panel.theme
        Layout.fillWidth: true
        Layout.fillHeight: true
        source: "marks"
        title: "Saved links"
        emptyText: "Links you save appear here."
        active: panel.shown
        accessReady: panel.accessReady
        accountSubject: panel.accountSubject
        sessionGeneration: panel.sessionGeneration
        onSessionRejected: function(state, subject) {
            panel.sessionRejected(state, subject)
        }
        onLinkOpened: panel.linkOpened()
    }
    LocusDivider { theme: panel.theme }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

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
            text: panel.saving ? "Saving…" :
                panel.operationId !== "" ?
                "Retry" : "Save to Marks"

            enabled: panel.accessReady && !panel.draftHidden &&
                !panel.saving &&
                urlField.text.trim().length > 0

            onClicked: panel.submit()
        }
    }
}
