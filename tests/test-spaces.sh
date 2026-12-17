#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/workspace/locus-space"
DATA="$ROOT/workspace/spaces.json"
MAP="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/monitors/workspaces"

bash -n "$CLI"

jq -e '
    length == 6 and
    ([.[].id] | unique | length == 6) and
    ([.[].slot] | sort == [5,6,7,8,9,10])
' "$DATA" >/dev/null

echo "PASS: Workspace schema"

if "$CLI" open invalid-space >/dev/null 2>&1; then
    echo "FAIL: Invalid route accepted"
    exit 1
fi

echo "PASS: Invalid route rejected"

MONITOR="$(hyprctl monitors -j |
    jq -er '.[] | select(.focused) | .name')"

ORIGINAL="$(hyprctl activeworkspace -j | jq -er '.id')"

BLOCK="$(awk -F '\t' -v m="$MONITOR" \
    '$2 == m {print $1}' "$MAP")"

[[ "$BLOCK" =~ ^[0-9]+$ ]] || {
    echo "FAIL: Invalid monitor mapping"
    exit 1
}

echo "Monitor: $MONITOR / Block: $BLOCK"

wait_workspace() {
    local expected="$1"
    local active

    for ((i=0; i<30; i++)); do
        active="$(hyprctl monitors -j |
            jq -er --arg m "$MONITOR" \
            '.[] | select(.name == $m) |
            .activeWorkspace.id')"

        [[ "$active" == "$expected" ]] && return 0
        sleep 0.1
    done

    echo "FAIL: Expected $expected, got $active"
    return 1
}

restore() {
    hyprctl dispatch \
        "hl.dsp.focus({ workspace = \"$ORIGINAL\" })" \
        >/dev/null
    wait_workspace "$ORIGINAL"
}

trap restore EXIT

for space in inbox research think create review personal; do
    SLOT="$(jq -er --arg id "$space" \
        '.[] | select(.id == $id) | .slot' "$DATA")"

    EXPECTED=$(( BLOCK * 10 + SLOT ))

    "$CLI" open "$space"
    wait_workspace "$EXPECTED"

    echo "PASS: $space / $MONITOR / $EXPECTED"
done

restore
trap - EXIT

echo "PASS: Original workspace restored"
echo "PASS: All workspace transitions"
