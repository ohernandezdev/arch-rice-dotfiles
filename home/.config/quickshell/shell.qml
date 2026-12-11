//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Orchestration only. The bar is per-screen; transient surfaces (panels,
// launcher, toasts, OSD) exist once and present on a single screen: panels,
// launcher and OSD follow the focused monitor, toasts stay on the primary
// (DP-4 while connected, else focused). IPC and shortcuts have exactly one
// owner no matter how many displays are attached.
Scope {
    id: root

    property bool launcherOpen: false
    property string launcherMode: "applications"
    property bool notificationsOpen: false
    property bool sessionOpen: false
    property bool calendarOpen: false
    property bool networkOpen: false
    property bool systemOpen: false
    property bool levelsOpen: false
    property bool aiOpen: false
    property bool localModelOpen: false
    property bool musicOpen: false
    property bool orcaOpen: false
    property bool claudeOpen: false
    property bool captureOpen: false
    property string capturePath: ""
    property bool settingsOpen: false
    // One-shot: the Audio panel opens with its earbuds drawer unfolded.
    property bool levelsExpand: false
    property bool themeCarouselOpen: false

    // The screen that owns whatever is currently open, latched when it opens
    // and held until it closes. Panels used to derive their screen from the
    // live focused monitor, but follow_mouse means crossing a monitor changes
    // focus, which tore the panel down on one screen and rebuilt it on the
    // other mid-use. The screen is decided once, at the moment of opening.
    // Empty when nothing is open, which hands the decision back to focus.
    property string panelScreenName: ""

    // The launcher's frecency store. Owned here rather than inside Launcher:
    // the launcher instance lives inside each screen's drawer, so state inside
    // it is per-screen — and a store per screen would mean several stale
    // copies each rewriting the whole file from what they last saw, with the
    // second monitor erasing whatever the first launched. One owner, one file,
    // every launcher reads the same state.
    property var launchHistory: ({})
    property int launchHistoryRevision: 0
    readonly property real launchHalfLifeMs: 7 * 24 * 60 * 60 * 1000
    readonly property real historyRetentionMs: 90 * 24 * 60 * 60 * 1000

    readonly property var focusedScreen: {
        const monitor = Hyprland.focusedMonitor;
        const screens = Quickshell.screens;
        if (screens.length === 0) return null;
        if (monitor) {
            const match = screens.find(candidate => candidate.name === monitor.name);
            if (match) return match;
        }
        return screens[0];
    }

    // Toasts live on exactly one screen: the designated primary while it is
    // connected, otherwise wherever focus is. Computed from names (not object
    // identity) so a disconnected DP-4 degrades to follow-focus instead of
    // stranding toasts on a dead output.
    readonly property string toastScreenName: {
        const screens = Quickshell.screens;
        if (screens.length === 0) return "";
        // Matched on the monitor's model, not its connector name. DP connector
        // numbers are reassigned every time the dock is re-plugged -- DP-4 came
        // back as DP-6 after one unplug -- which silently stranded toasts on
        // follow-focus with nothing in the logs to say why.
        const desk = screens.find(candidate =>
            (candidate.model || "").includes("AW3425DW"));
        if (desk) return desk.name;
        const focused = focusedScreen;
        if (focused) return focused.name;
        return screens[0].name;
    }

    // Every transient surface, named once. Both "is anything open" and
    // "close everything" derive from this, so adding a panel cannot leave the
    // drawer's input mask behind — which is exactly what happened when the AI
    // panel was added and clicks stopped reaching it.
    readonly property var panelFlags: [
        "launcherOpen", "notificationsOpen", "sessionOpen", "calendarOpen",
        "networkOpen", "systemOpen", "levelsOpen", "aiOpen", "localModelOpen", "musicOpen", "orcaOpen", "claudeOpen", "settingsOpen", "themeCarouselOpen"
    ]

    readonly property bool anyPanelOpen: launcherOpen || notificationsOpen
        || sessionOpen || calendarOpen || networkOpen || systemOpen
        || levelsOpen || aiOpen || localModelOpen || musicOpen || orcaOpen || claudeOpen || settingsOpen || themeCarouselOpen

    function closePanels() {
        for (const flag of panelFlags) root[flag] = false;
        panelScreenName = "";
    }

    // Where a panel opening right now would go. Read once on open, never
    // re-read while it is up.
    function claimScreen() {
        const focused = root.focusedScreen;
        panelScreenName = focused ? focused.name : "";
    }

    // Only one transient surface at a time; opening one dismisses the rest.
    function show(target) {
        const wasOpen = root[target];
        closePanels();
        if (wasOpen) return;
        claimScreen();
        root[target] = true;
    }

    function showLauncher(mode) {
        const wasOpen = launcherOpen && launcherMode === mode;
        closePanels();
        launcherMode = mode;
        if (wasOpen) return;
        claimScreen();
        launcherOpen = true;
    }

    function toggleLauncher() { showLauncher("applications"); }
    function toggleClipboard() { showLauncher("clipboard"); }
    function toggleCalculator() { showLauncher("calculator"); }

    function toggleThemePicker() { show("themeCarouselOpen"); }

    function toggleNotifications() { show("notificationsOpen"); }
    function toggleNetwork() { show("networkOpen"); }
    function toggleSystem() { show("systemOpen"); }
    function toggleLevels() { show("levelsOpen"); }
    function toggleAi() { show("aiOpen"); }
    function toggleLocalModel() { show("localModelOpen"); }
    function toggleMusic() { show("musicOpen"); }
    function toggleOrca() { show("orcaOpen"); }
    function toggleClaude() { show("claudeOpen"); }
    function toggleAsk() { showLauncher("ask"); }
    // The capture card is its own small window (CapturePopup), not a drawer
    // panel: it doesn't close other panels or grab the whole screen.
    function showCapture(path) { captureOpen = false; capturePath = path; captureOpen = true; }
    function closeCapture() { captureOpen = false; }
    function toggleSettings() { show("settingsOpen"); }
    function showEarbuds() {
        if (levelsOpen) { closePanels(); return; }
        levelsExpand = true;
        show("levelsOpen");
    }
    function toggleSession() { show("sessionOpen"); }
    function toggleCalendar() { show("calendarOpen"); }

    // Weighted, not cumulative: every launch contributes a weight that halves
    // each launchHalfLifeMs, so if habits shift the launcher's order follows
    // within days instead of waiting for lifetime totals to catch up.
    // Timestamps older than historyRetentionMs are pruned on write.
    function recordLaunch(entry) {
        const now = Date.now();
        const cutoff = now - historyRetentionMs;
        const previous = launchHistory[entry.id] || {};
        const launches = (previous.launches || []).filter(timestamp =>
            typeof timestamp === "number" && timestamp >= cutoff);
        launches.push(now);

        launchHistory = Object.assign({}, launchHistory, {
            [entry.id]: { "count": launches.length, "launches": launches }
        });
        launchHistoryRevision++;
        launchHistoryFile.setText(JSON.stringify({
            "version": 1,
            "applications": launchHistory
        }, null, 2) + "\n");
    }

    IpcHandler {
        target: "shell"
        function launcher(): void { root.toggleLauncher(); }
        function clipboard(): void { root.toggleClipboard(); }
        function calculator(): void { root.toggleCalculator(); }
        function localModel(): void { root.toggleLocalModel(); }
        function music(): void { root.toggleMusic(); }
        function orca(): void { root.toggleOrca(); }
        function claude(): void { root.toggleClaude(); }
        function ask(): void { root.toggleAsk(); }
        function capture(path: string): void { root.showCapture(path); }
        function themePicker(): void { root.toggleThemePicker(); }
        function notifications(): void { root.toggleNotifications(); }
        function session(): void { root.toggleSession(); }
        function network(): void { root.toggleNetwork(); }
        function system(): void { root.toggleSystem(); }
        function levels(): void { root.toggleLevels(); }
        function settings(): void { root.toggleSettings(); }
        function earbuds(): void { root.showEarbuds(); }
        function close(): void { root.closePanels(); }
    }

    // Plain JSON beside the shell config — inspectable and hand-editable, no
    // database. blockWrites keeps the text property read-only; setText() is
    // the explicit write path and still works.
    FileView {
        id: launchHistoryFile
        path: "/home/sergio/.config/quickshell/launcher-history.json"
        printErrors: false // The file is created on the first application launch.
        blockWrites: true
        onLoaded: {
            try {
                root.launchHistory = JSON.parse(text()).applications || ({});
            } catch (error) {
                root.launchHistory = ({});
            }
            root.launchHistoryRevision++;
        }
        onLoadFailed: root.launchHistory = ({})
    }

    ShellState { id: sharedState }

    Variants {
        model: Quickshell.screens
        Drawers {
            required property var modelData
            screen: modelData
            shellState: sharedState
            shell: root
            toastScreenName: root.toastScreenName
        }
    }

    CapturePopup { shell: root }

    Variants {
        model: Quickshell.screens
        BarExclusion {
            required property var modelData
            screen: modelData
        }
    }
}
