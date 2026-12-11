import QtQuick
import QtQuick.Layouts
import Quickshell

// Orca: who needs you, what is running, and the bots. Clicks only open or
// focus things in Orca (worktree activate / bot chats open); nothing is sent,
// approved or started from here.
Popover {
    id: orca
    required property var shellState

    open: shell.orcaOpen
    cardWidth: 520
    cardHeight: Math.min(980, Math.ceil(column.implicitHeight + 36))
    onEffectiveOpenChanged: if (effectiveOpen) OrcaState.refresh()

    function ago(ms) {
        if (!ms) return "";
        const m = Math.max(0, Math.round((Date.now() - ms) / 60000));
        return m < 1 ? "now" : m < 60 ? m + " min" : Math.floor(m / 60) + " h";
    }
    function oneLine(s) { return (s || "").replace(/\s+/g, " ").trim(); }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "\uf075"; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 12 }
            Text {
                text: "ORCA"
                color: Theme.accentText
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: openLabel.implicitWidth + 24
                radius: Theme.radiusSmall
                color: Theme.platter
                Text {
                    id: openLabel
                    anchors.centerIn: parent
                    text: "Open Orca"
                    color: Theme.text
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                }
                StateLayer { onClicked: { orca.shell.closePanels(); OrcaState.openOrca(); } }
            }
        }

        // Summary tiles
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [
                    { "n": OrcaState.needsYouCount, "label": "need you", "tone": OrcaState.needsYouCount > 0 ? Theme.warn : Theme.textDim },
                    { "n": OrcaState.workingCount, "label": "agents working", "tone": OrcaState.workingCount > 0 ? Theme.ok : Theme.textDim },
                    { "n": OrcaState.workspaces.length, "label": "active today", "tone": Theme.text }
                ]
                Platter {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 70
                    Column {
                        anchors.centerIn: parent
                        spacing: 0
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.n
                            color: modelData.tone
                            font.family: Theme.fontMono; font.pixelSize: Theme.fontDisplay; font.weight: Font.Medium
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: Theme.textFaint
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
                        }
                    }
                }
            }
        }

        Text {
            visible: !OrcaState.reachable
            text: "Orca's runtime is not reachable (is Orca open?)"
            color: Theme.warn
            font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
        }

        Text {
            text: "WORKSPACES · LAST 24 H"
            color: Theme.textFaint
            font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
        }
        Repeater {
            model: OrcaState.workspaces.filter(w => w.needsYou || w.agentCount > 0).slice(0, 8)
            Rectangle {
                id: row
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: rowCol.implicitHeight + 20
                radius: Theme.radiusSmall
                color: modelData.needsYou ? Theme.alpha(Theme.warn, 0.1) : Theme.platter
                border.width: modelData.needsYou ? 1 : 0
                border.color: Theme.alpha(Theme.warn, 0.45)
                StateLayer { onClicked: { orca.shell.closePanels(); OrcaState.focusWorkspace(row.modelData.id); } }
                ColumnLayout {
                    id: rowCol
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 14 }
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: row.modelData.needsYou ? Theme.warn : row.modelData.working > 0 ? Theme.ok : Theme.textFaint
                        }
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            color: Theme.text
                            elide: Text.ElideRight
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                        }
                        Text {
                            text: (row.modelData.bot ? row.modelData.bot + " · " : "")
                                + (row.modelData.needsYou ? "needs you" : row.modelData.working > 0 ? "working" : row.modelData.status)
                                + " · " + orca.ago(row.modelData.lastActivityAt)
                            color: row.modelData.needsYou ? Theme.warn : Theme.textFaint
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        visible: text.length > 0
                        text: orca.oneLine(row.modelData.lastMessage || row.modelData.prompt)
                        color: Theme.textDim
                        elide: Text.ElideRight
                        maximumLineCount: 2; wrapMode: Text.Wrap
                        font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
                    }
                }
            }
        }

        Text {
            text: "BOTS · CLICK TO OPEN THE CHAT"
            color: Theme.textFaint
            font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: OrcaState.bots
                Rectangle {
                    id: bot
                    required property var modelData
                    readonly property int waiting: OrcaState.workspaces.filter(w => w.bot === modelData.name && w.needsYou).length
                    readonly property int busy: OrcaState.workspaces.filter(w => w.bot === modelData.name).reduce((n, w) => n + w.working, 0)
                    height: 34
                    width: botRow.implicitWidth + 24
                    radius: 17
                    color: Theme.platter
                    border.width: 1
                    border.color: waiting > 0 ? Theme.alpha(Theme.warn, 0.6) : "transparent"
                    opacity: modelData.paused ? 0.5 : 1
                    Row {
                        id: botRow
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7; height: 7; radius: 3.5
                            color: bot.waiting > 0 ? Theme.warn : bot.busy > 0 ? Theme.ok : Theme.textFaint
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: bot.modelData.name + (bot.busy > 0 ? "  " + bot.busy : "")
                            color: Theme.text
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel; font.weight: Font.Medium
                        }
                    }
                    StateLayer { radius: 17; onClicked: { orca.shell.closePanels(); OrcaState.openBotChat(bot.modelData.name); } }
                }
            }
        }
    }
}
