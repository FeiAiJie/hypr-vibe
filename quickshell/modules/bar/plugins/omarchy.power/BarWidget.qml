import QtQuick
import "../../../Widgets"

// Bar power icon button opening the power actions tray popup.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property bool drawerOpen: false

    signal activated()

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    Icon {
        anchors.centerIn: parent
        icon: "power_settings_new"
        font.pixelSize: Math.round(12 * widgetRoot.barScale)
        color: widgetRoot.drawerOpen ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.text : "#F5F3F7")
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }
}
