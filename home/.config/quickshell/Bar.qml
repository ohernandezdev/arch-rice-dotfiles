import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets

// The bar is no longer its own window: it is the top edge of the shared
// drawer surface, which is what lets panels grow out of the module you
// clicked instead of appearing somewhere else entirely.
Item {
    id: panel
    required property var shellState
    required property var shell

    // Which monitor this bar lives on, for the per-screen workspace filter.
    property string screenName: ""
    // This monitor's active workspace, so the bar never ends up with zero
    // pills when the screen idles on an empty workspace. -1 when the
    // monitors API is unavailable, which just keeps the old behaviour.
    readonly property int activeWorkspaceId: {
        const monitors = Hyprland.monitors.values;
        for (const monitor of monitors) {
            if (monitor.name === panel.screenName && monitor.activeWorkspace)
                return monitor.activeWorkspace.id;
        }
        return -1;
    }
    // DP-3 is 1080px wide after its 90° transform; the full module row
    // cannot fit there. Below the threshold only workspaces, the clock and
    // the two action buttons survive -- everything else stays reachable
    // through keybinds and opens on the focused screen anyway.
    readonly property bool compact: panel.width < 1400

    // Where each panel should emerge from.
    // The System panel grows out of the resource meters.
    readonly property alias systemAnchor: resourcesCluster
    readonly property alias localModelAnchor: localModelCluster
    readonly property alias musicAnchor: musicCluster
    readonly property alias orcaAnchor: orcaCluster
    readonly property alias claudeAnchor: claudeCluster
    readonly property alias networkAnchor: networkModule
    readonly property alias levelsAnchor: levelsCluster
    // No bell: the notification centre opens with a right-click on the gear
    // and drops down the right edge, full height.
    readonly property alias notificationsAnchor: settingsButton
    readonly property alias sessionAnchor: settingsButton
    readonly property alias settingsAnchor: settingsButton
    readonly property alias clockAnchor: clockItem
    readonly property alias launcherAnchor: archButton

    property int border: 5

    // The bar's visible band runs from the screen's top edge down past the
    // border, so the item has to cover all of it. Anchoring below the border
    // left the contents sitting low in their own band.
    property int barHeight: 38

    anchors { top: parent.top; left: parent.left; right: parent.right }
    anchors.leftMargin: border
    anchors.rightMargin: border
    height: border + barHeight

    // ---- Parts ------------------------------------------------------------

    // A readout that can also be a control: hover lifts it, the wheel and the
    // click do whatever the caller wires up.
    // A readout inside a block. It never highlights on its own: the block it
    // belongs to is the thing you click, so the block is what lights up.
    component Module: Item {
        id: module
        property string glyph: ""
        property string label: ""
        property string value: ""
        // textDim, not textFaint: at caption size the faint tone was
        // closer to decoration than to a label anyone could read.
        property color tone: Theme.textDim
        property color valueTone: Theme.text
        property bool active: false
        property bool scrollable: false
        property int contentSpacing: label.length > 0 ? 4 : 7
        property int valueAlignment: valueWidth > 0 ? Text.AlignRight : Text.AlignLeft
        // Percentages change digit count constantly; without a reserved width
        // the module jumps a few pixels wider every time volume crosses 100.
        property real glyphWidth: 0
        property real valueWidth: 0
        signal scrolled(int direction)

        implicitWidth: moduleRow.implicitWidth + 16
        implicitHeight: 32

        Row {
            id: moduleRow
            anchors.centerIn: parent
            spacing: module.contentSpacing

            // A three-letter label beats an ambiguous 12px glyph for the
            // readouts; icons are reserved for controls whose symbol is
            // genuinely unmistakable.
            Text {
                visible: module.label.length > 0
                text: module.label
                height: 18; verticalAlignment: Text.AlignVCenter
                font.family: Theme.fontMono; font.pixelSize: Theme.fontCaption
                font.weight: Font.Medium; font.letterSpacing: 0.8
                color: module.active ? Theme.accent : module.tone
                Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
            }
            Text {
                visible: module.glyph.length > 0
                text: module.glyph
                height: 18; verticalAlignment: Text.AlignVCenter
                width: module.glyphWidth > 0 ? module.glyphWidth : implicitWidth
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.fontIcon; font.pixelSize: 14
                color: module.active ? Theme.accent : module.tone
                Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
            }
            Text {
                text: module.value
                height: 18; verticalAlignment: Text.AlignVCenter
                width: module.valueWidth > 0 ? module.valueWidth : implicitWidth
                horizontalAlignment: module.valueAlignment
                font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel
                color: module.valueTone
                Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
            }
        }

        // Wheel only; clicks belong to the surrounding block.
        MouseArea {
            anchors.fill: parent
            enabled: module.scrollable
            acceptedButtons: Qt.NoButton
            onWheel: wheel => module.scrolled(wheel.angleDelta.y > 0 ? 1 : -1)
        }
    }

    // One block per panel. Pressing anywhere in it highlights the whole
    // block, because the whole block is what opens the panel — highlighting
    // three separate readouts for one click reads as a bug.
    component Cluster: Rectangle {
        id: cluster
        default property alias items: inner.data
        property bool active: false
        signal triggered()

        implicitWidth: inner.implicitWidth + 12
        implicitHeight: 34
        radius: Theme.radiusSmall
        // Nothing at rest. A fill and a hairline on every block turned the
        // right half of the bar into a row of inert form buttons; the
        // StateLayer's hover wash already says "this is clickable", and only
        // the block whose panel is open earns a surface of its own.
        color: cluster.active ? Theme.alpha(Theme.accent, 0.16) : "transparent"
        border.width: 1
        border.color: cluster.active ? Theme.alpha(Theme.accent, 0.4) : "transparent"
        Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
        Behavior on border.color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }

        // Below the readouts so per-module wheel handlers still win.
        StateLayer { onClicked: cluster.triggered() }

        Row { id: inner; anchors.centerIn: parent; spacing: 2 }
    }

    component IconButton: Rectangle {
        id: button
        property string glyph: ""
        property bool active: false
        property bool highlight: false
        property real glyphSize: 15
        // Optical correction: some glyphs sit off-centre in their em box
        // (the gear rode 1.4 px high next to its neighbours).
        property real glyphOffset: 0
        // Overrides the idle colour (the camera glyph is green while in use).
        property color tint: "transparent"
        signal triggered()
        // Right-click, for the one control that has a context menu.
        signal secondaryTriggered()
        width: 34; height: 32; radius: Theme.radiusSmall
        color: button.active ? Theme.alpha(Theme.accent, 0.16) : "transparent"
        Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: button.glyphOffset
            text: button.glyph
            font.family: Theme.fontIcon
            font.pixelSize: button.glyphSize
            color: button.tint.a > 0 ? button.tint
                : button.active || button.highlight ? Theme.accent : Theme.textDim
            Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
        }
        // Under the StateLayer: left clicks land on it, right clicks fall
        // through to this one.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: button.secondaryTriggered()
        }
        StateLayer { onClicked: button.triggered() }
    }

    // ---- Bar body ---------------------------------------------------------

    // No background of its own: the bar is part of the shell's fused shape.
    Item {
        anchors.fill: parent

        // The clock is centred on the screen, not on whatever space is left
        // over between the two sides.
        Rectangle {
            id: clockItem
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
            implicitWidth: clockContent.implicitWidth + 22
            implicitHeight: Math.max(34, clockContent.implicitHeight + 4)
            radius: Theme.radiusSmall
            // Same language as every other block: hover is the StateLayer's
            // wash, open is the accent surface.
            // No calendar backend here: the clock is a readout, not a button.
            color: "transparent"
            Column {
                id: clockContent
                anchors.centerIn: parent
                spacing: 0
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: panel.shellState.time
                        color: Theme.text
                        font.family: Theme.fontMono; font.pixelSize: Theme.fontTitle; font.weight: Font.Medium
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: panel.shellState.date
                    color: Theme.textFaint
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontBody
                }
            }
        }

        // Sits against the clock rather than in the right-hand group, and is
        // anchored by its right edge so it grows leftward: a new icon extends
        // the row away from the clock instead of shoving the existing icons
        // sideways. Tray items come and go on their own schedule, and pinning
        // the edge nearest the clock keeps the ones already there still.
        Row {
            id: trayRow
            visible: !panel.compact
            anchors.right: clockItem.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
            spacing: 8
            height: 34
            Repeater {
                id: trayRepeater
                model: SystemTray.items
                MouseArea {
                    id: trayItem
                    required property var modelData
                    width: 20; height: 34; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton || trayItem.modelData.onlyMenu) {
                            if (trayItem.modelData.hasMenu)
                                trayMenu.open();
                        } else {
                            trayItem.modelData.activate();
                        }
                    }
                    TrayMenu {
                        id: trayMenu
                        menu: trayItem.modelData.menu
                        anchor.item: trayItem
                    }
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 16
                        source: trayItem.modelData.icon
                        opacity: trayItem.containsMouse ? 1 : 0.75
                        Behavior on opacity { NumberAnimation { duration: Theme.motionMicro } }
                    }
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            // Left: system, workspaces, focused window
            // The start button: opens the app launcher (same as its keybind).
            // Pending apt upgrades ride on it as a numbered badge, only when
            // there is something to install. Right-click opens kitty running
            // apt; with nothing pending it re-checks (local cache only).
            IconButton {
                id: archButton
                Layout.alignment: Qt.AlignVCenter
                width: 40
                glyph: Icons.ubuntu
                glyphSize: 21
                active: panel.shell.launcherOpen && panel.shell.launcherMode === "applications"
                onTriggered: panel.shell.toggleLauncher()
                onSecondaryTriggered: panel.shellState.updatesTotal > 0
                    ? panel.shellState.runUpdates() : panel.shellState.refreshUpdates()

                Rectangle {
                    visible: panel.shellState.updatesTotal > 0 || panel.shellState.updating
                    height: 17
                    width: Math.max(17, updatesCount.implicitWidth + 8)
                    radius: 8.5
                    x: parent.width / 2 + 2
                    y: 0
                    color: panel.shellState.updating ? Theme.warn : Theme.accent
                    border.width: 2
                    border.color: Theme.bar
                    Text {
                        id: updatesCount
                        anchors.centerIn: parent
                        text: panel.shellState.updatesTotal > 0 ? panel.shellState.updatesTotal : "…"
                        color: Theme.onAccent
                        font.family: Theme.fontSans; font.pixelSize: 10; font.weight: Font.Black
                    }
                }
            }

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 5
                Repeater {
                    model: ScriptModel {
                        values: Hyprland.workspaces.values
                            .filter(workspace => workspace.id > 0
                                && (workspace.focused || workspace.toplevels.values.length > 0
                                    || workspace.id === panel.activeWorkspaceId)
                                // One bar per screen, one range per screen: only
                                // this monitor's workspaces. The null guards
                                // keep the old show-everything behaviour if the
                                // monitor association is ever unavailable.
                                && (panel.screenName.length === 0
                                    || workspace.monitor == null
                                    || workspace.monitor.name == null
                                    || workspace.monitor.name === panel.screenName))
                            .sort((left, right) => left.id - right.id)
                    }
                    Rectangle {
                        id: workspace
                        required property var modelData
                        readonly property bool active: workspace.modelData.focused
                        width: workspace.active ? 30 : 24
                        height: 24
                        radius: Theme.radiusSmall
                        // Only the focused workspace gets a pill; the rest are
                        // bare numbers. Boxed, every inactive workspace read
                        // as a disabled button.
                        color: workspace.active ? Theme.accent : "transparent"
                        Behavior on width { NumberAnimation { duration: Theme.motionMicro; easing.type: Easing.OutCubic } }
                        Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.motionMicro } }
                        Text {
                            anchors.centerIn: parent
                            // Scoped ranges displayed by last digit: 1-10,
                            // 11-20 and 21-30 all read 1..9,0, matching the
                            // SUPER+1..0 keys that address them.
                            text: workspace.modelData.id % 10
                            color: workspace.active ? Theme.onAccent : Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontCaption
                            font.weight: workspace.active ? Font.DemiBold : Font.Normal
                            Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.motionMicro } }
                        }
                        StateLayer {
                            rippleEnabled: false
                            onClicked: workspace.modelData.activate()
                        }
                    }
                }
            }

            // Focused window: the app's own icon and name, then its title,
            // dimmer, with the app's " - Brave" style suffix dropped since the
            // name already says it.
            Row {
                id: focusedWindow
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 4
                visible: !panel.compact
                spacing: 8
                readonly property var toplevel: ToplevelManager.activeToplevel
                readonly property var entry: toplevel && toplevel.appId
                    ? DesktopEntries.heuristicLookup(toplevel.appId) : null
                readonly property string appName: entry && entry.name ? entry.name
                    : toplevel && toplevel.appId ? toplevel.appId : ""
                readonly property string iconPath: {
                    const names = [entry ? entry.icon : "", toplevel ? toplevel.appId : ""];
                    for (const name of names) {
                        if (!name) continue;
                        const path = Quickshell.iconPath(name, true);
                        if (path && path.length > 0) return path;
                    }
                    return "";
                }
                readonly property string title: {
                    let text = toplevel ? (toplevel.title || "") : "";
                    const words = appName.split(" ")[0];
                    for (const sep of [" - ", " — ", " – "]) {
                        const cut = text.lastIndexOf(sep);
                        if (cut > 0 && words.length > 0
                                && text.slice(cut + sep.length).toLowerCase().includes(words.toLowerCase()))
                            text = text.slice(0, cut);
                    }
                    return text === appName ? "" : text;
                }
                opacity: toplevel ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motionMicro } }

                IconImage {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: focusedWindow.iconPath.length > 0
                    source: focusedWindow.iconPath
                    implicitSize: 18
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: focusedWindow.appName
                    color: Theme.text
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: focusedWindow.title.length > 0
                    width: 3; height: 3; radius: 1.5
                    color: Theme.textFaint
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text.length > 0
                    width: Math.min(implicitWidth, 300)
                    text: focusedWindow.title
                    color: Theme.textDim
                    elide: Text.ElideRight
                    font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel
                }
            }

            Item { Layout.fillWidth: true }

            // Right: machine, controls, actions
            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 8

                // ytm now playing (only while ytm's daemon runs). The glyph
                // plays/pauses, the text opens the panel, scroll = ytm volume,
                // middle click = next.
                Cluster {
                    id: musicCluster
                    visible: !panel.compact && Ytm.running
                    active: panel.shell.musicOpen
                    onTriggered: panel.shell.toggleMusic()
                    Item {
                        implicitWidth: musicRow.implicitWidth + 12
                        implicitHeight: 32
                        Row {
                            id: musicRow
                            anchors.centerIn: parent
                            spacing: 8
                            Text {
                                id: playGlyph
                                anchors.verticalCenter: parent.verticalCenter
                                text: Ytm.hasTrack && Ytm.playing && !Ytm.paused ? "\uf04c" : "\uf04b"
                                color: Ytm.hasTrack && Ytm.playing && !Ytm.paused ? Theme.accent : Theme.textDim
                                font.family: Theme.fontIcon; font.pixelSize: 12
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Ytm.toggle()
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 300)
                                elide: Text.ElideRight
                                text: Ytm.hasTrack ? Ytm.title + (Ytm.artist ? "  ·  " + Ytm.artist : "") : "ytm"
                                color: Ytm.hasTrack ? Theme.text : Theme.textFaint
                                font.family: Theme.fontSans; font.pixelSize: Theme.fontLabel; font.weight: Font.Medium
                            }
                            Text {
                                visible: Ytm.hasTrack
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\uf051"
                                color: Theme.textDim
                                font.family: Theme.fontIcon; font.pixelSize: 11
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Ytm.next()
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.MiddleButton
                            onClicked: Ytm.next()
                            onWheel: wheel => wheel.angleDelta.y > 0 ? Ytm.volUp() : Ytm.volDown()
                        }
                    }
                }

                // Orca: agents working, and an amber dot + count when a
                // workspace waits on you.
                Cluster {
                    id: orcaCluster
                    visible: !panel.compact && OrcaState.installed
                    active: panel.shell.orcaOpen
                    onTriggered: panel.shell.toggleOrca()
                    Item {
                        implicitWidth: orcaRow.implicitWidth + 12
                        implicitHeight: 32
                        Row {
                            id: orcaRow
                            anchors.centerIn: parent
                            spacing: 6
                            IconImage {
                                anchors.verticalCenter: parent.verticalCenter
                                implicitSize: 18
                                source: Quickshell.iconPath("orca-ide", true)
                                opacity: OrcaState.reachable ? 1 : 0.45
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: OrcaState.workingCount
                                color: OrcaState.workingCount > 0 ? Theme.ok : Theme.textFaint
                                font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                            }
                            Rectangle {
                                visible: OrcaState.needsYouCount > 0
                                anchors.verticalCenter: parent.verticalCenter
                                height: 17; radius: 8.5
                                width: Math.max(17, needsLabel.implicitWidth + 8)
                                color: Theme.warn
                                Text {
                                    id: needsLabel
                                    anchors.centerIn: parent
                                    text: OrcaState.needsYouCount
                                    color: Theme.onAccent
                                    font.family: Theme.fontSans; font.pixelSize: 10; font.weight: Font.Black
                                }
                            }
                        }
                    }
                }

                // Claude Code: % left of the active cswap account's week.
                Cluster {
                    id: claudeCluster
                    visible: !panel.compact && ClaudeUsage.known
                    active: panel.shell.claudeOpen
                    onTriggered: panel.shell.toggleClaude()
                    Item {
                        implicitWidth: claudeRow.implicitWidth + 12
                        implicitHeight: 32
                        Row {
                            id: claudeRow
                            anchors.centerIn: parent
                            spacing: 6
                            ProviderIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                providerId: "claude"
                                size: 16
                                color: Brand.colorOf("claude")
                            }
                            Text {
                                id: claudeValue
                                anchors.verticalCenter: parent.verticalCenter
                                text: ClaudeUsage.weekLeft < 0 ? "--" : Math.round(ClaudeUsage.weekLeft) + "%"
                                color: ClaudeUsage.weekLeft >= 0 && ClaudeUsage.weekLeft <= 10 ? Theme.critical
                                     : ClaudeUsage.weekLeft >= 0 && ClaudeUsage.weekLeft <= 30 ? Theme.warn : Theme.text
                                font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.baseline: claudeValue.baseline
                                text: "wk · " + (ClaudeUsage.fiveLeft < 0 ? "--" : Math.round(ClaudeUsage.fiveLeft) + "%") + " 5h"
                                color: Theme.textFaint
                                font.family: Theme.fontSans; font.pixelSize: Theme.fontCaption; font.weight: Font.Medium
                            }
                        }
                    }
                }

                // Local model: its own button and panel.
                // Faint when switched off, dim on standby, pulsing while it
                // loads, green while it holds the GPU.
                Cluster {
                    id: localModelCluster
                    visible: !panel.compact && LocalAi.installed
                    active: panel.shell.localModelOpen
                    onTriggered: panel.shell.toggleLocalModel()
                    Item {
                        readonly property string state: panel.shellState.localModelState
                        readonly property color tone: state === "loaded" ? Theme.ok
                            : state === "loading" || state === "unloading" ? Theme.warn
                            : state === "failed" ? Theme.critical
                            : state === "standby" ? Theme.textDim : Theme.textFaint
                        implicitWidth: 34
                        implicitHeight: 32
                        Text {
                            id: localModelGlyph
                            anchors.centerIn: parent
                            text: Icons.localModel
                            color: parent.tone
                            font.family: Theme.fontIcon; font.pixelSize: 18
                            Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
                            // Pulses while the model loads or unloads.
                            property real pulse: 1
                            readonly property bool busy: parent.state === "loading" || parent.state === "unloading"
                            opacity: (parent.state === "off" ? 0.6 : 1) * pulse
                            onBusyChanged: if (!busy) pulse = 1
                            SequentialAnimation on pulse {
                                running: localModelGlyph.busy
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 600; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }

                // Resource meters: CPU, RAM, GPU as three slim bars, no
                // numbers. Dim at rest, amber from 70 %, red from 90 %.
                Cluster {
                    id: resourcesCluster
                    visible: !panel.compact
                    active: panel.shell.systemOpen
                    onTriggered: panel.shell.toggleSystem()
                    Item {
                        implicitWidth: 34
                        implicitHeight: 32
                        Row {
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                model: [panel.shellState.cpuPercent, panel.shellState.memoryPercent,
                                        panel.shellState.gpuPercent]
                                Rectangle {
                                    id: meter
                                    required property int modelData
                                    width: 4; height: 16; radius: 2
                                    color: Theme.alpha(Theme.text, 0.13)
                                    Rectangle {
                                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                        height: Math.max(2, parent.height * Math.min(100, meter.modelData) / 100)
                                        radius: 2
                                        color: meter.modelData >= 90 ? Theme.critical
                                            : meter.modelData >= 70 ? Theme.warn : Theme.textDim
                                        Behavior on height { NumberAnimation { duration: Theme.durationEffectsSlow; easing.type: Easing.OutCubic } }
                                        Behavior on color { enabled: !Theme.switching; ColorAnimation { duration: Theme.durationEffects } }
                                    }
                                }
                            }
                        }
                    }
                }

                // Network: is there real Internet, per NetworkManager's
                // connectivity check. One drawn icon (NetGlyph) with a badge
                // and a fixed width, so the button never changes size. Bluetooth
                // lives in the panel.
                Cluster {
                    id: networkModule
                    visible: !panel.compact
                    active: panel.shell.networkOpen
                    onTriggered: panel.shell.toggleNetwork()
                    Item {
                        readonly property string state: panel.shellState.connectivity
                        implicitWidth: 34
                        implicitHeight: 32
                        NetGlyph {
                            anchors.centerIn: parent
                            size: 20
                            badge: parent.state === "none" ? "x"
                                : parent.state === "limited" || parent.state === "portal" ? "!" : ""
                            tone: parent.state === "none" ? Theme.critical
                                : parent.state === "limited" || parent.state === "portal" ? Theme.warn
                                : parent.state === "full" ? Theme.textDim : Theme.textFaint
                        }
                    }
                }

                Cluster {
                    id: levelsCluster
                    visible: !panel.compact
                    active: panel.shell.levelsOpen
                    onTriggered: panel.shell.toggleLevels()
                    // The glyph carries the level, the number is exact. Scroll
                    // to adjust; the block itself opens the Audio panel.
                    Item {
                        implicitWidth: volumeRow.implicitWidth + 16
                        implicitHeight: 32
                        Row {
                            id: volumeRow
                            anchors.centerIn: parent
                            spacing: 6
                            VolumeGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: 1   // sat 0.7 px high
                                size: 21
                                percent: panel.shellState.volumePercent
                                muted: panel.shellState.volumeMuted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                // Three digits reserved so the bar doesn't jump at 100.
                                width: panel.shellState.volumeMuted ? implicitWidth : 22
                                text: panel.shellState.volumeMuted ? "muted" : panel.shellState.volumePercent
                                color: panel.shellState.volumeMuted ? Theme.critical : Theme.text
                                font.family: Theme.fontMono; font.pixelSize: Theme.fontLabel; font.weight: Font.DemiBold
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            onWheel: wheel => panel.shellState.adjustVolume(wheel.angleDelta.y > 0 ? "up" : "down")
                        }
                    }
                }

                Row {
                    spacing: 2
                    // Settings (switches, lock, power). Power itself now lives
                    // in the panel's header and opens the centred session card;
                    // Super+M still opens that card directly.
                    IconButton {
                        id: settingsButton
                        tint: Theme.accent
                        glyphSize: 18
                        glyph: Icons.gear
                        glyphOffset: 1.5
                        active: panel.shell.settingsOpen || panel.shell.sessionOpen
                            || panel.shell.notificationsOpen
                        onTriggered: panel.shell.toggleSettings()
                        // The bell's old job: right-click opens the
                        // notification centre down the right edge.
                        onSecondaryTriggered: panel.shell.toggleNotifications()

                        // Something is waiting in the notification centre.
                        // Grey while Quiet is on.
                        Rectangle {
                            visible: panel.shellState.notificationCount > 0
                            anchors { right: parent.right; top: parent.top; rightMargin: 6; topMargin: 6 }
                            width: 7; height: 7; radius: 3.5
                            color: panel.shellState.doNotDisturb ? Theme.textDim : Theme.warn
                            border.width: 1.5
                            border.color: Theme.bar
                        }
                    }
                }
            }
        }
    }
}
