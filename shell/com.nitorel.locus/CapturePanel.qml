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
    property bool saving: false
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

    property string pendingSubject: ""
    property string operationId: ""
    property string pendingText: ""
    property string statusMessage: ""
    readonly property string savedMessage: "Saved."

    function submit() {
        if (!accessReady || draftHidden)
            return

        bindDraft()

        if (draftSubject !== accountSubject)
            return

        if (saving || editor.text.trim().length === 0)
            return

        if (accountSubject === "") {
            statusMessage = "Verify your account first."
            return
        }

        if (operationId !== "" &&
            pendingSubject !== accountSubject) {
            statusMessage = "This note belongs to another account."
            return
        }

        if (operationId === "") {
            pendingSubject = accountSubject
            operationId = "locus-" + Date.now() + "-" +
                Math.random().toString(36).slice(2) +
                Math.random().toString(36).slice(2)
            pendingText = editor.text.trim()
        }

        saving = true
        statusMessage = "Saving…"

        requestSessionGeneration = sessionGeneration
        captureProcess.running = true
    }

    Process {
        id: captureProcess

        command: [
            "bash", "-c",
            'exec "locus-mcp" capture'
        ]

        stdinEnabled: true

        property string responseText: ""

        onStarted: {
            responseText = ""
            write(JSON.stringify({
                text: panel.pendingText,
                subject: panel.pendingSubject,
                operation_id: panel.operationId
            }))
            stdinEnabled = false
        }

        stdout: StdioCollector {
            onStreamFinished: {
                captureProcess.responseText = text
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

                if (panel.pendingSubject !== panel.accountSubject ||
                    !panel.accountSubject) {
                    panel.statusMessage = "Account changed. Draft preserved."
                    return
                }


                console.log("LOCUS_CAPTURE",
                    "exit=" + exitCode,
                    "state=" + data.state,
                    "http=" + (data.http_status || "-"),
                    "error=" + (data.error_type || "-"),
                    "idPresent=" + Boolean(data.id),
                    "operationMatch=" +
                        (data.operation_id === panel.operationId))

                if (["reauth_required", "account_mismatch", "logout_pending"].indexOf(data.state) >= 0) {
                    panel.sessionRejected(data.state, panel.pendingSubject)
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
                        "Account could not be verified. Note kept."
                    return
                }

                if (data.state === "reauth_required") {
                    panel.statusMessage =
                        "Sign in again. Note kept."
                    return
                }

                if (exitCode === 0 &&
                    data.state === "saved" &&
                    data.operation_id === panel.operationId &&
                    data.id) {
                    panel.operationId = ""
                    panel.pendingText = ""
                    panel.pendingSubject = ""
                    editor.clear()
                    panel.draftSubject = ""
                    panel.statusMessage = panel.savedMessage
                    recentList.load()
                    editor.forceActiveFocus()
                    panel.saved()
                    return
                }
            } catch (e) {
                console.warn("LOCUS_CAPTURE",
                    "response_parse_failed",
                    "exit=" + exitCode,
                    "responseLength=" + responseText.length)
            }

            panel.statusMessage =
                "Save not confirmed. Note kept; try again."
        }
    }
    spacing: 16

    function focusEditor() {
        editor.forceActiveFocus()
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Nitorel Dump"
        subtitle: "Capture and read your notes"
        iconSource: "assets/dump.svg"
    }
    // Composer: the note, its length and Save in one card.
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 164
        visible: !panel.draftHidden
        radius: panel.theme.radiusMedium
        color: panel.theme.field
        border.width: editor.activeFocus ? 2 : 1
        border.color: editor.activeFocus ? panel.theme.accent : panel.theme.outline

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 4

            ScrollView {
                id: noteScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                ScrollBar.vertical: LocusScrollBar {
                    theme: panel.theme
                    parent: noteScroll
                    x: noteScroll.width - width
                    height: noteScroll.height
                }

                LocusTextArea {
                    theme: panel.theme
                    id: editor
                    readOnly: !panel.accessReady || panel.draftHidden ||
                        panel.saving || panel.operationId !== ""
                    placeholderText: "What is on your mind?"
                    font.pixelSize: 15
                    padding: 8
                    rightPadding: 16
                    background: null

                    onTextChanged: {
                        if (length > 0) {
                            panel.bindDraft()
                            if (panel.statusMessage === panel.savedMessage)
                                panel.statusMessage = ""
                        }

                        if (length > 2000)
                            remove(2000, length)
                    }

                    Keys.onEscapePressed: {
                        if (!panel.saving)
                            panel.backRequested()
                    }

                    Keys.onPressed: function(event) {
                        if ((event.key === Qt.Key_Return ||
                             event.key === Qt.Key_Enter) &&
                            (event.modifiers & Qt.ControlModifier)) {
                            panel.submit()
                            event.accepted = true
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                spacing: 12
                Text {
                    Layout.fillWidth: true
                    text: panel.statusMessage ||
                        (editor.length > 0 ? editor.length + " / 2000" : "")
                    color: panel.statusMessage === panel.savedMessage
                        ? panel.theme.success
                        : panel.statusMessage && !panel.saving
                        ? panel.theme.warning : panel.theme.muted
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                LocusButton {
                    theme: panel.theme
                    variant: "primary"
                    implicitHeight: 36
                    text: panel.saving ? "Saving…" :
                        panel.operationId !== "" ? "Retry" : "Save"
                    enabled: panel.accessReady && !panel.draftHidden &&
                        !panel.saving &&
                        editor.text.trim().length > 0
                    onClicked: panel.submit()
                }
            }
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
        source: "dump"
        title: "Open notes"
        emptyText: "Notes you save appear here."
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

        LocusKey {
            visible: panel.theme.showShortcuts
            theme: panel.theme
            keys: "Ctrl ↵"
            label: "Save"
        }
    }
}
