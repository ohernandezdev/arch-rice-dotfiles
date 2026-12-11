import QtQuick
import QtQuick.Layouts
import Quickshell

// Local AI control center (the robot). Data and actions live in LocalAi:
// systemd for the state, `local-ai status --json` only while this is open,
// and `local-ai up|down|load|unload` on explicit clicks only.
Popover {
    id: localModel
    required property var shellState

    open: shell.localModelOpen
    cardWidth: 460
    cardHeight: Math.ceil(column.implicitHeight + 36)

    onEffectiveOpenChanged: {
        LocalAi.watchers += effectiveOpen ? 1 : -1;
        if (effectiveOpen) LocalAi.refresh();
    }

    readonly property string state: LocalAi.state
    readonly property bool up: LocalAi.llmUp
    readonly property var stateInfo: ({
        "loaded":    { "label": "Running",  "tone": Theme.ok },
        "loading":   { "label": "Starting", "tone": Theme.warn },
        "unloading": { "label": "Stopping", "tone": Theme.warn },
        "failed":    { "label": "Failed",   "tone": Theme.critical },
        "off":       { "label": "Off",      "tone": Theme.textDim }
    })
    readonly property var info: stateInfo[state] || stateInfo.off
    readonly property string loaded: LocalAi.loadedModels.length > 0 ? LocalAi.loadedModels[0] : ""
    readonly property var loadedEntry: LocalAi.models.find(m => m.id === loaded) || null

    function gb(mib) { return (mib / 1024).toFixed(1); }

    property bool urlCopied: false
    Timer { id: urlCopiedTimer; interval: 1200; onTriggered: localModel.urlCopied = false }

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property string glyph: ""
        property bool enabledChip: true
        property color tone: Theme.text
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        radius: Theme.radiusSmall
        color: Theme.platter
        opacity: enabledChip ? 1 : 0.45
        Row {
            anchors.centerIn: parent
            spacing: 7
            Text {
                visible: chip.glyph.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: chip.glyph
                color: chip.tone
                font.family: Theme.fontIcon; font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                color: chip.tone
                font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
            }
        }
        StateLayer { enabled: chip.enabledChip; onClicked: chip.clicked() }
    }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: Icons.localModel; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 12 }
            Text {
                text: "LOCAL AI"
                color: Theme.accentText
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "127.0.0.1:8080"
                color: Theme.textFaint
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption
            }
        }

        // ---- State tile: the switch starts/stops local-ai-llm.service ----------
        Platter {
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            color: localModel.up ? Theme.alpha(Theme.ok, 0.12) : Theme.platter
            Behavior on color { ColorAnimation { duration: Theme.durationEffects } }
            RowLayout {
                anchors { fill: parent; leftMargin: 20; rightMargin: 18 }
                spacing: 16
                Text {
                    text: Icons.localModel
                    color: localModel.info.tone
                    font.family: Theme.fontIcon; font.pixelSize: 34
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: localModel.info.label
                            + (localModel.loadedEntry ? " · " + localModel.loadedEntry.label : "")
                        color: localModel.info.tone
                        font.family: Theme.fontSans; font.pixelSize: Theme.fontHeading + 2; font.weight: Font.Bold
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: LocalAi.comfyUp ? "GPU is on ComfyUI (image / video)"
                            : localModel.loadedEntry ? localModel.loadedEntry.detail
                            : localModel.loaded ? localModel.loaded
                            : localModel.up ? "Router up · no model in VRAM (loads on first request)"
                            : "local-ai-llm.service stopped"
                        color: Theme.textDim
                        font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
                    }
                }
                Toggle {
                    checked: localModel.up || localModel.state === "loading"
                    onToggled: LocalAi.setEnabled(!checked)
                }
            }
        }

        // ---- What happened (busy / refused / done) ------------------------------
        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            wrapMode: Text.Wrap
            text: LocalAi.busy ? LocalAi.busyLabel + "…" : LocalAi.lastError || LocalAi.lastOk
            color: LocalAi.busy ? Theme.warn : LocalAi.lastError ? Theme.critical : Theme.ok
            font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
        }

        // ---- Model: one in VRAM at a time; a click loads it ----------------------
        Text {
            text: "MODEL"
            color: Theme.textFaint
            font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: LocalAi.models
                Rectangle {
                    id: modelCard
                    required property var modelData
                    readonly property bool isLoaded: localModel.loaded === modelData.id
                    readonly property bool canLoad: localModel.up && !LocalAi.busy && !isLoaded
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 62
                    radius: Theme.radiusSmall
                    color: isLoaded ? Theme.alpha(Theme.ok, 0.14) : Theme.platter
                    border.width: 1
                    border.color: isLoaded ? Theme.alpha(Theme.ok, 0.5) : "transparent"
                    opacity: localModel.up ? 1 : 0.5
                    Column {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 8 }
                        spacing: 2
                        Text {
                            text: modelCard.modelData.label + (modelCard.isLoaded ? "  ●" : "")
                            color: modelCard.isLoaded ? Theme.ok : Theme.text
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: modelCard.isLoaded ? "in VRAM" : localModel.up ? "click to load" : "start the LLM first"
                            color: Theme.textFaint
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
                        }
                    }
                    StateLayer { enabled: modelCard.canLoad; onClicked: LocalAi.load(modelCard.modelData.id) }
                }
            }
        }

        // ---- Resources ----------------------------------------------------------
        Platter {
            Layout.fillWidth: true
            Layout.preferredHeight: resCol.implicitHeight + 26
            ColumnLayout {
                id: resCol
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
                spacing: 7
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "VRAM"; color: Theme.textDim; font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: LocalAi.gpu ? localModel.gb(LocalAi.gpu.vram_used_mib) + " / " + localModel.gb(LocalAi.gpu.vram_total_mib) + " GB" : "…"
                        color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel
                    }
                }
                MeterBar {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    value: LocalAi.gpu && LocalAi.gpu.vram_total_mib > 0 ? 100 * LocalAi.gpu.vram_used_mib / LocalAi.gpu.vram_total_mib : 0
                    tone: Theme.ok
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "RAM free"; color: Theme.textDim; font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel }
                    Item { Layout.fillWidth: true }
                    Text {
                        readonly property bool ok: localModel.up ? LocalAi.ramOkToSwitch : LocalAi.ramOkToStart
                        text: LocalAi.memAvailableGiB < 0 ? "…"
                            : LocalAi.memAvailableGiB.toFixed(1) + " GiB"
                              + (localModel.up && LocalAi.llmMemGiB > 0 ? "  (+" + LocalAi.llmMemGiB.toFixed(0) + " held by the LLM)" : "")
                              + (ok ? "" : "  · below " + LocalAi.minAvailableGiB.toFixed(0))
                        color: ok ? Theme.text : Theme.critical
                        font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel
                    }
                }
                MeterBar {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    value: LocalAi.memAvailableGiB >= 0 ? Math.min(100, 100 * LocalAi.memAvailableGiB / 59.2) : 0
                    tone: (localModel.up ? LocalAi.ramOkToSwitch : LocalAi.ramOkToStart) ? Theme.accent : Theme.critical
                }
                Text {
                    Layout.fillWidth: true
                    text: (LocalAi.gpu ? LocalAi.gpu.util_pct + "% GPU · " + LocalAi.gpu.temp_c + " °C · " + Math.round(LocalAi.gpu.power_w) + " W" : "")
                        + (LocalAi.lastTokS > 0 ? "   ·   last ask " + LocalAi.lastTokS.toFixed(0) + " tok/s" : "")
                    color: Theme.textFaint
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
                }
            }
        }

        // ---- GPU owner + endpoint ------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Chip {
                glyph: ""
                label: LocalAi.comfyUp ? "Back to LLM" : "GPU → ComfyUI"
                tone: Theme.text
                enabledChip: !LocalAi.busy
                onClicked: LocalAi.comfyUp ? LocalAi.start() : LocalAi.toComfy()
            }
            Chip {
                glyph: ""
                label: "Unload"
                enabledChip: localModel.up && localModel.loaded.length > 0 && !LocalAi.busy
                onClicked: LocalAi.unload()
            }
            Chip {
                glyph: localModel.urlCopied ? "" : ""
                label: localModel.urlCopied ? "Copied" : "API URL"
                tone: localModel.urlCopied ? Theme.ok : Theme.accentText
                onClicked: {
                    Quickshell.execDetached(["wl-copy", "--", LocalAi.url]);
                    localModel.urlCopied = true;
                    urlCopiedTimer.restart();
                }
            }
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "Ask it from the launcher: Super+X, or type ? first. Starting it stops ComfyUI; ComfyUI stops it."
            color: Theme.textFaint
            font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
        }
    }
}
