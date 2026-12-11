pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// A `local-ai` CLI stack (optional), as one control center for the bar, the robot panel,
// Settings and the launcher's Ask mode.
//
// Rules (from ~/.claude/skills/local-ai/SKILL.md):
//   - polling never loads a model: the bar asks systemd only; `local-ai status
//     --json` (GET /health and /models, no completion) runs only while a
//     surface that shows its data is open (watchers > 0);
//   - one model at a time; `load` unloads the other;
//   - never --force; refuse to start/load below min_available_gb (30 GiB) of
//     MemAvailable and say why; the CLI's own guard (exit 3) is reported as is;
//   - every action is an explicit click.
Singleton {
    id: root

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/local-ai"
    // Optional piece: everything hides when the local-ai CLI isn't installed.
    property bool installed: false
    Process { command: ["test", "-x", root.bin]; running: true; onExited: code => root.installed = code === 0 }
    readonly property string url: "http://127.0.0.1:8080/v1"
    readonly property string defaultModel: "qwen4-35b-a3b-abliterated"
    readonly property var models: [
        { "id": "qwen4-35b-a3b-abliterated", "label": "Abliterated", "detail": "Unbound v1.2 · Basalt · default" },
        { "id": "qwen4-35b-a3b",             "label": "Stock",       "detail": "Qwen4 · Strata" },
        { "id": "qwen4-35b-a3b-cyber",       "label": "Cyber",       "detail": "security · Strata · ~37.5 GB RAM" }
    ]
    function modelLabel(id) {
        const m = models.find(entry => entry.id === id);
        return m ? m.label : id;
    }

    // ---- systemd (every 3 s; cheap, never touches the endpoint) -------------
    property string llmUnit: "inactive"     // local-ai-llm.service ActiveState
    property string comfyUnit: "inactive"   // local-ai-comfy.service
    readonly property string state:
        llmUnit === "active" || llmUnit === "reloading" ? "loaded"
        : llmUnit === "activating" ? "loading"
        : llmUnit === "deactivating" ? "unloading"
        : llmUnit === "failed" ? "failed" : "off"
    readonly property bool llmUp: state === "loaded"
    readonly property bool comfyUp: comfyUnit === "active" || comfyUnit === "activating"

    // ---- RAM guard ------------------------------------------------------------
    property real memAvailableGiB: -1
    property real minAvailableGiB: 30
    property real llmMemGiB: 0              // the LLM service's current RAM (status --json)
    // Loading another model frees the current one first, so its RAM counts.
    readonly property bool ramOkToStart: memAvailableGiB < 0 || memAvailableGiB >= minAvailableGiB
    readonly property bool ramOkToSwitch: memAvailableGiB < 0 || memAvailableGiB + llmMemGiB >= minAvailableGiB
    function ramMessage(switching) {
        const have = memAvailableGiB + (switching ? llmMemGiB : 0);
        return "Only " + have.toFixed(1) + " GiB of RAM free; a model needs "
            + minAvailableGiB.toFixed(0) + " GiB. Close something first (never --force).";
    }

    Process {
        id: unitProcess
        command: ["sh", "-c", "systemctl --user is-active local-ai-llm.service local-ai-comfy.service; "
                  + "awk '/^MemAvailable:/{print $2}' /proc/meminfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.llmUnit = lines[0] || "inactive";
                root.comfyUnit = lines[1] || "inactive";
                const kb = parseInt(lines[2]);
                if (!isNaN(kb)) root.memAvailableGiB = kb / 1048576;
            }
        }
    }
    function refresh() { if (!unitProcess.running) unitProcess.running = true; }
    Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    // ---- local-ai status --json, only while something shows it ---------------
    property int watchers: 0
    property var loadedModels: []
    property var gpu: null
    property bool statusKnown: false
    Process {
        id: statusProcess
        command: [root.bin, "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    const llm = (s.services || {}).llm || {};
                    root.loadedModels = llm.loaded_models || [];
                    root.gpu = s.gpu || null;
                    const mem = s.memory || {};
                    if (typeof mem.min_available_gb === "number") root.minAvailableGiB = mem.min_available_gb;
                    if (typeof mem.available_bytes === "number") root.memAvailableGiB = mem.available_bytes / 1073741824;
                    const unitMem = (llm.memory || {}).current_bytes;
                    root.llmMemGiB = typeof unitMem === "number" ? unitMem / 1073741824 : 0;
                    root.statusKnown = true;
                } catch (e) {}
            }
        }
    }
    function refreshStatus() { if (!statusProcess.running) statusProcess.running = true; }
    Timer {
        interval: 4000; repeat: true; triggeredOnStart: true
        running: root.watchers > 0
        onTriggered: root.refreshStatus()
    }
    onLlmUpChanged: if (!llmUp) { loadedModels = []; }

    // ---- actions (explicit clicks only) --------------------------------------
    property bool busy: false
    property string busyLabel: ""
    property string lastError: ""
    property string lastOk: ""
    function run(args, label, needsRam, switching) {
        if (busy) return;
        if (needsRam && !(switching ? ramOkToSwitch : ramOkToStart)) {
            lastOk = "";
            lastError = ramMessage(switching);
            return;
        }
        lastError = "";
        lastOk = "";
        busy = true;
        busyLabel = label;
        actionProcess.command = [root.bin].concat(args);
        actionProcess.running = true;
    }
    function start() { run(["up", "llm"], "Starting the LLM", true, false); }
    function stop() { run(["down", "llm"], "Stopping the LLM", false, false); }
    function load(id) { run(["load", id], "Loading " + modelLabel(id), true, true); }
    function unload() { run(["unload"], "Unloading", false, false); }
    function toComfy() { run(["up", "comfy"], "Switching the GPU to ComfyUI", false, false); }
    function stopComfy() { run(["down", "comfy"], "Stopping ComfyUI", false, false); }
    function setEnabled(on) { if (on) start(); else stop(); }

    Process {
        id: actionProcess
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: exitCode => {
            root.busy = false;
            const err = (actionErr.text || actionOut.text || "").trim().split("\n").filter(l => l.trim()).slice(-2).join(" ");
            if (exitCode === 3) root.lastError = "Refused by the memory guard: " + err;
            else if (exitCode !== 0) root.lastError = root.busyLabel + " failed (" + exitCode + "): " + err;
            else root.lastOk = root.busyLabel + " · done";
            root.busyLabel = "";
            root.refresh();
            root.refreshStatus();
        }
    }

    // Last answer speed from the launcher's Ask mode (no extra requests).
    property real lastTokS: 0
    property string lastAskModel: ""
}
