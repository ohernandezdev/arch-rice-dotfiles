import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// ytm now playing: cover, title, artist, progress, transport and volume.
Popover {
    id: music
    required property var shellState

    open: shell.musicOpen
    cardWidth: 420
    cardHeight: Math.ceil(column.implicitHeight + 36)
    onEffectiveOpenChanged: if (effectiveOpen) Ytm.refresh()

    function clock(s) {
        s = Math.max(0, Math.round(s || 0));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    component Transport: Rectangle {
        id: t
        property string glyph: ""
        property real size: 16
        property bool primary: false
        signal clicked()
        width: primary ? 54 : 44; height: width; radius: width / 2
        color: primary ? Theme.accent : Theme.platter
        Text {
            anchors.centerIn: parent
            text: t.glyph
            color: t.primary ? Theme.onAccent : Theme.text
            font.family: Theme.fontIcon; font.pixelSize: t.size
        }
        StateLayer { radius: t.radius; onClicked: t.clicked() }
    }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: ""; color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 12 }
            Text {
                text: "YTM"
                color: Theme.accentText
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption; font.letterSpacing: 1.4
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: Ytm.mood.length > 0
                text: "mood · " + Ytm.mood
                color: Theme.textFaint
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption
            }
        }

        // Nothing running: one explicit button that opens the player.
        Platter {
            visible: !Ytm.hasTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 88
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 4
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Ytm.running ? "Nothing playing" : "ytm is not running"
                    color: Theme.text
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Click to open the player in kitty"
                    color: Theme.textFaint
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
                }
            }
            StateLayer { onClicked: { music.shell.closePanels(); Ytm.openPlayer(); } }
        }

        RowLayout {
            visible: Ytm.hasTrack
            Layout.fillWidth: true
            spacing: 14
            ClippingRectangle {
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
                radius: Theme.radiusMedium
                color: Theme.platter
                Image {
                    anchors.fill: parent
                    source: Ytm.thumb
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Text {
                    anchors.centerIn: parent
                    visible: !Ytm.thumb
                    text: ""; color: Theme.textFaint
                    font.family: Theme.fontIcon; font.pixelSize: 30
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: Ytm.title
                    color: Theme.text
                    elide: Text.ElideRight
                    maximumLineCount: 2; wrapMode: Text.Wrap
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontHeading; font.weight: Font.Bold
                }
                Text {
                    Layout.fillWidth: true
                    text: Ytm.artist
                    color: Theme.accentText
                    elide: Text.ElideRight
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontBody
                }
                Text {
                    Layout.fillWidth: true
                    visible: Ytm.album.length > 0
                    text: Ytm.album
                    color: Theme.textFaint
                    elide: Text.ElideRight
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
                }
            }
        }

        ColumnLayout {
            visible: Ytm.hasTrack
            Layout.fillWidth: true
            spacing: 4
            MeterBar {
                Layout.fillWidth: true
                implicitHeight: 6
                value: Ytm.duration > 0 ? 100 * Ytm.position / Ytm.duration : 0
                tone: Theme.accent
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: music.clock(Ytm.position); color: Theme.textFaint; font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption }
                Item { Layout.fillWidth: true }
                Text { text: music.clock(Ytm.duration); color: Theme.textFaint; font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption }
            }
        }

        RowLayout {
            visible: Ytm.hasTrack
            Layout.alignment: Qt.AlignHCenter
            spacing: 14
            Transport { glyph: Ytm.liked ? "" : ""; size: 15; onClicked: Ytm.like() }
            Transport { glyph: ""; onClicked: Ytm.prev() }
            Transport { primary: true; glyph: Ytm.playing && !Ytm.paused ? "" : ""; size: 18; onClicked: Ytm.toggle() }
            Transport { glyph: ""; onClicked: Ytm.next() }
            Transport { glyph: ""; size: 14; onClicked: { music.shell.closePanels(); Ytm.openPlayer(); } }
        }

        // Volume: ytm's own (mpv), not the system sink. Scroll or click.
        Platter {
            visible: Ytm.running
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            RowLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                spacing: 12
                Text { text: ""; color: Theme.textDim; font.family: Theme.fontIcon; font.pixelSize: 14 }
                MeterBar {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    value: Ytm.volume
                    tone: Theme.accent
                }
                Text {
                    text: Ytm.volume + "%"
                    color: Theme.text
                    font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel
                }
            }
            MouseArea {
                anchors.fill: parent
                onWheel: wheel => wheel.angleDelta.y > 0 ? Ytm.volUp() : Ytm.volDown()
                onClicked: mouse => {
                    const target = Math.round(100 * Math.max(0, Math.min(1, (mouse.x - 40) / (width - 100))));
                    Ytm.cmd(["vol", String(target)]);
                }
            }
        }
        Text {
            visible: Ytm.hasTrack
            Layout.fillWidth: true
            text: Ytm.upcoming > 0 ? Ytm.upcoming + " up next · scroll the bar module for volume" : "scroll the bar module for volume"
            color: Theme.textFaint
            font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption
        }
    }
}
