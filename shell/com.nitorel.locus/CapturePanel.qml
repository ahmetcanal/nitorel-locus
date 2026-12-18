import QtQuick
import QtQuick.Controls
import Quickshell.Io

Column {
    id: panel

    required property LocusTheme theme
    signal backRequested()
    signal saved()
    property bool saving: false
    property string accountSubject: ""
    property string pendingSubject: ""
    property string operationId: ""
    property string pendingText: ""
    property string statusMessage: ""

    function submit() {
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

            try {
                const data = JSON.parse(responseText)

                console.log("LOCUS_CAPTURE",
                    "exit=" + exitCode,
                    "state=" + data.state,
                    "http=" + (data.http_status || "-"),
                    "error=" + (data.error_type || "-"),
                    "idPresent=" + Boolean(data.id),
                    "operationMatch=" +
                        (data.operation_id === panel.operationId))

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

    Row {
        spacing: 14

        Image {
            width: 48
            height: 48
            source: "assets/dump.svg"
            fillMode: Image.PreserveAspectFit
        }

        Column {
            spacing: 4

            Text {
                text: "Nitorel Dump"
                color: panel.theme.foreground
                font.family: "Fraunces"
                font.pixelSize: 24
            }

            Text {
                text: "Capture thoughts."
                color: panel.theme.muted
                font.pixelSize: 13
            }
        }
    }

    Text {
        text: "Aklında ne var?"
        color: panel.theme.foreground
        font.pixelSize: 20
    }

    ScrollView {
        width: parent.width
        height: 220
        clip: true

        LocusTextArea {
            theme: panel.theme
            id: editor
            readOnly: panel.saving || panel.operationId !== ""
            color: panel.theme.foreground
            placeholderText: "Aklındakini yaz..."
            placeholderTextColor: panel.theme.muted
            font.pixelSize: 16
            wrapMode: TextEdit.Wrap
            padding: 16


            onTextChanged: {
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

    Row {
        spacing: 12

        LocusButton {
            theme: panel.theme
            text: "Geri dön"
            enabled: !panel.saving
            onClicked: panel.backRequested()
        }

        LocusButton {
            theme: panel.theme
            variant: "primary"
            text: panel.saving ? "Kaydediliyor..." :
                panel.operationId !== "" ? "Tekrar dene" : "Kaydet"
            enabled: !panel.saving &&
                editor.text.trim().length > 0
            onClicked: panel.submit()
        }
    }
}
