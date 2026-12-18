import QtQuick
import QtCore
import Quickshell.Io

QtObject {
    id: theme

    property string mode: appearanceSettings.appearance
    property bool systemDark: true

    readonly property bool dark:
        mode === "dark" || (mode === "system" && systemDark)

    property string accentHex: appearanceSettings.accentColor

    readonly property color accent: accentHex

    function mix(a, b, amount) {
        return Qt.rgba(
            a.r * (1 - amount) + b.r * amount,
            a.g * (1 - amount) + b.g * amount,
            a.b * (1 - amount) + b.b * amount,
            1
        )
    }

    readonly property color baseBackground:
        dark ? "#0C0E14" : "#F7F7FA"

    readonly property color baseSurface:
        dark ? "#171923" : "#FFFFFF"

    readonly property color background:
        mix(baseBackground, accent, dark ? 0.07 : 0.035)

    readonly property color surface:
        mix(baseSurface, accent, dark ? 0.09 : 0.045)

    readonly property color elevated:
        mix(surface, accent, 0.12)

    readonly property color foreground:
        dark ? "#F3EFEF" : "#20232D"

    readonly property color muted:
        mix(foreground, background, 0.38)

    readonly property color shortcut:
        mix(foreground, background, 0.52)

    readonly property color selection:
        mix(surface, accent, 0.22)

    readonly property color outline:
        mix(surface, accent, 0.24)

    readonly property color hover:
        mix(surface, accent, 0.15)

    readonly property color accentForeground:
        (accent.r * 0.299 +
         accent.g * 0.587 +
         accent.b * 0.114) > 0.55
        ? "#111118" : "#FFFFFF"

    function setAccent(value) {
        if (!/^#[0-9a-fA-F]{6}$/.test(value))
            return false

        appearanceSettings.accentColor = value
        appearanceSettings.sync()
        return true
    }

    readonly property color success: dark ? "#A3C9A8" : "#287348"
    readonly property color warning: dark ? "#F2C48D" : "#92570C"
    readonly property color danger: dark ? "#E38B96" : "#B4384C"

    readonly property int radiusSmall: 8
    readonly property int radiusMedium: 12
    readonly property int radiusLarge:
        appearanceSettings.cornerRadius

    readonly property real panelOpacity:
        appearanceSettings.panelOpacity

    readonly property int launcherWidth:
        appearanceSettings.launcherWidth

    readonly property bool showShortcuts:
        appearanceSettings.showShortcuts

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

    function resetAppearance() {
        appearanceSettings.appearance = "system"
        appearanceSettings.accentColor = "#B8A3FF"
        appearanceSettings.panelOpacity = 0.92
        appearanceSettings.cornerRadius = 24
        appearanceSettings.launcherWidth = 720
        appearanceSettings.showShortcuts = true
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
        property string accentColor: "#B8A3FF"
        property real panelOpacity: 0.92
        property int cornerRadius: 24
        property int launcherWidth: 720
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
