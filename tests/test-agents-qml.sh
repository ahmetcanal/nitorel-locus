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
printf 'PASS: Quickshell preview and history at minimum launcher size\n'
