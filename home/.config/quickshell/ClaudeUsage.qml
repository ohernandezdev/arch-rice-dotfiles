pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Claude Code usage per account, as cswap (claude-swap) already stores it:
// cswap-auto keeps ~/.local/share/claude-swap/cache/usage.json fresh. This
// only reads that cache (no network, no tokens) plus the active account's
// email from ~/.claude.json's oauthAccount. Every 60 s.
Singleton {
    id: root

    property string activeEmail: ""
    property var accounts: []        // [{ email, h5, d7, d7Reset, h5Reset, fresh, active }]
    property bool known: false
    readonly property var active: accounts.find(a => a.active) || null
    // % LEFT of the active account's week (what the upstream bar showed).
    readonly property real weekLeft: active && active.d7 !== null ? Math.max(0, 100 - active.d7) : -1
    readonly property real fiveLeft: active && active.h5 !== null ? Math.max(0, 100 - active.h5) : -1
    // "name · org": several accounts can share the same local part.
    function shortName(email) {
        const parts = (email || "").split("@");
        const org = (parts[1] || "").split(".")[0];
        return parts[0] + (org && org !== "gmail" ? " · " + org : org === "gmail" ? " · gmail" : "");
    }

    Process {
        id: read
        command: ["sh", "-c",
            "jq -r '.oauthAccount.emailAddress // empty' \"$HOME/.claude.json\" 2>/dev/null; "
            + "jq -c '[.accounts | to_entries[] | {slot: .key, email: .value.email, fetchedAt: .value.fetchedAt, "
            + "h5: .value.lastGood.five_hour.pct, h5Reset: .value.lastGood.five_hour.resets_at, "
            + "d7: .value.lastGood.seven_day.pct, d7Reset: .value.lastGood.seven_day.resets_at}]' "
            + "\"$HOME/.local/share/claude-swap/cache/usage.json\" 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.activeEmail = lines[0] || "";
                try {
                    const now = Date.now() / 1000;
                    const rows = JSON.parse(lines[1] || "[]").map(r => ({
                        "email": r.email || "",
                        "slot": String(r.slot || ""),
                        "h5": typeof r.h5 === "number" ? r.h5 : null,
                        "d7": typeof r.d7 === "number" ? r.d7 : null,
                        "h5Reset": r.h5Reset || "",
                        "d7Reset": r.d7Reset || "",
                        // Older than a day = cswap stopped polling it (disabled).
                        "fresh": (now - (r.fetchedAt || 0)) < 86400,
                        "active": (r.email || "") === lines[0]
                    }));
                    rows.sort((a, b) => (b.active - a.active) || (b.fresh - a.fresh)
                        || ((a.d7 === null ? 101 : a.d7) - (b.d7 === null ? 101 : b.d7)));
                    root.accounts = rows;
                    root.known = rows.length > 0;
                } catch (e) { root.known = false; }
            }
        }
    }
    function refresh() { if (!read.running) read.running = true; }
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    function resetText(iso) {
        if (!iso) return "";
        const ms = Date.parse(iso) - Date.now();
        if (isNaN(ms)) return "";
        if (ms <= 0) return "reset";
        const h = Math.floor(ms / 3600000), d = Math.floor(h / 24);
        return d >= 1 ? "resets in " + d + "d " + (h % 24) + "h" : "resets in " + h + "h " + Math.floor(ms % 3600000 / 60000) + "m";
    }
    function openTui() { Quickshell.execDetached(["kitty", "--title", "cswap", Quickshell.env("HOME") + "/.local/bin/cswap", "tui"]); }
}
