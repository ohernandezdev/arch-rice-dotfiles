import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    property bool sessionLocked: false
    property bool waitingForSleepValue: false
    // Two independent, persisted choices (settings.json beside this file):
    //   stayAwake — screens never blank and the machine never idle-suspends.
    //   autoLock  — lock the session after 5 min idle.
    // Locking before sleep is not optional and ignores both.
    property bool stayAwake: false
    property bool autoLock: true
    property bool settingsLoaded: false
    property bool forcedBlank: false
    property bool acOnline: false
    property bool powerStateKnown: false

    // hl.dsp.dpms() toggles regardless of its arguments, so every DPMS change
    // goes through a helper that reads the current state first.
    readonly property string dpmsScript: "/home/sergio/.config/quickshell-idle/dpms.sh"

    function lockSession() {
        Quickshell.execDetached([
            "quickshell", "--daemonize", "--no-duplicate", "--path",
            "/home/sergio/.config/quickshell-lock"
        ]);
    }

    function handleLoginLine(line) {
        if (line.includes("member=PrepareForSleep")) {
            waitingForSleepValue = true;
        } else if (waitingForSleepValue && line.includes("boolean true")) {
            waitingForSleepValue = false;
            lockSession();
        } else if (waitingForSleepValue && line.includes("boolean false")) {
            waitingForSleepValue = false;
            if (!sessionLocked && !sleepInhibitor.running) sleepInhibitor.running = true;
        }
    }

    IpcHandler {
        target: "idle"

        function lockSecure(): void {
            root.sessionLocked = true;
            sleepInhibitor.running = false;
        }

        function lockReleased(): void {
            root.sessionLocked = false;
            if (!sleepInhibitor.running) sleepInhibitor.running = true;
        }

        function setStayAwake(value: bool): void {
            root.stayAwake = value;
            if (value) {
                suspendTimer.stop();
                Quickshell.execDetached([root.dpmsScript, "on"]);
            }
            root.saveSettings();
        }

        function setAutoLock(value: bool): void {
            root.autoLock = value;
            root.saveSettings();
        }

        // Bedtime (Stream Deck: hold the moon key): screens off now; the next
        // keyboard/mouse input turns them on again (and repaints the desk
        // RGB, which the deck turned off). Hyprland's *_enables_dpms are off,
        // so blankWake below does the waking.
        function blankScreens(): void {
            blankWake.seenIdle = false;
            root.forcedBlank = true;
            Quickshell.execDetached([root.dpmsScript, "off"]);
        }

        function wakeScreens(): void {
            root.forcedBlank = false;
            Quickshell.execDetached([root.dpmsScript, "on"]);
        }

        // {"stayAwake": bool, "autoLock": bool} for the main shell's toggles.
        function state(): string {
            return JSON.stringify({ stayAwake: root.stayAwake, autoLock: root.autoLock });
        }
    }

    Process {
        id: sleepInhibitor
        command: [
            "systemd-inhibit",
            "--what=sleep",
            "--mode=delay",
            "--who=Hyperion Quickshell",
            "--why=Secure the session before sleep",
            "sleep", "infinity"
        ]
        running: true
    }

    Process {
        command: [
            "dbus-monitor", "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"
        ]
        running: true

        stdout: SplitParser {
            onRead: data => root.handleLoginLine(data)
        }
    }

    IdleMonitor {
        timeout: 300
        enabled: root.autoLock
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) root.lockSession();
        }
    }

    IdleMonitor {
        timeout: 360
        enabled: !root.stayAwake
        respectInhibitors: true
        onIsIdleChanged: {
            Quickshell.execDetached([root.dpmsScript, isIdle ? "off" : "on"]);
        }
    }

    // Wakes the screens after blankScreens(): becomes idle 1 s after the
    // blank, then any input ends the idle.
    IdleMonitor {
        id: blankWake
        property bool seenIdle: false
        timeout: 1
        enabled: root.forcedBlank
        respectInhibitors: false
        onIsIdleChanged: {
            if (!root.forcedBlank) return;
            if (isIdle) {
                seenIdle = true;
            } else if (seenIdle) {
                root.forcedBlank = false;
                Quickshell.execDetached([root.dpmsScript, "on"]);
            }
        }
    }

    // Suspend (battery only, see below). Sleep always locks first through
    // PrepareForSleep, so this does not need autoLock.
    IdleMonitor {
        timeout: 600
        enabled: !root.stayAwake
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) suspendTimer.restart();
        }
    }

    function saveSettings() {
        if (!settingsLoaded) return;
        settingsFile.setText(JSON.stringify({
            stayAwake: stayAwake,
            autoLock: autoLock
        }, null, 2) + "\n");
    }

    // Hand-editable JSON; missing file means the defaults above.
    FileView {
        id: settingsFile
        path: "/home/sergio/.config/quickshell-idle/settings.json"
        printErrors: false
        blockWrites: true
        onLoaded: {
            try {
                const saved = JSON.parse(text());
                if (typeof saved.stayAwake === "boolean") root.stayAwake = saved.stayAwake;
                if (typeof saved.autoLock === "boolean") root.autoLock = saved.autoLock;
            } catch (error) {}
            root.settingsLoaded = true;
        }
        onLoadFailed: root.settingsLoaded = true
    }

    // Keep the display-off and lock timers active on AC, but do not suspend
    // the machine there (a desktop with no battery counts as AC). The state is read from the kernel power-supply API so
    // a fully charged battery still counts as plugged in.
    Process {
        id: powerProcess
        command: ["sh", "-c",
            "ac=0; bat=0; for dir in /sys/class/power_supply/*; do [ -d \"$dir\" ] || continue; " +
            "[ \"$(cat \"$dir/scope\" 2>/dev/null)\" = Device ] && continue; " +
            "type=$(cat \"$dir/type\" 2>/dev/null); [ \"$type\" = Battery ] && { bat=1; continue; }; " +
            "[ \"$(cat \"$dir/online\" 2>/dev/null)\" = 1 ] && ac=1; done; [ $bat = 0 ] && ac=1; printf '%s\\n' \"$ac\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.acOnline = text.trim() === "1";
                root.powerStateKnown = true;
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: if (!powerProcess.running) powerProcess.running = true
    }

    Timer {
        id: suspendTimer
        interval: 750
        onTriggered: {
            if (root.powerStateKnown && !root.acOnline)
                Quickshell.execDetached(["systemctl", "suspend"]);
        }
    }
}
