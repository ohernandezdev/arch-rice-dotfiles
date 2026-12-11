import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// "Capture to piece": after Super+Shift+S the region is already copied and
// saved; this card offers where to hand it. Nothing is sent without a click:
// "<bot>" (the bot named in ~/.config/quickshell/capture-bot: copy into its inbox + message to its Home chat), "Orca
// agent" (pick one of the open agents, the path goes in the message) or
// "Nada" (default; the card goes away by itself after 12 s).
// Sending runs ~/.local/bin/rice-capture-send (dry run if
// ~/.config/quickshell/capture-dry-run exists).
Item {
    id: popup
    required property var shell
    property bool presenting: true
    anchors.fill: parent
    visible: (shell.captureOpen || closing) && presenting

    property bool closing: false
    property bool picking: false
    property string result: ""
    property bool resultOk: true
    readonly property string file: shell.capturePath
    readonly property string fileName: file.split("/").pop()
    // The bot the first button hands captures to: first line of
    // ~/.config/quickshell/capture-bot (empty or missing = no bot button).
    property string bot: ""
    Process {
        command: ["sh", "-c", "head -n1 \"$HOME/.config/quickshell/capture-bot\" 2>/dev/null"]
        running: true
        stdout: StdioCollector { onStreamFinished: popup.bot = text.trim() }
    }

    Connections {
        target: popup.shell
        function onCaptureOpenChanged() {
            if (popup.shell.captureOpen) {
                popup.picking = false; popup.result = ""; popup.closing = false;
                dismissTimer.restart();
                OrcaState.refresh();
            } else if (popup.visible) {
                popup.closing = true; closeTimer.restart();
            }
        }
    }
    Timer { id: closeTimer; interval: Theme.durationSpatialFast; onTriggered: popup.closing = false }
    // "Nada" is the default: untouched, it leaves on its own.
    Timer { id: dismissTimer; interval: 12000; onTriggered: popup.shell.closePanels() }

    function send(args, label) {
        dismissTimer.stop();
        sender.label = label;
        sender.command = [Quickshell.env("HOME") + "/.local/bin/rice-capture-send"].concat(args);
        sender.running = true;
    }
    Process {
        id: sender
        property string label: ""
        stdout: StdioCollector { id: senderOut }
        stderr: StdioCollector { id: senderErr }
        onExited: exitCode => {
            const out = (senderOut.text || "").trim();
            popup.resultOk = exitCode === 0;
            popup.result = exitCode !== 0 ? "Failed: " + (senderErr.text || out).trim().split("\n").pop()
                : out.indexOf("DRY-RUN") >= 0 ? out
                : "Sent to " + sender.label;
            dismissTimer.interval = out.indexOf("DRY-RUN") >= 0 ? 60000 : 4000;
            dismissTimer.restart();
        }
    }

    MouseArea { anchors.fill: parent; onClicked: popup.shell.closePanels() }

    // Keyboard too: 1 the bot, 2 Orca agent (then 1-6 picks one), Esc / 0 Nada.
    Item {
        id: keys
        focus: popup.visible
        onVisibleChanged: if (visible) forceActiveFocus()
        Connections { target: popup.shell; function onCaptureOpenChanged() { if (popup.shell.captureOpen) Qt.callLater(keys.forceActiveFocus); } }
        Keys.onPressed: event => {
            if (popup.result.length > 0 || sender.running) { if (event.key === Qt.Key_Escape) popup.shell.closePanels(); return; }
            const n = event.key - Qt.Key_0;
            if (event.key === Qt.Key_Escape || n === 0) { popup.shell.closePanels(); }
            else if (!popup.picking && n === 1 && popup.bot.length > 0) popup.send(["bot", popup.file], popup.bot);
            else if (!popup.picking && n === 2) { dismissTimer.stop(); popup.picking = true; }
            else if (popup.picking && n >= 1 && n <= Math.min(6, OrcaState.agents.length)) {
                const a = OrcaState.agents[n - 1];
                popup.send(["agent", a.address, popup.file], a.workspace);
            }
            event.accepted = true;
        }
    }

    component Action: Rectangle {
        id: act
        property string glyph: ""
        property string label: ""
        property bool primary: false
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: Theme.radiusSmall
        color: primary ? Theme.accentSoft : Theme.platter
        border.width: 1
        border.color: primary ? Theme.alpha(Theme.accent, 0.45) : "transparent"
        Row {
            anchors.centerIn: parent
            spacing: 8
            Text { anchors.verticalCenter: parent.verticalCenter; text: act.glyph; color: act.primary ? Theme.accent : Theme.textDim; font.family: Theme.fontIcon; font.pixelSize: 14 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: act.label; color: Theme.text; font.family: Theme.fontSans; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
        }
        StateLayer { onClicked: act.clicked() }
    }

    Surface {
        id: card
        width: 460
        height: layout.implicitHeight + 32
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 32; bottomMargin: 32 }
        originX: width; originY: height
        shown: popup.shell.captureOpen
        surfaceColor: Theme.surface
        MouseArea { anchors.fill: parent; hoverEnabled: true; onContainsMouseChanged: if (containsMouse) dismissTimer.stop() }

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
                    Text { text: "Capture copied and saved"; color: Theme.text; font.family: Theme.fontSans; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: popup.fileName; elide: Text.ElideMiddle; color: Theme.textFaint; font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption }
                    Text { text: "Turn it into a piece?"; color: Theme.accentText; font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel }
                }
            }

            RowLayout {
                visible: !popup.picking && popup.result.length === 0
                Layout.fillWidth: true
                spacing: 8
                Action { visible: popup.bot.length > 0; glyph: ""; label: "1  " + popup.bot; primary: true; onClicked: popup.send(["bot", popup.file], popup.bot) }
                Action { glyph: ""; label: "2  Orca agent"; onClicked: { dismissTimer.stop(); popup.picking = true; } }
                Action { glyph: ""; label: "Esc  Nada"; onClicked: popup.shell.closePanels() }
            }

            // Pick an agent: the open ones from the Orca module, busiest first.
            ColumnLayout {
                visible: popup.picking && popup.result.length === 0
                Layout.fillWidth: true
                spacing: 6
                Text { text: "SEND THE PATH TO…"; color: Theme.textFaint; font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4 }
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
                            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: (agentRow.index + 1) + "  " + agentRow.modelData.workspace
                                + (agentRow.modelData.title && agentRow.modelData.title !== agentRow.modelData.workspace ? " · " + agentRow.modelData.title
                                   : agentRow.modelData.bot && agentRow.modelData.bot !== agentRow.modelData.workspace ? " · " + agentRow.modelData.bot : ""); color: Theme.text; font.family: Theme.fontSans; font.pixelSize: Theme.fontBody }
                            Text { text: agentRow.modelData.agentType + " · " + agentRow.modelData.state; color: Theme.textFaint; font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption }
                        }
                        StateLayer { onClicked: popup.send(["agent", agentRow.modelData.address, popup.file], agentRow.modelData.workspace) }
                    }
                }
                Text { visible: OrcaState.agents.length === 0; text: "No open agents in Orca right now"; color: Theme.textDim; font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel }
                Action { glyph: ""; label: "Back"; onClicked: popup.picking = false }
            }

            Text {
                visible: popup.result.length > 0
                Layout.fillWidth: true
                wrapMode: Text.WrapAnywhere
                text: popup.result
                color: popup.resultOk ? (popup.result.indexOf("DRY-RUN") >= 0 ? Theme.warn : Theme.ok) : Theme.critical
                font.family: popup.result.indexOf("DRY-RUN") >= 0 ? Theme.fontMono : Theme.fontSans
                font.pixelSize: Theme.fontLabel
            }
        }
    }
}
