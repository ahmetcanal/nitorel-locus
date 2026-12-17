import QtQuick
import QtQuick.Controls
import Quickshell.Io

Column {
    id: panel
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
            'exec "$HOME/nitorel-locus/bridge/locus-mcp" capture'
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
                color: "#F3EFE6"
                font.family: "Fraunces"
                font.pixelSize: 28
            }

            Text {
                text: "Capture thoughts."
                color: "#B4B9C4"
                font.pixelSize: 13
            }
        }
    }

    Text {
        text: "Aklında ne var?"
        color: "#F3EFE6"
        font.pixelSize: 20
    }

    ScrollView {
        width: parent.width
        height: 200
        clip: true

        TextArea {
            id: editor
            readOnly: panel.saving || panel.operationId !== ""
            color: "#F3EFE6"
            placeholderText: "Aklındakini yaz..."
            placeholderTextColor: "#B4B9C4"
            font.pixelSize: 16
            wrapMode: TextEdit.Wrap
            padding: 16

            background: Rectangle {
                color: "#171D29"
                radius: 12
                border.width: 1
                border.color: "#F2C48D"
            }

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
        color: "#B4B9C4"
        font.pixelSize: 12
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: panel.statusMessage ||
            "Nitorel Dump · Ctrl + Enter ile kaydet"
        color: "#F2C48D"
        font.pixelSize: 12
    }

    Row {
        spacing: 12

        Button {
            text: "Geri dön"
            enabled: !panel.saving
            onClicked: panel.backRequested()
        }

        Button {
            text: panel.saving ? "Kaydediliyor..." :
                panel.operationId !== "" ? "Tekrar dene" : "Kaydet"
            enabled: !panel.saving &&
                editor.text.trim().length > 0
            onClicked: panel.submit()
        }
    }
}
