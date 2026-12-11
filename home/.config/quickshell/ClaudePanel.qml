import QtQuick
import QtQuick.Layouts
import Quickshell

// Claude Code usage per cswap account (read from cswap's own cache).
Popover {
    id: claude
    required property var shellState

    open: shell.claudeOpen
    cardWidth: 440
    cardHeight: Math.ceil(column.implicitHeight + 36)
    onEffectiveOpenChanged: if (effectiveOpen) ClaudeUsage.refresh()

    function tone(left) { return left <= 10 ? Theme.critical : left <= 30 ? Theme.warn : Theme.ok; }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: ""; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 12 }
            Text {
                text: "CLAUDE CODE · CSWAP"
                color: Theme.accentText
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: tuiLabel.implicitWidth + 24
                radius: Theme.radiusSmall
                color: Theme.platter
                Text {
                    id: tuiLabel
                    anchors.centerIn: parent
                    text: "cswap tui"
                    color: Theme.text
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                }
                StateLayer { onClicked: { claude.shell.closePanels(); ClaudeUsage.openTui(); } }
            }
        }

        Repeater {
            model: ClaudeUsage.accounts.filter(a => a.fresh || a.active)
            Platter {
                id: acc
                required property var modelData
                readonly property real wk: modelData.d7 === null ? -1 : 100 - modelData.d7
                readonly property real h5: modelData.h5 === null ? -1 : 100 - modelData.h5
                Layout.fillWidth: true
                Layout.preferredHeight: accCol.implicitHeight + 24
                color: modelData.active ? Theme.alpha(Theme.accent, 0.12) : Theme.platter
                ColumnLayout {
                    id: accCol
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 14 }
                    spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: (acc.modelData.slot.length < 4 ? "#" + acc.modelData.slot + "  " : "") + ClaudeUsage.shortName(acc.modelData.email) + (acc.modelData.active ? "  · active" : "")
                            color: acc.modelData.active ? Theme.accentText : Theme.text
                            elide: Text.ElideRight
                            font.family: Theme.fontSans; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                        }
                        Text {
                            text: acc.wk < 0 ? "–" : Math.round(acc.wk) + "% left wk"
                            color: acc.wk < 0 ? Theme.textFaint : claude.tone(acc.wk)
                            font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                        }
                    }
                    MeterBar {
                        Layout.fillWidth: true
                        implicitHeight: 6
                        value: Math.max(0, acc.wk)
                        tone: claude.tone(acc.wk)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "5 h: " + (acc.h5 < 0 ? "–" : Math.round(acc.h5) + "% left")
                            + "   ·   week " + ClaudeUsage.resetText(acc.modelData.d7Reset)
                        color: Theme.textFaint
                        font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "From cswap-auto's cache (~/.local/share/claude-swap/cache/usage.json). No tokens are read; nothing is fetched from here."
            color: Theme.textFaint
            font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
        }
    }
}
