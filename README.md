# Nitorel Locus

**Switch workspaces. Launch an app. Capture a thought.**

A keyboard-friendly workspace switcher and Nitorel command center for **Omarchy and Hyprland**.

[Download the signed package](https://github.com/ahmetcanal/nitorel-locus/releases/latest) · [Visit locus.nitorel.com](https://locus.nitorel.com/) · [Installation](#installation)

## What you can do

- **Navigate your desktop.** Jump between workspaces and launch applications from one menu. Local navigation works without a Nitorel account.
- **Capture without leaving your work.** Save quick notes to Dump, send material to Marks, check Habit, journal in Day, and search across your Nitorel workspace. Online actions require a connected Nitorel account.
- **Live in a scene.** Pick one of five living 4K wallpapers. Each one can bring its own accent color along.
- **Make it fit.** Choose Light, Dark, or System appearance, adjust the launcher size, surface and backdrop, or enable the optional three-island Omarchy bottom bar.

## Living scenes

Synapse, Archive, Genesis, Confluence and Deep Focus ship as a 3840x2160 still and a seamless
12-second loop. Choose them in Settings, Scenes, or from a terminal:

    locus-scene list
    locus-scene apply 06-synapse live
    locus-scene apply 06-synapse still
    locus-scene restore

Playback needs an Omarchy release with background loops (`backgrounds/loops`). There, Omarchy
shows the still on battery and when animations are off. Older releases show the still only.

The scenes are remastered from the 2720x1530 paintings in `design/masters`. Rebuild them with
`python3 design/render_scenes.py` (numpy, opencv-python-headless and ffmpeg).

## Locus Night theme

This repository is also an Omarchy theme:

    omarchy theme install https://github.com/ahmetcanal/nitorel-locus

With Omarchy 4.7 it is a supertheme: a clock, the date and the music that is playing stand in the
empty sky beside Synapse, and the lock screen matches. Your bar stays as you set it up, Nitorel
Island included. Older releases use the colors and scenes only.
The 4.7 parts pass the theme check of Omarchy's development branch; they have not run on a release yet.

The theme and the package are independent; you can use either without the other.

## Nitorel app

With the [Nitorel](https://github.com/ahmetcanal/nitorel-qt) app installed, the launcher and the
workspaces open Dump, Habit, Marks and Day inside it (`nitorel --open <app>`). A workspace brings the
Nitorel window along instead of opening a web page. Without the app they open in Nitorel Surf,
and without Surf in your default browser.

Dump, Marks, Habit and Day open as panels in Locus. Each card and panel has two buttons that continue
in the app or on the web in the default browser (`Ctrl+Enter` and `Shift+Enter` on a selected card).

The app does not have to be open. After signing in once, Locus itself captures and lists Dump notes,
saves and lists Marks links, tracks habits, writes and lists today's Day entries, and shows search
results in place. This needs an internet connection.

## Smart capture

Select text in any application and press `Super+Alt+N`. Locus saves it without opening: a link goes to
Marks, anything else becomes a Dump note. A notification says where it went. If the save fails, the
text is put on the clipboard so you can try again.

Add the shortcut to `~/.config/hypr/bindings.lua`:

    o.bind("SUPER + ALT + N", "Nitorel Locus: Smart Capture", "locus-grab")

With nothing selected it saves the copied text. Locus reads the selection and the clipboard only when
you press the shortcut, and skips copies that a password manager marks as secret. A Dump note holds up
to 2000 characters; longer text is not sent.

## Requirements

- Arch Linux
- Omarchy 4.5+ with its bundled Quickshell plugin host. Runtime smoke-tested on Omarchy 4.6.1; physical 4.5 runtime was not verified.
- Internet access for Nitorel account integrations

Local workspace navigation does not require a Nitorel account.

## Installation

Download the package and its detached signature
from [GitHub Releases](https://github.com/ahmetcanal/nitorel-locus/releases/latest).

Once per machine, add the Nitorel Release key. Without it pacman refuses a package that has its
signature file beside it:

    curl -fO https://locus.nitorel.com/nitorel-release.asc
    sudo pacman-key --add nitorel-release.asc
    sudo pacman-key --lsign-key EE580BE2D108B1D70D12A7C57F626B84181AA3E1

The last command trusts only the key with this fingerprint. The same file is in this repository at
`site/public/nitorel-release.asc`.

Install and activate. Pacman checks the signature when both files are in the same folder:

    sudo pacman -U nitorel-locus-0.6.5-1-any.pkg.tar.zst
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

[Nitorel Locus website](https://locus.nitorel.com/) · [Nitorel Surf browser](https://github.com/ahmetcanal/nitorel-surf)
