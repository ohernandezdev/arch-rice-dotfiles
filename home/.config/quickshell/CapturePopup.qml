import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// "Captura a pieza": after Super+Shift+S the region is already copied and
// saved; this card offers where to hand it. Nothing is sent without a click.
//   idle     thumbnail + "<bot>" / "Agente de Orca" / "Nada" (12 s, then it leaves)
//   picking  the open Orca agents, busiest first
//   sending  buttons off, spinner, "Enviando a <bot>…"
//   sent     ok check, "Enviada a <bot>", leaves after 2.5 s
//   info     clipboard fallback ("Pegado en el portapapeles…"), leaves after 7 s
//   error    critical, short message + "Reintentar" (the full error goes to the log)
// Sending runs ~/.local/bin/rice-capture-send (dry run if
// ~/.config/quickshell/capture-dry-run exists).
//
// Why its own window (one, on the focused screen) instead of a piece of the
// per-screen drawer: the drawer is a full-screen layer whose input mask only
// opens when a panel is up. Hyprland doesn't re-pick the surface under a
// pointer that hasn't moved when a mask changes, so the first click went to
// the window below and the card needed a second click; a click-anywhere
// dismiss layer and one card per screen made it worse. A small layer that is
// mapped when the card appears gets the pointer like any new surface, and the
// phase guard below makes a second click while sending a no-op.
PanelWindow {
    id: popup
    required property var shell

    screen: shell.focusedScreen
    visible: shell.captureOpen || closing
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { right: true; bottom: true }
    // Clear of the shell's 12 px frame plus a gap; room for the card's shadow.
    margins { right: 20; bottom: 20 }
    implicitWidth: card.width + 2 * pad
    implicitHeight: card.height + 2 * pad
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "hyperion-toast"
    WlrLayershell.keyboardFocus: shell.captureOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property int pad: 12
    property bool closing: false
    property string phase: "idle"        // idle | picking | sending | sent | info | error
    property string message: ""
    property bool dryRun: false
    property var lastArgs: []
    property string lastLabel: ""
    readonly property bool busy: phase === "sending"
    readonly property bool done: phase === "sent" || phase === "info" || phase === "error"
    readonly property string file: shell.capturePath
    readonly property string fileName: file.split("/").pop()

    // The bot the first button hands captures to: first line of
    // ~/.config/quickshell/capture-bot (empty or missing = no bot button).
    property string bot: ""
    Process {
        id: botReader
        command: ["sh", "-c", "head -n1 \"$HOME/.config/quickshell/capture-bot\" 2>/dev/null"]
        running: true
        stdout: StdioCollector { onStreamFinished: popup.bot = text.trim() }
    }

    Connections {
        target: popup.shell
        function onCaptureOpenChanged() {
            if (popup.shell.captureOpen) {
                // A new capture always starts clean, even if the last card is
                // still on screen (a send in flight keeps running and its
                // result is dropped).
                popup.phase = "idle"; popup.message = ""; popup.closing = false;
                dismissTimer.interval = 12000; dismissTimer.restart();
                botReader.running = true;
                OrcaState.refresh();
                Qt.callLater(keys.forceActiveFocus);
            } else {
                popup.closing = true; closeTimer.restart();
            }
        }
    }
    Timer { id: closeTimer; interval: Theme.durationSpatialFast; onTriggered: popup.closing = false }
    // "Nada" is the default: untouched, the card leaves on its own.
    Timer { id: dismissTimer; interval: 12000; onTriggered: popup.shell.closeCapture() }

    function send(args, label) {
        // One click, one send: anything while a send is in flight or after it
        // finished is ignored (Reintentar goes through retry()).
        if (phase === "sending" || phase === "sent" || phase === "info") return;
        dismissTimer.stop();
        lastArgs = args; lastLabel = label;
        phase = "sending";
        message = "Enviando a " + label + "…";
        sender.serial = popup.file;
        sender.command = [Quickshell.env("HOME") + "/.local/bin/rice-capture-send"].concat(args);
        sender.running = true;
    }
    function retry() {
        if (phase !== "error") return;
        phase = "idle";
        send(lastArgs, lastLabel);
    }

    Process {
        id: sender
        property string serial: ""
        stdout: StdioCollector { id: senderOut }
        stderr: StdioCollector { id: senderErr }
        onExited: exitCode => {
            if (serial !== popup.file || popup.phase !== "sending") return;   // a newer capture took over
            const lines = (senderOut.text || "").trim().split("\n").filter(l => l.trim().length);
            popup.dryRun = lines.some(l => l.startsWith("DRY-RUN"));
            const last = lines.filter(l => !l.startsWith("DRY-RUN")).pop() || "";
            if (exitCode !== 0) {
                console.warn("capture send failed (" + exitCode + "): " + (senderErr.text || senderOut.text || "").trim());
                popup.phase = "error";
                popup.message = "No se pudo enviar a " + popup.lastLabel + ".";
                dismissTimer.interval = 30000;
            } else if (last.startsWith("Pegado en el portapapeles")) {
                popup.phase = "info";
                popup.message = last;
                dismissTimer.interval = 7000;
            } else {
                popup.phase = "sent";
                popup.message = last || ("Enviada a " + popup.lastLabel);
                dismissTimer.interval = 2500;
            }
            dismissTimer.restart();
        }
    }

    // Keyboard: 1 the bot, 2 Orca agent (then 1-6 picks one), Esc / 0 Nada,
    // Enter retries after an error.
    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            event.accepted = true;
            const n = event.key - Qt.Key_0;
            if (event.key === Qt.Key_Escape || (n === 0 && !popup.busy)) { popup.shell.closeCapture(); return; }
            if (popup.phase === "error" && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) { popup.retry(); return; }
            if (popup.phase === "idle") {
                if (n === 1 && popup.bot.length > 0) popup.send(["bot", popup.file], popup.bot);
                else if (n === 2) { dismissTimer.stop(); popup.phase = "picking"; }
            } else if (popup.phase === "picking" && n >= 1 && n <= Math.min(6, OrcaState.agents.length)) {
                const a = OrcaState.agents[n - 1];
                popup.send(["agent", a.address, popup.file], a.workspace);
            }
        }
    }

    component Action: Rectangle {
        id: act
        property string glyph: ""
        property string label: ""
        property bool primary: false
        property bool active: true
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: Theme.radiusSmall
        color: primary ? Theme.accentSoft : Theme.platter
        border.width: 1
        border.color: primary ? Theme.alpha(Theme.accent, 0.45) : "transparent"
        opacity: active ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Theme.durationEffects; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveEffects } }
        Row {
            anchors.centerIn: parent
            spacing: 8
            Text { anchors.verticalCenter: parent.verticalCenter; text: act.glyph; color: act.primary ? Theme.accent : Theme.textDim; font.family: Theme.fontIcon; font.pixelSize: Theme.fontTitle }
            Text { anchors.verticalCenter: parent.verticalCenter; text: act.label; color: Theme.text; font.family: Theme.fontSans; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
        }
        StateLayer { enabled: act.active; onClicked: act.clicked() }
    }

    Surface {
        id: card
        x: popup.pad; y: popup.pad
        width: 460
        height: layout.implicitHeight + 32
        originX: width; originY: height
        shown: popup.shell.captureOpen
        surfaceColor: Theme.surface
        // Hovering means "I'm deciding": the card stops timing out.
        HoverHandler { onHoveredChanged: if (hovered && (popup.phase === "idle" || popup.phase === "picking")) dismissTimer.stop() }

        ColumnLayout {
            id: layout
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ClippingRectangle {
                    Layout.preferredWidth: 132
                    Layout.preferredHeight: 84
                    radius: Theme.radiusSmall
                    color: Theme.platter
                    Image {
                        anchors.fill: parent
                        source: popup.file ? "file://" + popup.file : ""
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(264, 168)
                        asynchronous: true; cache: false
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text { text: "Captura copiada y guardada"; color: Theme.text; font.family: Theme.fontSans; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: popup.fileName; elide: Text.ElideMiddle; color: Theme.textFaint; font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption }
                    Text {
                        text: popup.phase === "picking" ? "¿A qué agente?" : "¿La conviertes en pieza?"
                        visible: popup.phase === "idle" || popup.phase === "picking"
                        color: Theme.accentText; font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
                    }
                }
            }

            // ---- idle: the three choices ------------------------------------
            RowLayout {
                visible: popup.phase === "idle" || popup.phase === "sending"
                Layout.fillWidth: true
                spacing: 8
                Action { visible: popup.bot.length > 0; active: !popup.busy; glyph: ""; label: "1  " + popup.bot; primary: true; onClicked: popup.send(["bot", popup.file], popup.bot) }
                Action { active: !popup.busy; glyph: ""; label: "2  Agente de Orca"; onClicked: { dismissTimer.stop(); popup.phase = "picking"; } }
                Action { active: !popup.busy; glyph: ""; label: "Esc  Nada"; onClicked: popup.shell.closeCapture() }
            }

            // ---- picking: the open Orca agents ------------------------------
            ColumnLayout {
                visible: popup.phase === "picking"
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: OrcaState.agents.slice(0, 6)
                    Rectangle {
                        id: agentRow
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: Theme.radiusSmall
                        color: Theme.platter
                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            spacing: 8
                            Rectangle { width: 7; height: 7; radius: 3.5; color: agentRow.modelData.state === "working" ? Theme.ok : OrcaState.isWaiting(agentRow.modelData.state) ? Theme.warn : Theme.textFaint }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: (agentRow.index + 1) + "  " + agentRow.modelData.workspace
                                    + (agentRow.modelData.title && agentRow.modelData.title !== agentRow.modelData.workspace ? " · " + agentRow.modelData.title
                                       : agentRow.modelData.bot && agentRow.modelData.bot !== agentRow.modelData.workspace ? " · " + agentRow.modelData.bot : "")
                                color: Theme.text; font.family: Theme.fontSans; font.pixelSize: Theme.fontBody
                            }
                            Text { text: agentRow.modelData.agentType + " · " + agentRow.modelData.state; color: Theme.textFaint; font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption }
                        }
                        StateLayer { onClicked: popup.send(["agent", agentRow.modelData.address, popup.file], agentRow.modelData.workspace) }
                    }
                }
                Text { visible: OrcaState.agents.length === 0; text: "No hay agentes abiertos en Orca"; color: Theme.textDim; font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel }
                Action { glyph: ""; label: "Volver"; onClicked: { popup.phase = "idle"; dismissTimer.interval = 12000; dismissTimer.restart(); } }
            }

            // ---- sending / sent / info / error: one status line --------------
            RowLayout {
                visible: popup.phase === "sending" || popup.done
                Layout.fillWidth: true
                spacing: 10

                Item {
                    Layout.preferredWidth: Theme.fontHeading + 2
                    Layout.preferredHeight: Theme.fontHeading + 2
                    // Spinner: a quarter arc turning on the spatial clock.
                    Ring {
                        id: spinner
                        anchors.fill: parent
                        visible: popup.phase === "sending"
                        value: 28
                        tone: Theme.accent
                        RotationAnimator on rotation {
                            running: spinner.visible
                            from: 0; to: 360; loops: Animation.Infinite
                            duration: Theme.durationSpatial * 2
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: popup.done
                        text: popup.phase === "sent" ? Icons.check : popup.phase === "info" ? Icons.clipboard : ""
                        color: popup.phase === "sent" ? Theme.ok : popup.phase === "info" ? Theme.accent : Theme.critical
                        font.family: Theme.fontIcon; font.pixelSize: Theme.fontHeading
                        scale: popup.done ? 1 : 0.6
                        Behavior on scale { NumberAnimation { duration: Theme.durationSpatialFast; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveSpatialFast } }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: popup.message
                        color: popup.phase === "sent" ? Theme.ok : popup.phase === "error" ? Theme.critical : Theme.text
                        font.family: Theme.fontSans; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        wrapMode: Text.Wrap
                        text: popup.phase === "error" ? "Revisa que Orca esté abierto. El detalle queda en el log de Quickshell."
                            : popup.dryRun && popup.done ? "Modo prueba: no se ha enviado nada."
                            : ""
                        color: Theme.textFaint
                        font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
                    }
                }
            }
            RowLayout {
                visible: popup.phase === "error"
                Layout.fillWidth: true
                spacing: 8
                Action { glyph: ""; label: "↵  Reintentar"; primary: true; onClicked: popup.retry() }
                Action { glyph: ""; label: "Esc  Cerrar"; onClicked: popup.shell.closeCapture() }
            }
        }
    }
}
