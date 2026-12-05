import QtQuick
import "../Widgets"

// Bar indicator displaying Wi-Fi signal strength and opening the network popup.
Item {
    id: netRoot
    property real barScale: 1.0
    property bool drawerOpen: false

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    readonly property int  signalPct: root.net ? root.net.signalPct : 0
    readonly property bool connected: root.net ? root.net.connected : false

    signal panelRequested()

    readonly property string wifiIcon: {
        if (!connected)      return "wifi_off"
        if (signalPct >= 75) return "wifi"
        if (signalPct >= 50) return "network_wifi_3_bar"
        if (signalPct >= 25) return "network_wifi_2_bar"
        return "network_wifi_1_bar"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: netRoot.panelRequested()
        Icon {
            anchors.centerIn: parent
            icon: netRoot.wifiIcon
            font.pixelSize: Math.round(12 * netRoot.barScale)
            color: netRoot.drawerOpen
                   ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                   : netRoot.connected
                       ? (root.vibe ? root.vibe.text : "#F5F3F7")
                       : (root.vibe ? root.vibe.textMuted : "#606070")
        }
    }
}
