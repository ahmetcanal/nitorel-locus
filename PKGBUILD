pkgname=nitorel-locus
pkgver=0.6.6
pkgrel=1
pkgdesc="Personal knowledge workspace for Omarchy"
arch=('any')
license=('MIT')
url="https://github.com/ahmetcanal/nitorel-locus"
depends=('bash' 'python' 'quickshell' 'libsecret' 'jq' 'hyprland' 'glib2' 'xdg-utils' 'wl-clipboard' 'libnotify')
optdepends=('nitorel: open Dump, Habit, Marks and Day in the native app')
options=('!strip')

package() {
    local root="$startdir"
    local target="$pkgdir/usr/share/nitorel-locus"

    install -d "$target"/{bridge,workspace,shell,assets,backgrounds}

    install -m755 "$root"/bridge/locus-* "$target/bridge/"
    install -m644 "$root"/bridge/{applications,scenes}.json "$target/bridge/"
    install -d "$target/bridge/agents"
    install -m644 "$root"/bridge/agents/*.py "$target/bridge/agents/"

    install -m755 "$root"/workspace/locus-* "$target/workspace/"
    install -m644 "$root/workspace/spaces.json" "$target/workspace/"

    cp -a "$root/shell/com.nitorel.locus" "$target/shell/"
    # Keep the installed plugin root (and existing activation links) stable.
    jq --arg prefix "shell/com.nitorel.locus/" '
        .entryPoints |= with_entries(.value |= ltrimstr($prefix))
    ' "$root/manifest.json" > "$target/shell/com.nitorel.locus/manifest.json"
    cp -a "$root/assets/." "$target/assets/"
    cp -a "$root/backgrounds/." "$target/backgrounds/"

    install -m644 "$root/colors.toml" "$root/theme.toml" "$target/"
    install -Dm644 -t "$target/fonts/" "$root"/fonts/*
    install -m644 "$root/preview.png" "$target/"
    install -m644 "$root/README.md" "$target/"

    install -Dm644 "$root/LICENSE" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"
    install -m644 "$root/THIRD_PARTY_NOTICES.md" "$target/"


    install -d "$pkgdir/usr/bin"

    install -m755 "$root/scripts/locus-setup" \
        "$pkgdir/usr/bin/locus-setup"


    local cmd group
    for cmd in locus-scene locus-island locus-desktop-theme locus-config locus-auth locus-catalog locus-launch locus-mcp locus-grab locus-agents locus-context locus-space; do
        case "$cmd" in
            locus-context|locus-space) group=workspace ;;
            *) group=bridge ;;
        esac

        printf '#!/usr/bin/env bash\nexec "/usr/share/nitorel-locus/%s/%s" "$@"\n' \
            "$group" "$cmd" > "$pkgdir/usr/bin/$cmd"

        chmod 755 "$pkgdir/usr/bin/$cmd"
    done

    install -Dm644 \
        "$root/integrations/systemd/locus-auth.service" \
        "$pkgdir/usr/lib/systemd/user/locus-auth.service"

    install -Dm644 \
        "$root/integrations/systemd/locus-auth.timer" \
        "$pkgdir/usr/lib/systemd/user/locus-auth.timer"
}
