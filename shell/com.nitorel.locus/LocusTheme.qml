import QtQuick
import QtCore
import Quickshell.Io

QtObject {
    id: theme

    property string mode: appearanceSettings.appearance
    property bool systemDark: true

    readonly property bool dark:
        mode === "dark" || (mode === "system" && systemDark)

    readonly property string accentHex: appearanceSettings.accentColor
    readonly property color accentSeed: /^#[0-9a-fA-F]{6}$/.test(accentHex)
        ? accentHex : "#B8A3FF"

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r-a.r)*t, a.g + (b.g-a.g)*t,
                       a.b + (b.b-a.b)*t, 1)
    }

    function linear(c) {
        return c <= 0.04045 ? c/12.92 : Math.pow((c+0.055)/1.055, 2.4)
    }

    function luminance(c) {
        return 0.2126*linear(c.r) + 0.7152*linear(c.g) + 0.0722*linear(c.b)
    }

    function contrast(a, b) {
        const x = luminance(a), y = luminance(b)
        return (Math.max(x,y)+0.05)/(Math.min(x,y)+0.05)
    }

    readonly property color neutral:
        dark ? "#0A0D14" : "#F3F4F7"

    readonly property color neutralSurface:
        dark ? "#151A25" : "#FFFFFF"

    readonly property color foreground:
        dark ? "#F4F4F6" : "#191B23"

    readonly property color accent: accentSeed

    readonly property color background:
        mix(neutral, accent, dark ? 0.025 : 0.03)

    readonly property color surface:
        mix(neutralSurface, accent, dark ? 0.025 : 0.01)

    readonly property color elevated:
        mix(surface, foreground, dark ? 0.09 : 0.10)

    readonly property color field:
        mix(surface, background, dark ? 0.55 : 0.20)

    readonly property color selection:
        mix(surface, accent, dark ? 0.18 : 0.18)

    readonly property color hover:
        mix(surface, accent, 0.10)

    readonly property color outline:
        mix(mix(surface, foreground, dark ? 0.11 : 0.10), accent, 0.08)

    readonly property color muted:
        mix(foreground, background, 0.29)

    readonly property color shortcut:
        mix(foreground, background, 0.42)

    readonly property color accentInk:
        contrast(accent, background) >= 4.5
            ? accent : foreground

    readonly property color accentForeground:
        contrast(accent, Qt.rgba(0, 0, 0, 1)) >=
        contrast(accent, Qt.rgba(1, 1, 1, 1))
            ? "#000000" : "#FFFFFF"

    // The scene strip is dark artwork in both modes, so its colors are fixed.
    readonly property color heroInk: "#F5F2EB"
    readonly property color heroMuted: "#BCC3D0"
    readonly property color heroGlass: Qt.rgba(0.03, 0.045, 0.075, 0.66)
    readonly property color heroGlassHover: Qt.rgba(0.10, 0.13, 0.19, 0.78)
    readonly property color heroLine: Qt.rgba(1, 1, 1, 0.18)

    // Set from `locus-scene list`; the desktop decides which scene is active.
    property string sceneId: "06-synapse"

    property FontLoader displayLoader: FontLoader {
        source: "assets/fonts/outfit-medium.ttf"
    }
    readonly property string displayFamily:
        displayLoader.status === FontLoader.Ready ? displayLoader.name : "Inter"

    // Workspace colors are pastel; darken them until they read on light tiles.
    function legible(value) {
        let color = Qt.color(value)
        for (let step = 0; step < 12 && contrast(color, surface) < 3.2; step++)
            color = mix(color, foreground, 0.12)
        return color
    }

    onModeChanged: console.log("LOCUS_THEME mode=" + mode)
    onAccentHexChanged: console.log("LOCUS_THEME accent=" + accentHex)

    function setAccent(value) {
        if (!/^#[0-9a-fA-F]{6}$/.test(value))
            return false
        appearanceSettings.accentColor = value.toUpperCase()
        appearanceSettings.sync()
        return true
    }

    readonly property color success: dark ? "#A3C9A8" : "#287348"
    readonly property color warning: dark ? "#F2C48D" : "#92570C"
    readonly property color danger: dark ? "#E38B96" : "#B4384C"

    readonly property int radiusSmall: 10
    readonly property int radiusMedium: 14
    readonly property int radiusLarge:
        appearanceSettings.cornerRadius

    readonly property real panelOpacity:
        appearanceSettings.panelOpacity

    readonly property int launcherWidth:
        appearanceSettings.launcherWidth

    readonly property int launcherHeight:
        Math.max(620, Math.min(860, appearanceSettings.launcherHeight))

    readonly property real backdropDim:
        Math.max(0, Math.min(0.70, appearanceSettings.backdropDim))

    readonly property bool sceneMotion:
        appearanceSettings.sceneMotion

    readonly property bool sceneAccent:
        appearanceSettings.sceneAccent

    readonly property bool showShortcuts:
        appearanceSettings.showShortcuts

    function setWindowSize(w, h) {
        if (!Number.isFinite(Number(w)) || !Number.isFinite(Number(h)))
            return
        appearanceSettings.launcherWidth = Math.round(Math.max(560, Math.min(900, Number(w))))
        appearanceSettings.launcherHeight = Math.round(Math.max(620, Math.min(860, Number(h))))
        appearanceSettings.sync()
    }

    function setCustomization(key, value) {
        switch (key) {
        case "opacity":
            appearanceSettings.panelOpacity =
                Math.max(0.70, Math.min(1, Number(value)))
            break
        case "radius":
            appearanceSettings.cornerRadius =
                Math.round(Math.max(8, Math.min(32, Number(value))))
            break
        case "width":
            appearanceSettings.launcherWidth =
                Math.round(Math.max(560, Math.min(900, Number(value))))
            break
        case "height":
            appearanceSettings.launcherHeight =
                Math.round(Math.max(620, Math.min(860, Number(value))))
            break
        case "dim":
            appearanceSettings.backdropDim =
                Math.max(0, Math.min(0.70, Number(value)))
            break
        case "sceneMotion":
            appearanceSettings.sceneMotion = Boolean(value)
            break
        case "sceneAccent":
            appearanceSettings.sceneAccent = Boolean(value)
            break
        case "shortcuts":
            appearanceSettings.showShortcuts = Boolean(value)
            break
        default:
            return
        }
        appearanceSettings.sync()
    }
    readonly property int controlHeight: 40
    readonly property int spacing: 12
    readonly property int padding: 24

    readonly property string settingsPath:
        appearanceSettings.location

    function resetColor() {
        appearanceSettings.appearance = "system"
        appearanceSettings.accentColor = "#B8A3FF"
        appearanceSettings.sync()
    }

    function resetLauncher() {
        appearanceSettings.backdropDim = 0.28
        appearanceSettings.panelOpacity = 0.97
        appearanceSettings.cornerRadius = 24
        appearanceSettings.launcherWidth = 720
        appearanceSettings.launcherHeight = 720
        appearanceSettings.showShortcuts = true
        appearanceSettings.sync()
    }

    readonly property string themeScope:
        appearanceSettings.themeScope === "desktop" ? "desktop" : "locus"

    function setThemeScope(value) {
        if (value !== "locus" && value !== "desktop")
            return
        appearanceSettings.themeScope = value
        appearanceSettings.sync()
    }

    function setMode(value) {
        if (["system", "light", "dark"].indexOf(value) < 0)
            return

        appearanceSettings.appearance = value
        appearanceSettings.sync()
    }

    property Settings preferences: Settings {
        id: appearanceSettings
        location: StandardPaths.writableLocation(
            StandardPaths.ConfigLocation
        ) + "/nitorel-locus/settings.ini"

        category: "Appearance"
        property string appearance: "system"
        property string themeScope: "locus"
        property string accentColor: "#B8A3FF"
        property real panelOpacity: 0.97
        property int cornerRadius: 24
        property int launcherWidth: 720
        property int launcherHeight: 720
        property real backdropDim: 0.28
        property bool sceneMotion: true
        property bool sceneAccent: true
        property bool showShortcuts: true
    }

    property Process systemReader: Process {
        command: [
            "gsettings", "get",
            "org.gnome.desktop.interface", "color-scheme"
        ]

        stdout: StdioCollector {
            onStreamFinished: {
                const value = text.trim()
                if (value === "'prefer-dark'")
                    theme.systemDark = true
                else if (value === "'prefer-light'" ||
                         value === "'default'")
                    theme.systemDark = false
            }
        }
    }

    property Timer systemWatcher: Timer {
        interval: 3000
        repeat: true
        running: theme.mode === "system"
        triggeredOnStart: true

        onTriggered: {
            if (!theme.systemReader.running)
                theme.systemReader.running = true
        }
    }
}
