import QtQuick
import "../Widgets"

// Bar indicator displaying Bluetooth state and opening the Bluetooth popup.
Item {
    id: btRoot
    property real barScale: 1.0
    property bool drawerOpen: false

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    readonly property bool powered: root.bt ? root.bt.powered : false
    readonly property bool connected: root.bt ? root.bt.connected : false

    signal panelRequested()

    readonly property string btIcon: {
        if (!powered)   return "bluetooth_disabled"
        if (connected)  return "bluetooth_connected"
        return "bluetooth"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: btRoot.panelRequested()
        Icon {
            anchors.centerIn: parent
            icon: btRoot.btIcon
            font.pixelSize: Math.round(12 * btRoot.barScale)
            color: btRoot.drawerOpen ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                 : !btRoot.powered   ? (root.vibe ? root.vibe.textMuted : "#606070")
                 : btRoot.connected  ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                 :                     (root.vibe ? root.vibe.text : "#F5F3F7")
        }
    }
}
