import QtQuick
import QtCore
import Quickshell.Io

QtObject {
    id: theme

    property string mode: appearanceSettings.appearance
    property bool systemDark: true

    readonly property bool dark:
        mode === "dark" || (mode === "system" && systemDark)

    readonly property color background: dark ? "#0A0D14" : "#F7F7FA"
    readonly property color surface: dark ? "#171D29" : "#FFFFFF"
    readonly property color elevated: dark ? "#202737" : "#F0F0F5"
    readonly property color foreground: dark ? "#F3EFE6" : "#20232D"
    readonly property color muted: dark ? "#B4B9C4" : "#606575"
    readonly property color accent: dark ? "#B8A3FF" : "#6948B5"
    readonly property color selection: dark ? "#302A45" : "#EAE3F8"
    readonly property color outline: dark ? "#343D50" : "#D7D8E2"
    readonly property color hover: dark ? "#252D3D" : "#ECECF3"
    readonly property color accentForeground: dark ? "#171221" : "#FFFFFF"
    readonly property color success: dark ? "#A3C9A8" : "#287348"
    readonly property color warning: dark ? "#F2C48D" : "#92570C"
    readonly property color danger: dark ? "#E38B96" : "#B4384C"

    readonly property int radiusSmall: 8
    readonly property int radiusMedium: 12
    readonly property int radiusLarge: 20
    readonly property int controlHeight: 40
    readonly property int spacing: 12
    readonly property int padding: 24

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
