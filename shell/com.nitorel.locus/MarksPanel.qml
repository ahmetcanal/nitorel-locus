import QtQuick
import QtQuick.Controls
import Quickshell.Io

Column {
    id: panel

    signal backRequested()
    signal saved()

    property string accountSubject: ""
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
        if (saving)
            return

        if (!accountSubject) {
            statusMessage = "Önce hesabınızı doğrulayın."
            return
        }

        if (operationId !== "" &&
            pendingPayload.subject !== accountSubject) {
            statusMessage = "Kayıt farklı bir hesaba ait."
            return
        }

        if (operationId === "") {
            const url = urlField.text.trim()

            if (!/^https?:\/\/[^\s]+$/i.test(url)) {
                statusMessage = "Geçerli bir HTTP/HTTPS adresi girin."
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
        statusMessage = "Kaydediliyor..."
        saveProcess.running = true
    }

    Process {
        id: saveProcess

        command: [
            "bash", "-c",
            'exec "$HOME/nitorel-locus/bridge/locus-mcp" save-mark'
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

            try {
                const data = JSON.parse(responseText)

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

                    panel.statusMessage = ""
                    panel.saved()
                    return
                }

                if (data.state === "account_mismatch") {
                    panel.statusMessage =
                        "Hesap uyuşmuyor. Kayıt korundu."
                    return
                }

                if (data.state === "reauth_required" ||
                    data.state === "logout_pending") {
                    panel.statusMessage =
                        "Oturumu doğrulayın. Kayıt korundu."
                    return
                }
            } catch (e) {
                console.warn("LOCUS_MARKS",
                    "response_parse_failed")
            }

            panel.statusMessage =
                "Kayıt doğrulanamadı. Tekrar deneyin."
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
        enabled: panel.visible && !panel.saving
        onActivated: panel.submit()
    }

    Row {
        spacing: 14

        Image {
            width: 48
            height: 48
            source: "assets/marks.svg"
            fillMode: Image.PreserveAspectFit
        }

        Column {
            spacing: 4

            Text {
                text: "Nitorel Marks"
                color: "#F3EFE6"
                font.family: "Fraunces"
                font.pixelSize: 28
            }

            Text {
                text: "Save what matters."
                color: "#B4B9C4"
                font.pixelSize: 13
            }
        }
    }

    TextField {
        id: urlField
        width: parent.width
        height: 44
        maximumLength: 2048
        readOnly: panel.locked
        placeholderText: "URL · https://"
        color: "#F3EFE6"
        placeholderTextColor: "#B4B9C4"
        selectByMouse: true

        background: Rectangle {
            color: "#171D29"
            radius: 10
            border.color: urlField.activeFocus
                ? "#B8A3FF" : "#302A45"
        }
    }

    TextField {
        id: titleField
        width: parent.width
        height: 44
        maximumLength: 500
        readOnly: panel.locked
        placeholderText: "Başlık · İsteğe bağlı"
        color: "#F3EFE6"
        placeholderTextColor: "#B4B9C4"

        background: Rectangle {
            color: "#171D29"
            radius: 10
            border.color: titleField.activeFocus
                ? "#B8A3FF" : "#302A45"
        }
    }

    ScrollView {
        width: parent.width
        height: 100
        clip: true

        TextArea {
            id: noteField
            readOnly: panel.locked
            placeholderText: "Bu bağlantıyı neden saklıyorsun?"
            color: "#F3EFE6"
            placeholderTextColor: "#B4B9C4"
            wrapMode: TextEdit.Wrap
            padding: 12

            onTextChanged: {
                if (length > 10000)
                    remove(10000, length)
            }

            background: Rectangle {
                color: "#171D29"
                radius: 10
                border.color: noteField.activeFocus
                    ? "#B8A3FF" : "#302A45"
            }
        }
    }

    TextField {
        id: tagsField
        width: parent.width
        height: 44
        maximumLength: 1220
        readOnly: panel.locked
        placeholderText: "Etiketler · araştırma, pkm"
        color: "#F3EFE6"
        placeholderTextColor: "#B4B9C4"

        background: Rectangle {
            color: "#171D29"
            radius: 10
            border.color: tagsField.activeFocus
                ? "#B8A3FF" : "#302A45"
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: panel.statusMessage ||
            "Marks Inbox · Ctrl + Enter ile kaydet"
        color: "#B8A3FF"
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
                panel.operationId !== "" ?
                "Tekrar dene" : "Marks'a kaydet"

            enabled: !panel.saving &&
                urlField.text.trim().length > 0

            onClicked: panel.submit()
        }
    }
}
