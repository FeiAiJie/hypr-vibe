import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "base"

// Desktop Quick Toggles dock inspired by end-4 & Noctalia (Wi-Fi, Bluetooth, DND, Mute, Caffeine, Power Profile).
WidgetBase {
    id: widgetRoot

    widgetId: "quick-toggles"
    showBorder: true
    interactive: true

    readonly property int contentMargin: widgetRoot.s(14)
    readonly property int cardWidth: widgetRoot.s(268)
    implicitWidth: cardWidth
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    property bool caffeineOn: false
    property string powerProfile: "performance"

    readonly property bool wifiOn: root.net ? root.net.connected : false
    readonly property bool btOn: root.bt ? root.bt.powered : false
    readonly property bool dndOn: root.notifPopups ? !!root.notifPopups.dnd : false
    readonly property bool muted: (root.audioSink && root.audioSink.audio) ? !!root.audioSink.audio.muted : false

    Process { id: actionProc; command: [] }

    // Holds idle inhibitor while Caffeine is active.
    Process {
        id: caffeineProc
        running: widgetRoot.caffeineOn
        command: ["systemd-inhibit", "--what=idle", "--who=Quickshell", "--why=Caffeine toggle", "sleep", "infinity"]
    }

    Process {
        id: profilePoll
        command: ["powerprofilesctl", "get"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v) widgetRoot.powerProfile = v;
            }
        }
    }

    Timer {
        interval: 15000
        running: !root.anyScreenFullscreen
        repeat: true
        onTriggered: if (!profilePoll.running) profilePoll.running = true
    }

    readonly property var tiles: [
        {
            id: "wifi",
            icon: widgetRoot.wifiOn ? "wifi" : "wifi_off",
            label: widgetRoot.wifiOn ? (root.net && root.net.wired ? "Ethernet" : (root.net && root.net.ssid ? root.net.ssid : "Connected")) : "Offline",
            active: widgetRoot.wifiOn
        },
        {
            id: "bt",
            icon: widgetRoot.btOn ? "bluetooth" : "bluetooth_disabled",
            label: widgetRoot.btOn ? (root.bt && root.bt.connected ? "BT Linked" : "BT On") : "BT Off",
            active: widgetRoot.btOn
        },
        {
            id: "dnd",
            icon: widgetRoot.dndOn ? "notifications_off" : "notifications_active",
            label: widgetRoot.dndOn ? "DND On" : "Alerts On",
            active: widgetRoot.dndOn
        },
        {
            id: "mute",
            icon: widgetRoot.muted ? "volume_off" : "volume_up",
            label: widgetRoot.muted ? "Muted" : "Audio On",
            active: !widgetRoot.muted
        },
        {
            id: "caffeine",
            icon: "coffee",
            label: widgetRoot.caffeineOn ? "Awake" : "Caffeine",
            active: widgetRoot.caffeineOn
        },
        {
            id: "profile",
            icon: widgetRoot.powerProfile === "performance" ? "bolt" : (widgetRoot.powerProfile === "power-saver" ? "eco" : "balance"),
            label: widgetRoot.powerProfile === "performance" ? "Perf" : (widgetRoot.powerProfile === "power-saver" ? "Saver" : "Balanced"),
            active: widgetRoot.powerProfile === "performance"
        }
    ]

    function handleTileTap(tileId) {
        if (tileId === "wifi") {
            root.openControlPanelSection(widgetRoot.screen || root.mainScreen, "connections");
        } else if (tileId === "bt") {
            actionProc.running = false;
            actionProc.command = ["bluetoothctl", "power", widgetRoot.btOn ? "off" : "on"];
            actionProc.running = true;
            if (root.bt) Qt.callLater(() => root.bt.refresh());
        } else if (tileId === "dnd") {
            if (root.notifPopups) root.notifPopups.dnd = !root.notifPopups.dnd;
        } else if (tileId === "mute") {
            actionProc.running = false;
            actionProc.command = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"];
            actionProc.running = true;
        } else if (tileId === "caffeine") {
            widgetRoot.caffeineOn = !widgetRoot.caffeineOn;
        } else if (tileId === "profile") {
            const order = ["power-saver", "balanced", "performance"];
            const next = order[(order.indexOf(widgetRoot.powerProfile) + 1) % order.length];
            widgetRoot.powerProfile = next;
            actionProc.running = false;
            actionProc.command = ["powerprofilesctl", "set", next];
            actionProc.running = true;
        }
    }

    ColumnLayout {
        id: contentCol
        anchors {
            left: parent.left; right: parent.right; top: parent.top
            margins: widgetRoot.contentMargin
        }
        spacing: widgetRoot.s(8)

        Text {
            text: "QUICK TOGGLES"
            font.pixelSize: widgetRoot.s(11)
            font.bold: true
            font.letterSpacing: 1.5
            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
            color: root.vibe ? root.vibe.accent : "#8EA6FF"
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            uniformCellWidths: true
            columnSpacing: widgetRoot.s(6)
            rowSpacing: widgetRoot.s(6)

            Repeater {
                model: widgetRoot.tiles
                delegate: Rectangle {
                    id: tPill
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: widgetRoot.s(36)
                    radius: Math.round(height / 2)
                    color: modelData.active
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.26) : Qt.rgba(0.55, 0.65, 1.0, 0.26))
                        : (tHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                    border.width: 1
                    border.color: modelData.active
                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                        : Qt.rgba(1, 1, 1, 0.10)
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors { fill: parent; leftMargin: widgetRoot.s(10); rightMargin: widgetRoot.s(10) }
                        spacing: widgetRoot.s(6)
                        Icon {
                            icon: tPill.modelData.icon
                            font.pixelSize: widgetRoot.s(15)
                            color: tPill.modelData.active
                                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Text {
                            Layout.fillWidth: true
                            text: tPill.modelData.label
                            font.pixelSize: widgetRoot.s(10)
                            font.weight: tPill.modelData.active ? Font.DemiBold : Font.Normal
                            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                            color: tPill.modelData.active
                                ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler { id: tHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: widgetRoot.handleTileTap(tPill.modelData.id) }
                }
            }
        }
    }
}
