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

                    panel.statusMessage = ""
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
                        ? "Oturum meşgul. Tekrar deneyin."
                        : "Bağlantı yok. Taslak korundu."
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
        enabled: panel.accessReady && panel.visible && !panel.saving
        onActivated: panel.submit()
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Nitorel Marks"
        subtitle: "Save a link"
        iconSource: "assets/marks.svg"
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
                text: "URL"
                color: panel.theme.muted
                font.pixelSize: 12
                font.weight: Font.Medium
                visible: !panel.draftHidden
            }

            LocusTextField {
                theme: panel.theme
                id: urlField
                visible: !panel.draftHidden
                onTextEdited: panel.bindDraft()
                width: parent.width
                height: 44
                maximumLength: 2048
                readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                placeholderText: "URL · https://"
                color: panel.theme.foreground
                placeholderTextColor: panel.theme.muted
                selectByMouse: true

            }

            Text {
                text: "Title · optional"
                color: panel.theme.muted
                font.pixelSize: 12
                font.weight: Font.Medium
                visible: !panel.draftHidden
            }

            LocusTextField {
                theme: panel.theme
                id: titleField
                visible: !panel.draftHidden
                onTextEdited: panel.bindDraft()
                width: parent.width
                height: 44
                maximumLength: 500
                readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                placeholderText: "Başlık · İsteğe bağlı"
                color: panel.theme.foreground
                placeholderTextColor: panel.theme.muted

            }

            Text {
                text: "Note · optional"
                color: panel.theme.muted
                font.pixelSize: 12
                font.weight: Font.Medium
                visible: !panel.draftHidden
            }

            ScrollView {
                width: parent.width
                height: panel.draftHidden ? 0 : Math.max(116, pageScroll.height - 320)
                visible: !panel.draftHidden
                clip: true

                LocusTextArea {
                    theme: panel.theme
                    id: noteField
                    readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                    placeholderText: "Bu bağlantıyı neden saklıyorsun?"
                    color: panel.theme.foreground
                    placeholderTextColor: panel.theme.muted
                    wrapMode: TextEdit.Wrap
                    padding: 12

                    onTextChanged: {
                        if (length > 0)
                            panel.bindDraft()

                        if (length > 10000)
                            remove(10000, length)
                    }

                }
            }

            Text {
                text: "Tags · optional"
                color: panel.theme.muted
                font.pixelSize: 12
                font.weight: Font.Medium
                visible: !panel.draftHidden
            }

            LocusTextField {
                theme: panel.theme
                id: tagsField
                visible: !panel.draftHidden
                onTextEdited: panel.bindDraft()
                width: parent.width
                height: 44
                maximumLength: 1220
                readOnly: !panel.accessReady || panel.draftHidden || panel.locked
                placeholderText: "Etiketler · araştırma, pkm"
                color: panel.theme.foreground
                placeholderTextColor: panel.theme.muted

            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: panel.statusMessage ||
                    "Marks Inbox · Ctrl + Enter ile kaydet"
                color: panel.theme.muted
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
                panel.operationId !== "" ?
                "Tekrar dene" : "Marks'a kaydet"

            enabled: panel.accessReady && !panel.draftHidden &&
                !panel.saving &&
                urlField.text.trim().length > 0

            onClicked: panel.submit()
        }
    }
}
