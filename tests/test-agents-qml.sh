#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -m700 "$tmp/runtime" "$tmp/config" "$tmp/state" "$tmp/home"
mkdir "$tmp/config/panel"
for name in AgentsPanel LocusTheme LocusPageHeader LocusTextField LocusButton LocusDivider LocusScrollBar; do
    cp "$root/shell/com.nitorel.locus/$name.qml" "$tmp/config/panel/"
done
cp -a "$root/shell/com.nitorel.locus/assets" "$tmp/config/panel/"
# Synthetic reviewed result: no model, real account or external tools invoked.
PYTHONPATH="$root/bridge/agents" python3 - "$tmp/state/nitorel-locus/agents/queue.sqlite3" <<'PYTEST'
import sys
from workflow import Workflow
w = Workflow(sys.argv[1])
a = w.submit("Hermes araştır", "qml-seeded-001")
b = w.claim(a["id"], "sage", "test-producer")
w.finish(a["id"], b["lease_token"], {"text":"Synthetic draft", "evidence":["Fixture"], "limitations":["No model"]})
b = w.claim(a["id"], "sentinel", "test-reviewer")
w.finish(a["id"], b["lease_token"], {"decision":"pass","text":"Synthetic review","evidence":["Fixture"],"limitations":["No live execution"]})
PYTEST
cat > "$tmp/config/shell.qml" <<'QML'
import QtQuick
import Quickshell
import "panel" as Locus
ShellRoot {
    FloatingWindow {
        visible: true
        implicitWidth: 560
        implicitHeight: 620
        Locus.LocusTheme { id: palette }
        Rectangle {
            anchors.fill: parent
            color: palette.background
            Locus.AgentsPanel {
                id: agents
                anchors.fill: parent
                anchors.margins: 24
                theme: palette
            }
        }
        Timer {
            interval: 200
            repeat: true
            running: true
            property int stage: 0
            onTriggered: {
                if (agents.busy) return
                if (stage === 0) {
                    agents.pending = {command:"İçerik hazırla", client_request_id:"qml-smoke-001"}
                    agents.submit()
                    stage = 1
                } else if (stage === 1 && agents.tasks.length === 1) {
                    agents.request("preview-next", {})
                    stage = 2
                } else if (stage === 2 && agents.tasks.length === 1 &&
                           agents.tasks[0].status === "preview_ready") {
                    agents.viewHistory(agents.tasks[0])
                    stage = 3
                } else if (stage === 3 && agents.history.length === 3) {
                    agents.showHistory = false
                    agents.switchMode("workflow")
                    stage = 4
                } else if (stage === 4 && agents.workflows.length === 1 &&
                           agents.workflows[0].state === "draft_ready") {
                    agents.viewWorkflow(agents.workflows[0])
                    stage = 5
                } else if (stage === 5 && agents.history.length === 5 &&
                           agents.selectedWorkflow.review.decision === "pass") {
                    agents.showHistory = false
                    agents.selectedWorkflow = null
                    agents.pending = {command:"Hermes araştır",client_request_id:"qml-chain-002"}
                    agents.submit()
                    stage = 6
                } else if (stage === 6 && agents.workflows.length === 2) {
                    const flow = agents.workflows.find(w => w.request_id === "qml-chain-002")
                    if (!flow || flow.state !== "produce_queued") return
                    agents.workflowCancel(flow)
                    stage = 7
                } else if (stage === 7 && agents.workflows.some(w =>
                           w.request_id === "qml-chain-002" && w.state === "cancelled")) {
                    agents.pending = {command:"içerik yayınlasana",client_request_id:"qml-rejected-003"}
                    agents.submit()
                    stage = 8
                } else if (stage === 8 && !agents.pending &&
                           agents.statusMessage.indexOf("Command rejected") === 0 &&
                           agents.workflows.length === 2) {
                    agents.switchMode("task")
                    stage = 9
                } else if (stage === 9 && agents.tasks.length === 1 &&
                           agents.tasks[0].status === "preview_ready") {
                    console.log("AGENTS_QML_SMOKE_OK")
                    Qt.quit()
                }
            }
        }
    }
}
QML
env -u WAYLAND_DISPLAY -u DISPLAY QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR="$tmp/runtime" \
    XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" HOME="$tmp/home" \
    PATH="$root/bridge:$PATH" timeout 15s quickshell --no-color -p "$tmp/config/shell.qml" > "$tmp/log" 2>&1
grep -q AGENTS_QML_SMOKE_OK "$tmp/log"
if grep -Eq "ReferenceError|TypeError|Binding loop" "$tmp/log"; then
    cat "$tmp/log" >&2
    exit 1
fi
printf 'PASS: Quickshell single task, chain result/history, queue and cancel at minimum launcher size\n'
