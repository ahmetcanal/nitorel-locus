pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

ColumnLayout {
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

    LocusPageHeader {
        theme: panel.theme
        title: "Nitorel Habit"
        subtitle: Qt.formatDate(new Date(), "dd MMMM yyyy")
        iconSource: "assets/habit.webp"
    }
    Flickable {
        id: pageScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        // The scroll bar sits in the margin, clear of the content.
        Layout.rightMargin: -14
        contentWidth: width - 14
        contentHeight: pageBody.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LocusScrollBar { theme: panel.theme }
        Column {
            id: pageBody
            width: pageScroll.contentWidth
            spacing: 10
            Text {
                text: panel.loadedDate === "" ? "Today"
                    : panel.completed + " of " + panel.habits.length + " completed"
                color: panel.theme.foreground
                font.family: panel.theme.displayFamily
                font.pixelSize: 26
                font.weight: Font.Medium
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
                    Behavior on width {
                        NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
                    }
                }
            }

            ScrollView {
                id: habitScroll
                width: pageBody.width + 14
                height: Math.max(110, pageScroll.height - 92)
                clip: true
                contentWidth: availableWidth
                ScrollBar.vertical: LocusScrollBar {
                    theme: panel.theme
                    parent: habitScroll
                    x: habitScroll.width - width
                    height: habitScroll.height
                }
                contentHeight: habitRows.implicitHeight

                Column {
                    id: habitRows
                    width: habitScroll.availableWidth - 14
                    spacing: 6

                    Repeater {
                        model: panel.habits

                        delegate: Rectangle {
                            id: habitRow
                            required property var modelData

                            width: habitRows.width
                            height: 66
                            radius: panel.theme.radiusMedium
                            color: habitRow.modelData.complete ? panel.theme.selection : panel.theme.surface
                            border.width: habitRow.modelData.complete ? 0 : 1
                            border.color: panel.theme.outline

                            Row {
                                anchors.fill: parent
                                anchors.margins: 13
                                spacing: 8

                                Column {
                                    width: Math.max(40, parent.width - controls.width - 12)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4
                                    Text {
                                        width: parent.width
                                        text: habitRow.modelData.name
                                        textFormat: Text.PlainText
                                        color: panel.theme.foreground
                                        elide: Text.ElideRight
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        width: parent.width
                                        text: habitRow.modelData.progress + " / " + habitRow.modelData.target
                                            + (habitRow.modelData.duration ? " min" : "")
                                            + (habitRow.modelData.complete ? "  ·  Complete" : "")
                                        color: habitRow.modelData.complete ? panel.theme.success : panel.theme.muted
                                        elide: Text.ElideRight
                                        font.pixelSize: 12
                                    }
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

            LocusDialog {
                id: durationDialog
                theme: panel.theme
                acceptText: "Log time"
        width: Math.min(360, panel.width - 16)
                property var habit: null

                title: "Log duration"

                contentItem: SpinBox {
                    id: minutesInput
                    from: 1
                    to: 1440
                    value: 5
                    editable: true
                    implicitHeight: 46
                    leftPadding: 48
                    rightPadding: 48
                    background: Rectangle {
                        radius: panel.theme.radiusMedium
                        color: panel.theme.field
                        border.width: 1
                        border.color: panel.theme.outline
                    }
                    contentItem: TextInput {
                        text: minutesInput.textFromValue(minutesInput.value, minutesInput.locale)
                        color: panel.theme.foreground
                        selectionColor: panel.theme.accent
                        selectedTextColor: panel.theme.accentForeground
                        font.pixelSize: 16
                        horizontalAlignment: Qt.AlignHCenter
                        verticalAlignment: Qt.AlignVCenter
                        validator: minutesInput.validator
                        inputMethodHints: Qt.ImhFormattedNumbersOnly
                    }
                    down.indicator: Rectangle {
                        x: 5; y: 5; width: 36; height: 36; radius: 10
                        color: panel.theme.elevated
                        Text { anchors.centerIn: parent; text: "−"; font.pixelSize: 17; color: panel.theme.foreground }
                    }
                    up.indicator: Rectangle {
                        x: parent.width - 41; y: 5; width: 36; height: 36; radius: 10
                        color: panel.theme.elevated
                        Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 17; color: panel.theme.foreground }
                    }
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
                visible: text.length > 0
                text: panel.statusMessage
                color: panel.theme.muted
                wrapMode: Text.WordWrap
                font.pixelSize: 12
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
