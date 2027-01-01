# Nitorel Locus: Development State

Updated: 2027-01-01
Release: 0.6.5-1

## Product

Local-first command center for Omarchy: a Quickshell UI, Python bridges and the Nitorel MCP server.

## Done

| Area | Since |
|---|---|
| OAuth, system keyring and MCP foundation | 0.1.0 |
| Application and workspace registry | 0.1.0 |
| Dump capture, Marks quick save, Habit, Day and search | 0.1.0 |
| Signed Arch package | 0.1.0 |
| Living scenes | 0.3.0 |
| Records inside Locus, workspaces in the Nitorel app | 0.5.0 |
| Day and Marks as panels | 0.6.0 |
| Smart capture (`locus-grab`) | 0.6.2 |
| Locus Night theme and Nitorel Island for the Omarchy 4.7 bar | 0.6.4 |
| Workspaces and apps open without Nitorel or Surf installed | 0.6.5 |

## Open

- **Omarchy 4.7.** The theme and the bar support were only checked against Omarchy's development
  branch. On a release candidate, run `tests/test-island.py` with `NITOREL_TEST_STOCK` set to its
  `Bar.qml`, and `tests/test-theme.py`, then look at the clock, the lock screen and the islands.
- **AUR.** The package is not published there yet. See below.
- **Release key.** It expires on 2028-12-01. Extend it before then and replace
  `site/public/nitorel-release.asc`, or new installs fail.
- **Session checks from December.** There is no record that these were tried on a real desktop: an
  access token that expires by itself, a capture retried after the connection returns, and two
  accounts on one machine.

## Next feature

An offline queue for smart capture. Today a failed save leaves the text on the clipboard.

## Decisions

- One OAuth session. Tokens never reach QML.
- MCP is the integration boundary: no new backend.
- A retry never writes twice.
- Surf keeps its single-instance architecture.
- Plugin backups stay outside the scanned plugin directory.

## Tests

GitHub Actions runs the Python tests, both package builds and the site test. These need an Omarchy
desktop and stay manual: `tests/test-omarchy-plugin.sh` (QML lint) and `tests/test-spaces.sh`.

## Publishing to the AUR

After a release is tagged, on Arch and from the release commit:

    scripts/aur-pkgbuild
    cd dist/aur && makepkg -si

If the package works, copy `PKGBUILD` and `.SRCINFO` to the AUR repository and push. Leave the
source archive out.
