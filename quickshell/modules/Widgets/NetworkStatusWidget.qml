import QtQuick
import QtQuick.Layouts
import "base"

// Desktop card showing network type, Wi-Fi signal, and ping latencies.
WidgetBase {
    id: widgetRoot

    widgetId: "network-status"
    showBorder: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int cardWidth: widgetRoot.s(180)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color mutedColor: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    readonly property color accentColor: root.vibe ? root.vibe.accent : "#8EA6FF"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    readonly property bool isWifi: ((root.net && root.net.iface) ? String(root.net.iface) : "").startsWith("wl")
    readonly property bool connected: root.net ? (root.net.connected || root.net.ipAddr !== "") : false
    readonly property string connTypeLabel: widgetRoot.connected ? (widgetRoot.isWifi ? "WiFi" : "Ethernet") : "Disconnected"

    // Formats ping latency in milliseconds or a missing placeholder.
    function pingLabel(ms) {
        if (ms < 0) return "--";
        return Math.round(ms) + "ms";
    }

    // Maps ping latency thresholds to status colors.
    function pingColor(ms) {
        if (ms < 0) return widgetRoot.mutedColor;
        if (ms < 40) return widgetRoot.accentColor;
        if (ms < 100) return "#E8B339";
        return "#F38BA8";
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(8)

        RowLayout {
            width: widgetRoot.cardWidth
            Text {
                text: "NETWORK"
                font.pixelSize: widgetRoot.s(13)
                font.bold: true
                font.letterSpacing: 1.5
                font.family: widgetRoot.labelFont
                color: widgetRoot.labelColor
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                implicitWidth: widgetRoot.s(8)
                implicitHeight: widgetRoot.s(8)
                Layout.alignment: Qt.AlignVCenter
                radius: implicitWidth / 2
                color: widgetRoot.connected ? widgetRoot.accentColor : "#F38BA8"
            }
        }

        Text {
            text: widgetRoot.connTypeLabel + (widgetRoot.isWifi && root.net && root.net.ssid ? " · " + root.net.ssid : "")
            elide: Text.ElideRight
            width: widgetRoot.cardWidth
            font.pixelSize: widgetRoot.s(12)
            font.bold: true
            font.family: widgetRoot.labelFont
            color: widgetRoot.labelColor
        }

        RowLayout {
            visible: widgetRoot.connected && widgetRoot.isWifi
            width: widgetRoot.cardWidth
            Text {
                Layout.fillWidth: true
                text: "Signal"
                font.pixelSize: widgetRoot.s(11)
                font.family: widgetRoot.labelFont
                color: widgetRoot.mutedColor
            }
            Text {
                text: (root.net ? root.net.signalPct : 0) + "%"
                font.pixelSize: widgetRoot.s(11)
                font.bold: true
                font.family: widgetRoot.labelFont
                color: widgetRoot.labelColor
            }
        }
        Rectangle {
            visible: widgetRoot.connected && widgetRoot.isWifi
            width: widgetRoot.cardWidth
            height: Math.max(2, widgetRoot.s(4))
            radius: Math.max(1, widgetRoot.s(2))
            clip: true
            color: Qt.rgba(1, 1, 1, 0.10)
            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.max(0.02, Math.min(1.0, (root.net ? root.net.signalPct : 0) / 100))
                color: widgetRoot.accentColor
            }
        }

        RowLayout {
            width: widgetRoot.cardWidth
            Text {
                Layout.fillWidth: true
                text: "Gateway ping"
                font.pixelSize: widgetRoot.s(11)
                font.family: widgetRoot.labelFont
                color: widgetRoot.mutedColor
            }
            Text {
                text: widgetRoot.pingLabel(root.netStatus ? root.netStatus.gatewayPingMs : -1)
                font.pixelSize: widgetRoot.s(11)
                font.bold: true
                font.family: widgetRoot.labelFont
                color: widgetRoot.pingColor(root.netStatus ? root.netStatus.gatewayPingMs : -1)
            }
        }
        RowLayout {
            width: widgetRoot.cardWidth
            Text {
                Layout.fillWidth: true
                text: "Internet ping"
                font.pixelSize: widgetRoot.s(11)
                font.family: widgetRoot.labelFont
                color: widgetRoot.mutedColor
            }
            Text {
                text: widgetRoot.pingLabel(root.netStatus ? root.netStatus.internetPingMs : -1)
                font.pixelSize: widgetRoot.s(11)
                font.bold: true
                font.family: widgetRoot.labelFont
                color: widgetRoot.pingColor(root.netStatus ? root.netStatus.internetPingMs : -1)
            }
        }
    }
}
