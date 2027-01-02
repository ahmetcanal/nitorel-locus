# Agents preview (unreleased)
Agents opens inside Locus from the launcher. Add a command, preview its route, view the local history, cancel, retry interrupted tasks, or record an approval. A preview is **not** an agent response. No Hermes/model invocation, external write or publishing is enabled.

The queue lives under `$XDG_STATE_HOME/nitorel-locus/agents/queue.sqlite3` (default `~/.local/state`) and is private to the OS user, not scoped to or synced with a Nitorel account. Do not enter secrets. The local credential-pattern filter is best effort. This feature does not request new OAuth scopes or change the existing session. Private rules and memory belong in the user's Nitorel account, not this public repository. Until an authenticated, account-bound context resolver is available, ambiguous commands such as "devam" are blocked instead of inventing context.

The package installs `locus-agents` with its Python modules. It uses JSON on stdin/stdout, argv-only process invocation, SQLite revision and claim-token checks, and a local audit log. Approving an external task records a local audit entry, but leaves it blocked. Only a routing preview can be claimed from the panel. No background worker is installed.

## Validation
- `python3 -B tests/test-agents.py`
- `bash tests/test-agents-qml.sh` (isolated offscreen Quickshell, minimum-size panel, preview + history).
- `bash tests/test-omarchy-plugin.sh` (staged package and QML lint).
- Live desktop, account-bound context, trusted Hermes/tool isolation and real draft execution are subsequent steps.
