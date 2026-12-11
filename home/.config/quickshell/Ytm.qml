pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ytm (a YouTube Music CLI; optional, hidden when it isn't running). Every ytm command starts its daemon when
// none runs, so the poll only calls `ytm now --json` when the daemon is
// already alive (its socket + pid under $XDG_RUNTIME_DIR/ytm). Every 3 s.
Singleton {
    id: root

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/ytm"
    property bool running: false
    property var track: null
    property bool playing: false
    property bool paused: false
    property bool loading: false
    property real position: 0
    property real duration: 0
    property int volume: 0
    property bool liked: false
    property bool shuffle: false
    property bool repeat: false
    property string mood: ""
    property int upcoming: 0
    readonly property bool hasTrack: running && track !== null
    readonly property string title: track ? (track.title || "") : ""
    // ytm's Track: { id, title, artists (string), album (string), duration, thumb (URL or "") }
    readonly property string artist: track ? String(track.artists || "") : ""
    readonly property string album: track ? String(track.album || "") : ""
    readonly property string thumb: track ? String(track.thumb || "") : ""

    Process {
        id: poll
        command: ["sh", "-c",
            "d=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ytm; [ -S \"$d/ytm.sock\" ] || exit 3; "
            + "kill -0 \"$(cat \"$d/ytm.pid\" 2>/dev/null)\" 2>/dev/null || exit 3; exec \"$0\" now --json", root.bin]
        stdout: StdioCollector { id: pollOut }
        onExited: exitCode => {
            if (exitCode !== 0) { root.running = false; root.track = null; return; }
            try {
                const s = JSON.parse(pollOut.text);
                root.running = true;
                root.track = s.track || null;
                root.playing = !!s.playing;
                root.paused = !!s.paused;
                root.loading = !!s.loading;
                root.position = s.position || 0;
                root.duration = s.duration || 0;
                root.volume = s.volume || 0;
                root.liked = !!s.liked;
                root.shuffle = !!s.shuffle;
                root.repeat = !!s.repeat;
                root.mood = s.mood || "";
                root.upcoming = s.upcoming || 0;
            } catch (e) { root.running = false; }
        }
    }
    function refresh() { if (!poll.running) poll.running = true; }
    Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    // Explicit actions. They only make sense with the daemon up (a ytm
    // command would otherwise start it), so they are no-ops when it isn't.
    function cmd(args) {
        if (!running) return;
        Quickshell.execDetached([root.bin].concat(args));
        settle.restart();
    }
    function toggle() { cmd(["toggle"]); playing = !playing; }
    function next() { cmd(["next"]); }
    function prev() { cmd(["prev"]); }
    function volUp() { cmd(["vol", "+5"]); volume = Math.min(100, volume + 5); }
    function volDown() { cmd(["vol", "-5"]); volume = Math.max(0, volume - 5); }
    function like() { cmd(["like", liked ? "off" : "on"]); liked = !liked; }
    function seek(s) { cmd(["seek", String(Math.round(s))]); }
    // Opening the player is the one action allowed to start ytm.
    function openPlayer() { Quickshell.execDetached(["kitty", "--title", "ytm", "--class", "ytm", root.bin]); }
    Timer { id: settle; interval: 500; onTriggered: root.refresh() }
}
