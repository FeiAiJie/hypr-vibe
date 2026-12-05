import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../Widgets"

// Bar battery pill that stops polling and collapses when no battery exists.
Item {
    id: pillRoot

    property real barScale: 1.0
    property string scriptPath: Quickshell.env("HOME") + "/.config/quickshell/scripts/get_battery.sh"

    property int level: -1
    property string status: ""
    property bool hasBattery: true
    readonly property bool available: level >= 0
    readonly property bool charging: status === "Charging"

    implicitWidth: available ? contentRow.implicitWidth + Math.round(18 * barScale) : 0
    implicitHeight: available ? Math.round(26 * barScale) : 0
    visible: implicitWidth > 0
    clip: true

    Behavior on implicitWidth {
        NumberAnimation {
            duration: root.easing ? root.easing.standardTime : 300
            easing.bezierCurve: root.easing ? root.easing.standard : [0.2, 0, 0, 1, 1, 1]
        }
    }

    readonly property string batteryIcon: {
        if (charging) return "battery_charging_full"
        if (level < 0)  return "battery_unknown"
        if (level <= 5)  return "battery_alert"
        const tier = Math.min(6, Math.max(0, Math.round(level / 100 * 6)))
        return "battery_" + tier + "_bar"
    }

    readonly property color levelColor: {
        if (!available) return root.vibe ? root.vibe.textMuted : Qt.rgba(1, 1, 1, 0.25)
        if (charging)   return root.vibe ? root.vibe.accent : "#8EA6FF"
        if (level <= 15) return root.vibe ? root.vibe.danger : "#E36A6A"
        if (level <= 30) return root.vibe ? root.vibe.warning : "#E3C06A"
        return root.vibe ? root.vibe.text : "#F5F3F7"
    }

    Timer {
        interval: 60000
        running: pillRoot.hasBattery
        repeat: true
        triggeredOnStart: true
        onTriggered: battProc.running = true
    }

    Process {
        id: battProc
        command: ["bash", pillRoot.scriptPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim()
                if (!raw) {
                    pillRoot.level = -1
                    pillRoot.status = ""
                    pillRoot.hasBattery = false
                    return
                }
                const parts = raw.split(",")
                const n = parseInt(parts[0], 10)
                if (!isNaN(n) && n >= 0 && n <= 100) {
                    pillRoot.level = n
                    pillRoot.status = parts.length > 1 ? parts[1] : ""
                } else {
                    pillRoot.level = -1
                    pillRoot.status = ""
                }
            }
        }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: Math.round(5 * barScale)

        Icon {
            icon: pillRoot.batteryIcon
            font.pixelSize: Math.round(13 * pillRoot.barScale)
            color: pillRoot.levelColor
        }

        Text {
            text: pillRoot.level + "%"
            font.pixelSize: Math.round(11 * pillRoot.barScale)
            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
            color: pillRoot.levelColor
        }
    }
}
