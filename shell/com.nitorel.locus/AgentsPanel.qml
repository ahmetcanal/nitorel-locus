pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

ColumnLayout {
    id: panel
    required property LocusTheme theme
    signal backRequested()
    property bool busy: false
    property var tasks: []
    property var pending: null
    property string statusMessage: ""
    property string responseText: ""
    property string selectedId: ""
    property var history: []
    property bool showHistory: false

    spacing: 10

    function focusEditor() { editor.forceActiveFocus() }
    function newId() {
        return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) {
            let r = Math.floor(Math.random() * 16)
            return (c === "x" ? r : (r & 3) | 8).toString(16)
        })
    }
    function request(method, payload) {
        if (busy)
            return
        worker.method = method
        worker.payload = JSON.stringify(payload)
        responseText = ""
        busy = true
        worker.stdinEnabled = true
        timeoutGuard.restart()
        worker.running = true
    }
    function refresh() { request("list", {limit: 100}) }
    function submit() {
        if (busy || (!pending && !editor.text.trim()))
            return
        if (!pending)
            pending = {command: editor.text.trim(), client_request_id: newId()}
        request("submit", pending)
    }
    function taskAction(method, task) {
        showHistory = false
        selectedId = task.id
        const args = {task_id: task.id, revision: task.revision}
        if (method === "approve")
            args.approval_id = newId()
        request(method, args)
    }
    function viewHistory(task) {
        selectedId = task.id
        history = []
        showHistory = true
        request("events", {task_id: task.id})
    }
    function label(state) {
        const labels = {
            queued: "Queued", claimed: "Claimed", preview_ready: "Preview ready",
            awaiting_approval: "Approval needed", blocked: "Blocked",
            needs_context: "Context needed", cancel_requested: "Cancelling",
            cancelled: "Cancelled", interrupted: "Interrupted",
            failed: "Failed", draft_ready: "Draft ready"
        }
        return labels[state] || "Unknown"
    }
    function canCancel(state) {
        return ["queued", "claimed", "awaiting_approval", "blocked", "needs_context"].indexOf(state) >= 0
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(refresh)
        else {
            showHistory = false
            history = []
        }
    }

    Timer {
        id: timeoutGuard
        interval: 15000
        onTriggered: {
            panel.busy = false
            worker.running = false
            panel.statusMessage = panel.pending
                ? "Submit not confirmed. Retry uses the same request ID."
                : "Local queue timed out. Refresh to reconcile."
        }
    }

    Process {
        id: worker
        property string method: ""
        property string payload: ""
        command: ["locus-agents", method]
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
            timeoutGuard.stop()
            if (!panel.busy)
                return
            panel.busy = false
            try {
                const response = JSON.parse(panel.responseText)
                if (exitCode !== 0 || response.ok !== true) {
                    panel.statusMessage = response.error === "conflict"
                        ? "Task changed. Refresh before retrying."
                        : panel.pending ? "Submit not confirmed. Retry uses the same request ID."
                        : "Agent queue unavailable or request rejected."
                    return
                }
                const result = response.result
                if (method === "list") {
                    if (!Array.isArray(result))
                        throw new Error("Invalid task list")
                    panel.tasks = result
                } else if (method === "events") {
                    if (!Array.isArray(result))
                        throw new Error("Invalid history")
                    panel.history = result
                } else if (method === "health") {
                    panel.statusMessage = "Local queue: " + result.queue + " · Hermes: " + result.hermes
                } else {
                    if (method === "submit") {
                        if (!panel.pending || !result || result.request_id !== panel.pending.client_request_id)
                            throw new Error("Unconfirmed submit")
                        panel.pending = null
                        editor.clear()
                    }
                    panel.statusMessage = method === "approve"
                        ? "Approval recorded for audit. External execution remains blocked."
                        : method === "preview-next" && result === null ? "No queued previews."
                        : "Local queue updated."
                    if (panel.visible)
                        Qt.callLater(panel.refresh)
                }
            } catch (error) {
                panel.statusMessage = panel.pending
                    ? "Submit not confirmed. Retry uses the same request ID."
                    : "Unable to read the local queue."
            }
        }
    }

    LocusPageHeader {
        theme: panel.theme
        title: "Agents"
        subtitle: "Local queue · Preview only"
        iconSource: "assets/locus.svg"
    }

    Text {
        Layout.fillWidth: true
        text: "Route a command locally. No model or account action runs. Tasks stay on this OS user; do not enter secrets."
        textFormat: Text.PlainText
        color: panel.theme.muted
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }

    LocusTextField {
        id: editor
        theme: panel.theme
        Layout.fillWidth: true
        placeholderText: "e.g. Nitorel için içerik hazırla"
        maximumLength: 10000
        readOnly: panel.busy || panel.pending !== null
        onAccepted: panel.submit()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        LocusButton {
            theme: panel.theme
            text: panel.pending ? "Retry submit" : "Add task"
            variant: "primary"
            enabled: !panel.busy && (panel.pending !== null || editor.text.trim().length > 0)
            onClicked: panel.submit()
        }
        LocusButton {
            theme: panel.theme
            text: "Preview next"
            enabled: !panel.busy && panel.tasks.some(t => t.status === "queued")
            onClicked: panel.request("preview-next", {})
        }
        Item { Layout.fillWidth: true }
        LocusButton {
            theme: panel.theme
            text: "Refresh"
            enabled: !panel.busy
            onClicked: panel.refresh()
        }
    }

    Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: panel.busy ? "Working…" : panel.statusMessage
        visible: text.length > 0
        color: panel.theme.muted
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }

    LocusDivider { theme: panel.theme }

    Text {
        Layout.fillWidth: true
        text: panel.showHistory ? "Activity history" : "Tasks (" + panel.tasks.length + ")"
        color: panel.theme.foreground
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }

    ScrollView {
        id: taskScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: LocusScrollBar { theme: panel.theme }

        ColumnLayout {
            width: taskScroll.availableWidth
            spacing: 8

            Text {
                Layout.fillWidth: true
                visible: !panel.showHistory && panel.tasks.length === 0
                text: "No tasks yet. Add a command to begin."
                font.pixelSize: 13
                color: panel.theme.muted
                wrapMode: Text.WordWrap
            }
            Repeater {
                model: panel.showHistory ? [] : panel.tasks
                delegate: Rectangle {
                    id: taskCard
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: taskBody.implicitHeight + 20
                    radius: panel.theme.radiusMedium
                    color: panel.theme.elevated
                    border.width: 1
                    border.color: panel.theme.outline

                    ColumnLayout {
                        id: taskBody
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: taskCard.modelData.plan.agent || "Unassigned"
                                textFormat: Text.PlainText
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: panel.theme.accentInk
                                elide: Text.ElideRight
                            }
                            Text {
                                text: panel.label(taskCard.modelData.status)
                                color: panel.theme.muted
                                font.pixelSize: 12
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: taskCard.modelData.command
                            textFormat: Text.PlainText
                            color: panel.theme.foreground
                            font.pixelSize: 14
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: taskCard.modelData.result
                                ? taskCard.modelData.result.message || taskCard.modelData.result.next_action || ""
                                : taskCard.modelData.plan.question || taskCard.modelData.plan.next_action || ""
                            textFormat: Text.PlainText
                            color: panel.theme.muted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: taskCard.modelData.status === "awaiting_approval" || !!taskCard.modelData.approval_id
                            text: "Recording an approval does not authorize execution."
                            color: panel.theme.muted
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            LocusButton {
                                theme: panel.theme
                                text: "History"
                                variant: "ghost"
                                enabled: !panel.busy
                                onClicked: panel.viewHistory(taskCard.modelData)
                            }
                            Item { Layout.fillWidth: true }
                            LocusButton {
                                theme: panel.theme
                                text: "Record approval"
                                visible: taskCard.modelData.status === "awaiting_approval"
                                enabled: !panel.busy
                                onClicked: panel.taskAction("approve", taskCard.modelData)
                            }
                            LocusButton {
                                theme: panel.theme
                                text: "Retry"
                                visible: ["failed", "interrupted"].indexOf(taskCard.modelData.status) >= 0
                                enabled: !panel.busy
                                onClicked: panel.taskAction("retry", taskCard.modelData)
                            }
                            LocusButton {
                                theme: panel.theme
                                text: "Cancel"
                                visible: panel.canCancel(taskCard.modelData.status)
                                enabled: !panel.busy
                                onClicked: panel.taskAction("cancel", taskCard.modelData)
                            }
                        }
                    }
                }
            }

            Repeater {
                model: panel.showHistory ? panel.history : []
                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: true
                    text: new Date(modelData.created * 1000).toLocaleString() + " · " + modelData.event
                    textFormat: Text.PlainText
                    font.pixelSize: 12
                    color: panel.theme.foreground
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    LocusDivider { theme: panel.theme }
    RowLayout {
        Layout.fillWidth: true
        LocusButton {
            theme: panel.theme
            text: panel.showHistory ? "Back to tasks" : "Back"
            enabled: !panel.busy
            onClicked: {
                if (panel.showHistory)
                    panel.showHistory = false
                else
                    panel.backRequested()
            }
        }
        Item { Layout.fillWidth: true }
        LocusButton {
            theme: panel.theme
            text: "Health"
            variant: "ghost"
            enabled: !panel.busy
            onClicked: panel.request("health", {})
        }
    }
    Keys.onEscapePressed: function(event) {
        if (!panel.busy) {
            if (panel.showHistory)
                panel.showHistory = false
            else
                panel.backRequested()
        }
        event.accepted = true
    }
}
