# Nitorel Locus

**A place for thought.**

A personal knowledge workspace and command center
for Omarchy and Hyprland.

## Features

- Workspace-based navigation
- Application launcher
- Dump quick capture
- Marks quick save
- Habit tracking
- Day journal and mood
- Unified knowledge search
- Light, Dark and System appearance
- Adjustable launcher dimensions and optional desktop theme integration
- Optional three-island Omarchy bottom bar
- Nitorel OAuth and MCP integration

## Requirements

- Arch Linux
- Omarchy 4.5 or newer with its bundled Quickshell plugin host
- Internet access for Nitorel account integrations

Local workspace navigation does not require a Nitorel account.

## Installation

Download the package and its detached signature
from GitHub Releases.

Verify the signature using the trusted Nitorel Release key.

Signing key fingerprint:

    EE580BE2D108B1D70D12A7C57F626B84181AA3E1

Install and activate:

    sudo pacman -U nitorel-locus-0.2.0-2-any.pkg.tar.zst
    locus-setup install
    omarchy-restart-shell

## Update

Install the newer signed package using pacman,
then restart the Omarchy shell.

## Plugin layout and validation

The root manifest is the source of truth for repository discovery. Its entry
points are the existing menu and bar widget in the same QML directory.
The Pacman build rebases only those paths into an installed manifest at
`/usr/share/nitorel-locus/shell/com.nitorel.locus`, retaining the existing
`locus-setup` activation link and plugin ID. Use the signed package for normal
installation: cloning the QML alone does not install the `locus-*` commands,
their OAuth integration, or the systemd user units. Do not enable a second
clone of the same plugin ID alongside the package.

Run `bash tests/test-omarchy-plugin.sh` on Omarchy to validate the source and
installed layout and lint all QML against the real shell imports.

## Uninstall

    locus-setup uninstall
    sudo pacman -R nitorel-locus
    omarchy-restart-shell

Uninstallation preserves user preferences and credentials.
Sign out before uninstalling if you wish to revoke the session.

## Privacy

OAuth credentials are stored through Secret Service.
Appearance preferences are stored locally.
Nitorel integrations communicate with Nitorel services.

## Status

Early release. Developed and tested on Omarchy.
Other environments are not officially supported.

## License

Source code: MIT.
Visual assets: see THIRD_PARTY_NOTICES.md.

## Project

https://github.com/chaoticbrainst-stack/nitorel-locus
