#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

command -v bwrap >/dev/null || {
    echo "FAIL: Bubblewrap required"
    exit 1
}

exec bwrap \
    --unshare-all \
    --die-with-parent \
    --new-session \
    --ro-bind /usr /usr \
    --symlink usr/bin /bin \
    --symlink usr/lib /lib \
    --symlink usr/lib /lib64 \
    --proc /proc \
    --dev /dev \
    --tmpfs /tmp \
    --tmpfs /run \
    --tmpfs /home \
    --ro-bind "$ROOT" /repo \
    --chdir /repo \
    --clearenv \
    --setenv PATH /usr/bin \
    --setenv HOME /tmp \
    --setenv XDG_RUNTIME_DIR /tmp \
    /usr/bin/bash -euc '
        for test in test-auth test-mcp test-auth-process test-auth-transport test-auth-lock test-auth-barrier test-cli-contract test-launch test-grab; do
            echo "=== $test ==="
            python3 -B -W error::ResourceWarning "tests/$test.py" -q
        done
        echo "PASS: Isolated regression suite"
    '
