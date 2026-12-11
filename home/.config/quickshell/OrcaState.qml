pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Orca (bots + coding agents; optional), read through its CLI only:
// `worktree ps --json --since 1d` and `bot list --json` every 45 s. The CLI is
// called by full path: /usr/bin/orca is GNOME's screen reader.
// "Needs you" = a workspace whose agent waits on you (permission prompt or
// blocked). Clicks only open/focus things in Orca; nothing is ever sent,
// approved or started from here.
Singleton {
    id: root

    readonly property string cli: "/opt/Orca/resources/bin/orca-ide"
    // Optional piece: the bar module hides when Orca isn't installed.
    property bool installed: false
    Process { command: ["test", "-x", root.cli]; running: true; onExited: code => root.installed = code === 0 }
    readonly property var waitingStates: ["permission", "blocked", "waiting", "needs-input", "input"]
    property bool reachable: false
    property var workspaces: []      // [{ id, name, bot, status, needsYou, working, agents, lastMessage, prompt, lastActivityAt }]
    property var bots: []            // [{ name, paused, chats }]
    property var agents: []          // [{ address, workspace, bot, agentType, state, title }] open agents, busiest first
    property int needsYouCount: 0
    property int workingCount: 0     // agents in state "working"
    property bool primed: false
    property var seenNeedsYou: ({})

    function isWaiting(s) { return waitingStates.indexOf(s) >= 0; }

    Process {
        id: psProcess
        command: [root.cli, "worktree", "ps", "--json", "--since", "1d"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text).result;
                    const rows = (res.worktrees || []).map(w => {
                        const agents = w.agents || [];
                        const waitingAgent = agents.find(a => root.isWaiting(a.state));
                        const latest = agents.find(a => a.lastAssistantMessage) || agents[0] || null;
                        return {
                            "id": w.worktreeId,
                            "name": w.displayName || w.branch || w.repo || "",
                            "repo": w.repo || "",
                            "bot": w.bot || "",
                            "status": w.status || "",
                            "needsYou": root.isWaiting(w.status) || !!waitingAgent,
                            "working": agents.filter(a => a.state === "working").length,
                            "agentCount": agents.length,
                            "agentType": latest ? (latest.agentType || "") : "",
                            "lastMessage": latest ? (latest.lastAssistantMessage || "") : "",
                            "prompt": latest ? (latest.prompt || "") : "",
                            "lastActivityAt": w.lastActivityAt || 0
                        };
                    });
                    rows.sort((a, b) => (b.needsYou - a.needsYou) || (b.working - a.working) || (b.lastActivityAt - a.lastActivityAt));
                    root.workspaces = rows;
                    const agentRows = [];
                    for (const w of (res.worktrees || [])) for (const a of (w.agents || [])) {
                        if (!a.address) continue;
                        agentRows.push({
                            "address": a.address,
                            "workspace": w.displayName || w.branch || w.repo || "",
                            "bot": w.bot || "",
                            "agentType": a.agentType || "",
                            "state": a.state || "",
                            "title": a.conversationName || a.taskTitle || a.displayName || ""
                        });
                    }
                    const rank = st => st === "working" ? 0 : root.isWaiting(st) ? 1 : 2;
                    agentRows.sort((x, y) => rank(x.state) - rank(y.state));
                    const seen = {};
                    const uniq = agentRows.filter(a => seen[a.address] ? false : (seen[a.address] = true));
                    // Two chats with the same name in one workspace: tell them apart.
                    const counts = {};
                    for (const a of uniq) counts[a.workspace + "|" + a.title] = (counts[a.workspace + "|" + a.title] || 0) + 1;
                    for (const a of uniq) if (counts[a.workspace + "|" + a.title] > 1) a.title = (a.title || "chat") + " #" + a.address.slice(-4);
                    root.agents = uniq;
                    root.needsYouCount = rows.filter(r => r.needsYou).length;
                    root.workingCount = rows.reduce((n, r) => n + r.working, 0);
                    root.reachable = true;
                    root.notifyNew(rows);
                } catch (e) { root.reachable = false; }
            }
        }
    }
    Process {
        id: botProcess
        command: [root.cli, "bot", "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.bots = (JSON.parse(text).result.bots || []).map(b => ({
                        "name": b.name, "paused": !!b.paused, "agent": b.agent || "",
                        "chats": (b.chats || {}).count || 0
                    }));
                } catch (e) {}
            }
        }
    }

    // A toast when a workspace newly starts waiting on you (not on the first
    // read after login, which would flood).
    function notifyNew(rows) {
        const now = {};
        for (const r of rows) if (r.needsYou) {
            now[r.id] = true;
            if (primed && !seenNeedsYou[r.id])
                Quickshell.execDetached(["notify-send", "-a", "Orca", "-i", "orca-ide",
                    "Needs you · " + r.name, (r.bot ? r.bot + " · " : "") + (r.lastMessage || r.prompt || "").slice(0, 160)]);
        }
        seenNeedsYou = now;
        primed = true;
    }

    function refresh() {
        if (!psProcess.running) psProcess.running = true;
        if (!botProcess.running) botProcess.running = true;
    }
    Timer { interval: 45000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    // ---- explicit clicks ----------------------------------------------------
    function openOrca() { Quickshell.execDetached(["/opt/Orca/orca-ide"]); }
    function focusWorkspace(id) {
        Quickshell.execDetached(["sh", "-c", "\"$0\" worktree activate --worktree \"$1\" >/dev/null 2>&1; exec /opt/Orca/orca-ide",
            root.cli, id]);
    }
    function openBotChat(name) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/rice-orca-bot-chat", name]);
    }
}
