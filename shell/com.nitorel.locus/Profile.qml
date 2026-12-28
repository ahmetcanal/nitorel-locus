import QtQuick
import QtQuick.Controls
import Quickshell.Io

Item {
    id: profile

    required property LocusTheme theme

    signal settingsRequested()
    signal browserRequested()

    property bool active: false
    property string sessionState: "checking"
    property string accountName: ""
    property string accountSubject: ""
    readonly property bool accessReady:
        sessionState === "verified" && accountSubject !== ""
    property string action: "status"
    property int sessionGeneration: 0

    height: 48

    function rejectSession(state, subject) {
        if (!subject || subject !== accountSubject)
            return

        if (["reauth_required", "account_mismatch",
             "logout_pending"].indexOf(state) < 0)
            return

        sessionGeneration += 1
        sessionState = state
        accountSubject = ""
        accountName = ""

        if (state === "account_mismatch")
            Qt.callLater(function() {
                profile.run("status")
            })
    }

    function run(command) {
        if (auth.running)
            return

        action = command
        sessionState = "checking"
        if (command !== "status") {
            sessionGeneration += 1
            accountSubject = ""
            accountName = ""
        }
        auth.command = [
            "bash", "-c",
            'exec "locus-auth" "$1"',
            "locus-auth", command
        ]
        auth.running = true

        // Sign-in continues in the browser, which Locus would cover.
        if (command === "login")
            browserRequested()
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
                    if (profile.sessionState !== "checking")
                        return

                    const data = JSON.parse(text)
                    if (data.state === "verified") {
                        if (!data.profile ||
                            typeof data.profile.sub !== "string" ||
                            !data.profile.sub.trim())
                            throw new Error("Invalid account identity")

                        if (profile.accountSubject !== data.profile.sub)
                            profile.sessionGeneration += 1

                        profile.accountSubject = data.profile.sub
                        profile.accountName =
                            data.profile.name || data.profile.email || ""
                        profile.sessionState = "verified"
                    } else if (
                        data.state !== "busy" &&
                        data.state !== "offline"
                    ) {
                        profile.accountName = ""
                        profile.accountSubject = ""
                    }

                    if (data.state !== "verified")
                        profile.sessionState = data.state

                } catch (e) {
                    profile.sessionState = "error"
                    profile.accountName = ""
                    profile.accountSubject = ""
                }
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0 &&
                profile.sessionState === "checking") {
                profile.sessionState = "error"
                profile.accountName = ""
                profile.accountSubject = ""
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: profile.theme.radiusSmall
        color: accountPointer.containsMouse ? profile.theme.heroGlassHover : profile.theme.heroGlass
        border.color: profile.theme.heroLine
        border.width: 1

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 9
            spacing: 8
            Rectangle {
                width: 7
                height: 7
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: profile.accessReady ? "#A3C9A8" : "#F2C48D"
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - 36)
                spacing: 1
                Text {
                    width: parent.width
                    text: profile.accountName || "Nitorel Account"
                    textFormat: Text.PlainText
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: profile.theme.heroInk
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    color: profile.theme.heroMuted
                    text: {
                        switch (profile.sessionState) {
                        case "verified": return "Verified"
                        case "signed_out": return "Sign in"
                        case "reauth_required": return "Sign in again"
                        case "logout_pending": return "Sign-out incomplete"
                        case "checking": return "Checking…"
                        case "busy": return "Session busy"
                        case "offline": return "Offline"
                        default: return "Unavailable"
                        }
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "⌄"
                font.pixelSize: 13
                color: profile.theme.heroMuted
            }
        }
        MouseArea {
            id: accountPointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: accountMenu.open()
        }
    }

    Menu {
        id: accountMenu

        y: profile.height + 6
        padding: 6

        background: Rectangle {
            implicitWidth: 202
            radius: profile.theme.radiusMedium
            color: profile.theme.surface
            border.width: 1
            border.color: profile.theme.outline
        }

        LocusMenuItem {
            theme: profile.theme
            text: "Settings"
            onTriggered: profile.settingsRequested()
        }

        MenuSeparator {
            padding: 6
            contentItem: Rectangle {
                implicitHeight: 1
                color: profile.theme.outline
            }
        }

        LocusMenuItem {
            theme: profile.theme
            text: "Verify session"
            onTriggered: profile.run("status")
        }

        LocusMenuItem {
            theme: profile.theme
            text: profile.sessionState === "reauth_required"
                ? "Sign in again" : "Sign in"
            enabled: !auth.running &&
                (profile.sessionState === "signed_out" ||
                 profile.sessionState === "reauth_required")
            onTriggered: profile.run("login")
        }

        LocusMenuItem {
            theme: profile.theme
            text: "Sign out"
            enabled: !auth.running
                && profile.sessionState !== "signed_out"
                && profile.sessionState !== "logout_pending"
            onTriggered: profile.run("logout")
        }

        LocusMenuItem {
            theme: profile.theme
            text: "Clear local session…"
            visible: profile.sessionState === "logout_pending"
            enabled: !auth.running
            onTriggered: recoveryDialog.open()
        }
    }

    LocusDialog {
        id: recoveryDialog
        theme: profile.theme
        acceptText: "Clear session"
        title: "Clear local session?"
        width: 320

        message: "Local credentials will be removed. Server-side token revocation is not guaranteed."

        onAccepted: profile.run("discard-session")
    }
}
