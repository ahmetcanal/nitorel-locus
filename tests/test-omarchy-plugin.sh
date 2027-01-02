#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
omarchy_path="${OMARCHY_PATH:-/usr/share/omarchy}"
lint="${QMLLINT:-/usr/lib/qt6/bin/qmllint}"
if [[ ! -x "$lint" ]]; then lint=qmllint; fi
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
cd "$root"

plugin="shell/com.nitorel.locus"
omarchy plugin validate "$root"
jq -e '.id == "com.nitorel.locus" and .entryPoints == {
  menu: "shell/com.nitorel.locus/Menu.qml",
  barWidget: "shell/com.nitorel.locus/BarWidget.qml"
}' manifest.json >/dev/null

# Stage the real package payload without installing or signing it.
(
    startdir="$root"
    pkgdir="$tmp/pkg"
    source ./PKGBUILD
    package
)
installed="$tmp/pkg/usr/share/nitorel-locus/$plugin"
omarchy plugin validate "$installed"
jq -e --slurpfile root manifest.json '
  . == ($root[0] | .entryPoints |= with_entries(.value |= ltrimstr("shell/com.nitorel.locus/")))
' "$installed/manifest.json" >/dev/null
for cmd in locus-setup locus-scene locus-auth locus-mcp locus-launch locus-grab locus-agents; do
    test -x "$tmp/pkg/usr/bin/$cmd"
done
test -f "$tmp/pkg/usr/share/nitorel-locus/bridge/agents/task_queue.py"
test -f "$tmp/pkg/usr/share/nitorel-locus/bridge/agents/planner.py"
test -f "$tmp/pkg/usr/lib/systemd/user/locus-auth.service"
test -f "$tmp/pkg/usr/lib/systemd/user/locus-auth.timer"

shopt -s nullglob
files=("$plugin"/*.qml)
(("${#files[@]}" >= 16))
if grep -nE '(^|[^[:alnum:]_.])Color[[:space:]]*\.' "${files[@]}"; then
    echo "QtQuick.Color shadows unqualified Omarchy palette references" >&2
    exit 1
fi
# Quickshell's qs namespace is implicit at runtime; qmllint needs a
# conventional URI directory above Omarchy's real Ui and Commons modules.
mkdir -p "$tmp/imports"
ln -s "$omarchy_path/shell" "$tmp/imports/qs"
"$lint" -I "$tmp/imports" "${files[@]}"
printf 'PASS: both manifests, staged package, and %s QML files linted\n' "${#files[@]}"
