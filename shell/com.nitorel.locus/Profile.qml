import QtQuick
import QtQuick.Controls
import Quickshell.Io

Item {
    id: profile

    required property LocusTheme theme

    signal settingsRequested()

    property bool active: false
    property string sessionState: "checking"
    property string accountName: ""
    property string accountSubject: ""
    property string action: "status"

    height: 48

    function run(command) {
        if (auth.running)
            return

        action = command
        sessionState = "checking"
        accountSubject = ""
        accountName = ""
        auth.command = [
            "bash", "-c",
            'exec "locus-auth" "$1"',
            "locus-auth", command
        ]
        auth.running = true
    }

    onActiveChanged: {
        if (active)
            run("status")
    }

    Timer {
        interval: 60000
        repeat: true
        running: profile.active
            && profile.sessionState !== "reauth_required"
            && profile.sessionState !== "signed_out"
            && profile.sessionState !== "logout_pending"
        onTriggered: profile.run("status")
    }

    Process {
        id: auth

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    profile.sessionState = data.state

                    if (data.state === "verified") {
                        profile.accountSubject = data.profile.sub || ""
                        profile.accountName =
                            data.profile.name || data.profile.email || ""
                    } else {
                        profile.accountName = ""
                        profile.accountSubject = ""
                    }
                } catch (e) {
                    profile.sessionState = "error"
                }
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0 &&
                profile.sessionState === "checking")
                profile.sessionState = "error"
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: profile.theme.radiusMedium
        color: profile.theme.surface
        border.color: profile.theme.outline

        Row {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 9

            Rectangle {
                width: 8
                height: 8
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: profile.sessionState === "verified"
                    ? profile.theme.success : profile.theme.warning
            }

            Column {
                width: parent.width - 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    color: profile.theme.foreground
                    font.pixelSize: 13
                    text: profile.accountName || "Nitorel Account"
                }

                Text {
                    color: profile.theme.muted
                    font.pixelSize: 11

                    text: {
                        switch (profile.sessionState) {
                        case "verified": return "Verified session"
                        case "signed_out": return "Sign in"
                        case "reauth_required": return "Sign in again"
                        case "logout_pending": return "Sign-out incomplete"
                        case "checking": return "Checking session..."
                        default: return "Session unavailable"
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: accountMenu.open()
        }
    }

    Menu {
        id: accountMenu

        palette.window: profile.theme.background
        palette.windowText: profile.theme.foreground
        palette.base: profile.theme.surface
        palette.text: profile.theme.foreground
        palette.button: profile.theme.surface
        palette.buttonText: profile.theme.foreground
        palette.highlight: profile.theme.accent
        palette.highlightedText: profile.theme.accentForeground
        palette.mid: profile.theme.outline
        palette.dark: profile.theme.outline
        palette.light: profile.theme.elevated

        padding: 6

        background: Rectangle {
            radius: profile.theme.radiusMedium
            color: profile.theme.elevated
            border.color: profile.theme.outline
            border.width: 1
        }


        MenuItem {
            text: "Settings"
            onTriggered: profile.settingsRequested()
        }

        MenuSeparator {}

        MenuItem {
            text: "Verify session"
            onTriggered: profile.run("status")
        }

        MenuItem {
            text: profile.sessionState === "reauth_required"
                ? "Sign in again" : "Sign in"
            enabled: !auth.running &&
                (profile.sessionState === "signed_out" ||
                 profile.sessionState === "reauth_required")
            onTriggered: profile.run("login")
        }

        MenuItem {
            text: "Sign out"
            enabled: !auth.running
                && profile.sessionState !== "signed_out"
                && profile.sessionState !== "logout_pending"
            onTriggered: profile.run("logout")
        }

        MenuItem {
            text: "Clear local session..."
            visible: profile.sessionState === "logout_pending"
            enabled: !auth.running
            onTriggered: recoveryDialog.open()
        }
    }

    Dialog {
        id: recoveryDialog

        palette.window: profile.theme.background
        palette.windowText: profile.theme.foreground
        palette.base: profile.theme.surface
        palette.text: profile.theme.foreground
        palette.button: profile.theme.surface
        palette.buttonText: profile.theme.foreground
        palette.highlight: profile.theme.accent
        palette.highlightedText: profile.theme.accentForeground
        palette.mid: profile.theme.outline
        palette.dark: profile.theme.outline
        palette.light: profile.theme.elevated

        title: "Clear local session?"
        width: 320
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel

        contentItem: Text {
            text: "Local credentials will be removed. Server-side token revocation is not guaranteed."
            wrapMode: Text.WordWrap
            color: profile.theme.foreground
        }

        onAccepted: profile.run("discard-session")
    }
}
