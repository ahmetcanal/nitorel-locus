import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

ColumnLayout {
    id: panel

    required property LocusTheme theme
    signal backRequested()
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

    function submit() {
        if (!accessReady || draftHidden)
            return

        bindDraft()

        if (draftSubject !== accountSubject)
            return

        if (saving || editor.text.trim().length === 0)
            return

        if (accountSubject === "") {
            statusMessage = "Önce hesabınızı doğrulayın."
            return
        }

        if (operationId !== "" &&
            pendingSubject !== accountSubject) {
            statusMessage = "Not farklı bir hesaba ait."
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
        statusMessage = "Kaydediliyor..."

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
                        ? "Oturum meşgul. Tekrar deneyin."
                        : "Bağlantı yok. Taslak korundu."
                    return
                }

                if (data.state === "account_mismatch") {
                    panel.statusMessage =
                        "Hesap doğrulanamadı. Notunuz korundu."
                    return
                }

                if (data.state === "reauth_required") {
                    panel.statusMessage =
                        "Oturum yenilenmeli. Notunuz korundu."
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
                    panel.statusMessage = ""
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
                "Kayıt doğrulanamadı. Not korundu; tekrar deneyin."
        }
    }
    spacing: 16

    function focusEditor() {
        editor.forceActiveFocus()
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Nitorel Dump"
        subtitle: "Quick capture"
        iconSource: "assets/dump.svg"
    }
    LocusDivider { theme: panel.theme }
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
            width: Math.max(0, pageScroll.width - 8)
            spacing: 10
            Text {
                text: "Aklında ne var?"
                color: panel.theme.foreground
                font.pixelSize: 15
            }

            ScrollView {
                width: parent.width
                height: panel.draftHidden ? 0 : Math.max(180, pageScroll.height - 90)
                visible: !panel.draftHidden
                clip: true

                LocusTextArea {
                    theme: panel.theme
                    id: editor
                    readOnly: !panel.accessReady || panel.draftHidden ||
                        panel.saving || panel.operationId !== ""
                    color: panel.theme.foreground
                    placeholderText: "Aklındakini yaz..."
                    placeholderTextColor: panel.theme.muted
                    font.pixelSize: 15
                    wrapMode: TextEdit.Wrap
                    padding: 16


                    onTextChanged: {
                        if (length > 0)
                            panel.bindDraft()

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

            Text {
                visible: !panel.draftHidden
                text: editor.length + " / 2000"
                color: panel.theme.muted
                font.pixelSize: 12
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: panel.statusMessage ||
                    "Nitorel Dump · Ctrl + Enter ile kaydet"
                color: panel.statusMessage
                    ? panel.theme.warning : panel.theme.muted
                font.pixelSize: 12
            }

            Text {
                width: parent.width
                visible: panel.draftHidden
                text: "Taslak başka bir hesaba ait."
                color: panel.theme.warning
                wrapMode: Text.WordWrap
            }
        }
    }
    LocusDivider { theme: panel.theme }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        LocusButton {
            theme: panel.theme
            text: "Geri dön"
            enabled: !panel.saving
            onClicked: panel.backRequested()
        }

        Item { Layout.fillWidth: true }

        LocusButton {
            theme: panel.theme
            variant: "primary"
            text: panel.saving ? "Kaydediliyor..." :
                panel.operationId !== "" ? "Tekrar dene" : "Kaydet"
            enabled: panel.accessReady && !panel.draftHidden &&
                !panel.saving &&
                editor.text.trim().length > 0
            onClicked: panel.submit()
        }
    }
}
