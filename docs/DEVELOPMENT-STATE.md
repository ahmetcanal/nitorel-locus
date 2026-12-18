# Nitorel Locus — Development State

Updated: 2026-12-17
Branch: feat/command-center

## Product

Local-first Linux / Omarchy command center.
Quickshell UI + Python bridges + Nitorel MCP.

## Phase 01 — OAuth + MCP Foundation

Status: PASS

- OAuth PKCE and system keyring.
- Shared token refresh and session lock.
- Production MCP 0.4.0.
- Protocol 2025-06-18.
- 124 tools observed.
- Dump read access verified.
- Explicit Nitorel-Locus User-Agent.

## Phase 02 — Dump Quick Capture

Status: FINAL QA

Implemented:
- bridge/locus-mcp
- CapturePanel integration
- Ctrl+Enter submission
- In-flight submission lock
- Stable operation ID
- Retry with identical payload
- Success response verification
- stdin transport for note content

Verified:
- Production write
- Duplicate prevention
- Same record returned on retry
- Workspace transitions
- Palette and contrast
- CapturePanel syntax
- Git diff check

Pending:
- UI failure recovery
- Retry through CapturePanel
- Exact saved content verification
- Final commit and push

Known warnings:
- Menu.qml standalone lint import resolution
- Omarchy plugin path outside config folder

## Architecture Decisions

- Single OAuth session.
- Tokens never exposed to QML.
- No new backend or external dependency.
- MCP is the integration boundary.
- No framework migration.
- No duplicate writes on retry.

## Roadmap

01. OAuth + MCP Foundation — PASS
02. Dump Quick Capture — FINAL QA
03. Unified Application & Workspace Registry — NEXT
04. Marks Quick Save
05. Habit + Day Integration
06. Unified Knowledge Search
07. Packaging & Distribution

## Resume Protocol

Read this file first.
Inspect git status and current branch.
Verify deployed plugin against repository.
Continue the first unfinished phase.
Do not repeat completed implementation.

## 2026-12-17 — Phase 02 checkpoint

- OAuth account binding: PASS
- Controlled refresh token rotation: PASS
- Quick Capture: PASS
- Mobile synchronization: PASS
- Offline draft retention: PASS
- Keyboard shortcut: PASS
- Duplicate plugin isolation: PASS
- Python compilation and QML lint: PASS

Open verification:
- Natural access token expiry and refresh
- Offline-to-online capture retry
- Cross-account runtime isolation
- Historical refresh token loss root cause

Phase 03: Applications & Workspaces Single Source of Truth.
Plugin backups must remain outside the scanned plugin directory.

## Phase 03 — Registry integration checkpoint

Status: PARTIAL PASS

Verified:
- Central application and workspace registry.
- Five launcher applications and six workspaces.
- Obsidian dependency removed.
- Nitorel native executable corrected to nitorel-web.
- All six application commands resolve.
- Create native launch verified.
- Marks Folio deep link verified.

Open:
- Surf multi-window architecture.
- Workspace window isolation and reuse.
- Personal daily editor runtime verification.

Decision:
Keep Surf single-instance architecture unchanged.
Implement multi-window support as a separate development track.
Continue Locus Phase 04.
