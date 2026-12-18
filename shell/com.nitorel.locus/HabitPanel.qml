pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell.Io

Column {
    id: panel

    required property LocusTheme theme

    signal backRequested()
    signal sessionRejected(string state, string subject)

    property string accountSubject: ""
    required property bool accessReady
    required property int sessionGeneration
    property int requestSessionGeneration: -1
    property string loadedSubject: ""
    property string loadedDate: ""
    property var habits: []
    property var pending: null
    property bool saving: false
    property string statusMessage: ""
    property string responseText: ""

    readonly property int completed: habits.filter(
        h => h.complete === true
    ).length

    spacing: 12

    function today() {
        return Qt.formatDate(new Date(), "yyyy-MM-dd")
    }

    function focusEditor() {
        refreshButton.forceActiveFocus()
    }

    function load() {
        if (!accessReady)
            return

        if (saving || pending)
            return

        habits = []
        loadedSubject = ""
        loadedDate = ""

        if (!accountSubject) {
            statusMessage = "Verify your Nitorel account first."
            return
        }

        request("habit-list", {
            subject: accountSubject,
            date: today()
        })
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

    function changeHabit(habit, action, minutes) {
        if (!accessReady)
            return

        if (saving || pending || !accountSubject)
            return

        if (loadedSubject !== accountSubject ||
            loadedDate !== today()) {
            load()
            return
        }

        let payload = {
            subject: accountSubject,
            date: loadedDate,
            habit_id: habit.id,
            action: action,
            expected_progress: habit.progress,
            operation_id: "locus-habit-" + Date.now() + "-"
                + Math.random().toString(36).slice(2)
                + Math.random().toString(36).slice(2)
        }

        if (minutes !== undefined)
            payload.minutes = minutes

        pending = payload
        retry()
    }

    function retry() {
        if (!accessReady)
            return

        if (!pending || saving)
            return

        if (pending.subject !== accountSubject) {
            statusMessage = "Account changed. Retry blocked."
            return
        }

        request("habit-check-in", pending)
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(load)
        else {
            habits = []
            loadedSubject = ""
            loadedDate = ""
        }
    }

    onAccessReadyChanged: {
        if (accessReady && visible && !saving && !pending)
            Qt.callLater(load)
    }

    onAccountSubjectChanged: {
        habits = []
        loadedSubject = ""
        loadedDate = ""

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
                panel.habits = []
                panel.statusMessage = "Account changed."
                return
            }

            if (exitCode === 0 &&
                Array.isArray(result.habits) &&
                result.date === sent.date &&
                ((requestCommand === "habit-list" &&
                  result.state === "ready") ||
                 (requestCommand === "habit-check-in" &&
                  result.state === "saved" &&
                  result.operation_id === sent.operation_id))) {

                panel.pending = null
                panel.loadedSubject = sent.subject
                panel.loadedDate = result.date
                panel.habits = result.habits
                panel.statusMessage = "Up to date"
                return
            }

            if (result.code === "conflict") {
                panel.pending = null
                panel.load()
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

            panel.statusMessage = panel.pending
                ? "Update not confirmed. Retry safely."
                : "Unable to load habits."
        }
    }

    Row {
        spacing: 12

        Image {
            width: 42
            height: 42
            source: "assets/habit.svg"
            fillMode: Image.PreserveAspectFit
        }

        Column {
            Text {
                text: "Nitorel Habit"
                color: panel.theme.foreground
                font.pixelSize: 24
                font.weight: Font.DemiBold
            }

            Text {
                text: Qt.formatDate(new Date(), "dd MMMM yyyy")
                color: panel.theme.muted
                font.pixelSize: 12
            }
        }
    }

    Text {
        text: panel.completed + " / " + panel.habits.length
        color: panel.theme.success
        font.pixelSize: 24
        font.weight: Font.DemiBold
    }

    Rectangle {
        width: parent.width
        height: 6
        radius: 3
        color: panel.theme.elevated

        Rectangle {
            height: parent.height
            width: parent.width * Math.min(1,
                panel.completed / Math.max(1, panel.habits.length))
            radius: 3
            color: panel.theme.accent
        }
    }

    ScrollView {
        id: habitScroll
        width: panel.width
        height: Math.min(300, habitRows.implicitHeight)
        clip: true
        contentWidth: availableWidth
        contentHeight: habitRows.implicitHeight

        Column {
            id: habitRows
            width: habitScroll.availableWidth
            spacing: 6

            Repeater {
                model: panel.habits

                delegate: Rectangle {
                    id: habitRow
                    required property var modelData

                    width: habitRows.width
                    height: 58
                    radius: 10
                    color: panel.theme.surface

                    Row {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Text {
                            width: Math.max(40,
                                parent.width - controls.width - 12)
                            anchors.verticalCenter: parent.verticalCenter
                            text: habitRow.modelData.name
                                + "\n"
                                + habitRow.modelData.progress
                                + " / "
                                + habitRow.modelData.target
                                + (habitRow.modelData.duration ? " min" : "")
                            color: panel.theme.foreground
                            elide: Text.ElideRight
                            font.pixelSize: 13
                        }

                        Row {
                            id: controls
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            LocusButton {
                                theme: panel.theme
                                implicitWidth: 40
                                text: "−"
                                enabled: panel.accessReady && !panel.saving &&
                                    !panel.pending &&
                                    habitRow.modelData.progress > 0

                                onClicked: panel.changeHabit(
                                    habitRow.modelData, "undo"
                                )
                            }

                            LocusButton {
                                theme: panel.theme
                                implicitWidth: habitRow.modelData.duration ? 100 : 40
                                variant: "primary"
                                text: habitRow.modelData.duration
                                    ? "Log time" : "+"

                                enabled: panel.accessReady && !panel.saving &&
                                    !panel.pending &&
                                    !habitRow.modelData.complete

                                onClicked: {
                                    if (habitRow.modelData.duration) {
                                        durationDialog.habit =
                                            habitRow.modelData
                                        durationDialog.open()
                                    } else {
                                        panel.changeHabit(
                                            habitRow.modelData,
                                            "complete"
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Dialog {
        id: durationDialog
        property var habit: null

        title: "Log duration"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel

        contentItem: SpinBox {
            id: minutesInput
            from: 1
            to: 1440
            value: 5
            editable: true
        }

        onAccepted: {
            if (habit)
                panel.changeHabit(
                    habit, "complete", minutesInput.value
                )
        }
    }

    Text {
        width: parent.width
        text: panel.statusMessage
        color: panel.theme.muted
        wrapMode: Text.WordWrap
        font.pixelSize: 12
    }

    Row {
        spacing: 8

        LocusButton {
            theme: panel.theme
            text: "Back"
            enabled: !panel.saving
            onClicked: panel.backRequested()
        }

        LocusButton {
            theme: panel.theme
            id: refreshButton
            variant: "primary"
            text: panel.pending ? "Retry" : "Refresh"
            enabled: panel.accessReady && !panel.saving

            onClicked: {
                if (panel.pending)
                    panel.retry()
                else
                    panel.load()
            }
        }
    }

    Keys.onEscapePressed: function(event) {
        if (!panel.saving) {
            event.accepted = true
            panel.backRequested()
        }
    }
}
