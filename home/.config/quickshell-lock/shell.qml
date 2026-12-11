import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

Scope {
    id: root

    property bool dryRun: Quickshell.env("HYPERION_LOCK_DRY_RUN") === "1"
    property string pendingPassword: ""
    property string status: "Enter your password"
    property string time: ""
    property string date: ""

    // The typed password, owned here rather than by a surface. Every monitor
    // gets its own lock surface and only one of them can hold keyboard focus,
    // but which one is the compositor's business: with follow_mouse the focus
    // crosses monitors on a cursor twitch. Keeping the buffer at the root means
    // keystrokes land in the same string no matter which surface received them,
    // so a half-typed password survives the cursor wandering off.
    property string buffer: ""

    // Exactly one surface draws the prompt: the built-in panel, which is the
    // one display guaranteed to be in front of you when the laptop is open.
    // Computed from names (not object identity) so with the lid shut and eDP-1
    // gone the prompt degrades to follow-focus rather than hiding on every
    // screen and leaving a dimmed wall with nowhere to type.
    readonly property string promptScreenName: {
        const screens = Quickshell.screens;
        if (screens.length === 0) return "";
        const names = screens.map(candidate => candidate.name);
        if (names.includes("eDP-1")) return "eDP-1";
        const monitor = Hyprland.focusedMonitor;
        if (monitor && monitor.name && names.includes(monitor.name)) return monitor.name;
        return names[0];
    }

    function authenticate(password) {
        if (!password || pam.active) return;

        pendingPassword = password;
        status = "Authenticating...";
        if (!pam.start()) {
            pendingPassword = "";
            status = "Could not start authentication";
        }
    }

    function submit() {
        const password = root.buffer;
        root.buffer = "";
        root.authenticate(password);
    }

    function authenticationFailed(message) {
        pendingPassword = "";
        buffer = "";
        status = message;
    }

    function setLockedHint(value) {
        Quickshell.execDetached([
            "gdbus", "call", "--system",
            "--dest", "org.freedesktop.login1",
            "--object-path", "/org/freedesktop/login1/session/auto",
            "--method", "org.freedesktop.login1.Session.SetLockedHint",
            value ? "true" : "false"
        ]);
    }

    function notifyIdle(method) {
        Quickshell.execDetached([
            "qs", "ipc", "--path", "/home/sergio/.config/quickshell-idle",
            "call", "idle", method
        ]);
    }

    PamContext {
        id: pam
        config: "login"
        user: Quickshell.env("USER")

        onPamMessage: {
            if (responseRequired) {
                respond(root.pendingPassword);
                root.pendingPassword = "";
            } else if (message) {
                root.status = message;
            }
        }

        onCompleted: result => {
            if (result === PamResult.Success) {
                root.setLockedHint(false);
                root.notifyIdle("lockReleased");
                sessionLock.locked = false;
                Qt.quit();
            } else {
                root.authenticationFailed("Incorrect password");
            }
        }

        onError: error => root.authenticationFailed("Authentication unavailable")
    }

    Process {
        id: clockProcess
        command: ["date", "+%H:%M|%A, %-d %B"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split("|");
                root.time = parts[0] || "";
                root.date = parts[1] || "";
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (!clockProcess.running) clockProcess.running = true;
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: !root.dryRun

        onSecureChanged: {
            if (secure) {
                root.setLockedHint(true);
                root.notifyIdle("lockSecure");
            }
        }

        WlSessionLockSurface {
            id: lockSurface
            color: Theme.base

            // Every monitor is covered and dimmed; only this one is dressed.
            readonly property bool isPromptSurface:
                lockSurface.screen.name === root.promptScreenName

            readonly property bool failed: root.status === "Incorrect password"
                || root.status === "Authentication unavailable"

            // The wallpaper you left behind, pushed well back.
            Image {
                anchors.fill: parent
                source: Theme.wallpaper
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Rectangle {
                anchors.fill: parent
                color: Theme.alpha(Theme.base, 0.82)
            }

            // Hidden with opacity rather than visible: an invisible item cannot
            // hold focus, and these off-monitor copies exist precisely to keep
            // catching keystrokes when the compositor hands one of them focus.
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(360, parent.width - 48)
                spacing: 6
                opacity: lockSurface.isPromptSurface ? 1 : 0

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.time
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: 68
                    font.weight: Font.Medium
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.date
                    color: Theme.textDim
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                }

                Item { Layout.preferredHeight: 30 }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50
                    radius: Theme.radiusSmall
                    color: Theme.alpha(Theme.surface, 0.9)
                    border.width: 1
                    border.color: lockSurface.failed ? Theme.critical
                        : passwordInput.activeFocus ? Theme.accent : Theme.border
                    Behavior on border.color { ColorAnimation { duration: Theme.motionMicro } }

                    Text {
                        id: lockGlyph
                        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                        text: Icons.lock
                        font.family: Theme.fontIcon
                        font.pixelSize: 14
                        color: lockSurface.failed ? Theme.critical : Theme.alpha(Theme.accent, 0.85)
                    }

                    TextInput {
                        id: passwordInput
                        anchors {
                            left: lockGlyph.right; leftMargin: 13
                            right: parent.right; rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        height: parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData
                        passwordCharacter: "•"
                        enabled: !pam.active
                        font.family: Theme.fontMono
                        font.pixelSize: 16
                        focus: true

                        // Two-way sync by hand: binding text to root.buffer would
                        // be destroyed by the first keypress, leaving this copy
                        // deaf to later clears. The guards stop the loop.
                        onTextChanged: if (text !== root.buffer) root.buffer = text

                        Connections {
                            target: root
                            function onBufferChanged() {
                                if (passwordInput.text !== root.buffer)
                                    passwordInput.text = root.buffer;
                            }
                        }

                        onAccepted: root.submit()

                        Component.onCompleted: Qt.callLater(forceActiveFocus)
                    }
                }

                Item { Layout.preferredHeight: 4 }

                Text {
                    Layout.fillWidth: true
                    text: root.status
                    color: lockSurface.failed ? Theme.critical : Theme.textDim
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                }

                Text {
                    Layout.fillWidth: true
                    text: pam.active ? "" : "↵  unlock"
                    color: Theme.textFaint
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                }
            }
        }
    }
}
