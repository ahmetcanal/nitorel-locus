pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell.Io

Column {
    id: panel

    signal backRequested()

    property string accountSubject: ""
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
        if (saving)
            return

        worker.requestCommand = command
        worker.payload = JSON.stringify(payload)
        responseText = ""
        saving = true
        statusMessage = "Connecting..."
        worker.stdinEnabled = true
        worker.running = true
    }

    function changeHabit(habit, action, minutes) {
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
            'exec "$HOME/nitorel-locus/bridge/locus-mcp" "$1"',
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
                color: "#F3EFE6"
                font.pixelSize: 22
                font.bold: true
            }

            Text {
                text: Qt.formatDate(new Date(), "dd MMMM yyyy")
                color: "#B4B9C4"
                font.pixelSize: 12
            }
        }
    }

    Text {
        text: panel.completed + " / " + panel.habits.length
        color: "#86D0C6"
        font.pixelSize: 28
        font.bold: true
    }

    ProgressBar {
        width: parent.width
        from: 0
        to: Math.max(1, panel.habits.length)
        value: panel.completed
    }

    ScrollView {
        width: parent.width
        height: Math.min(300, habitRows.implicitHeight)
        clip: true
        contentWidth: availableWidth

        Column {
            id: habitRows
            width: panel.width
            spacing: 6

            Repeater {
                model: panel.habits

                delegate: Rectangle {
                    id: habitRow
                    required property var modelData

                    width: habitRows.width
                    height: 58
                    radius: 10
                    color: "#171D29"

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
                            color: "#F3EFE6"
                            elide: Text.ElideRight
                            font.pixelSize: 13
                        }

                        Row {
                            id: controls
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Button {
                                text: "−"
                                enabled: !panel.saving &&
                                    !panel.pending &&
                                    habitRow.modelData.progress > 0

                                onClicked: panel.changeHabit(
                                    habitRow.modelData, "undo"
                                )
                            }

                            Button {
                                text: habitRow.modelData.duration
                                    ? "Log time" : "+"

                                enabled: !panel.saving &&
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
        color: "#B4B9C4"
        wrapMode: Text.WordWrap
        font.pixelSize: 12
    }

    Row {
        spacing: 8

        Button {
            text: "Back"
            enabled: !panel.saving
            onClicked: panel.backRequested()
        }

        Button {
            id: refreshButton
            text: panel.pending ? "Retry" : "Refresh"
            enabled: !panel.saving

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
