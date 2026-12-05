import QtQuick
import "../../../Widgets"

// Bar bell icon button opening the Control Center Notifications section.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property bool drawerOpen: false

    signal activated()

    readonly property bool dnd: root.notifPopups ? !!root.notifPopups.dnd : false
    readonly property int unread: root.notifPopups ? (root.notifPopups.unreadCount || 0) : 0

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    Icon {
        anchors.centerIn: parent
        icon: widgetRoot.dnd ? "notifications_off" : "notifications"
        font.pixelSize: Math.round(14 * widgetRoot.barScale)
        color: widgetRoot.dnd
            ? (root.vibe ? root.vibe.warning : "#f9e2af")
            : (widgetRoot.drawerOpen ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.text : "#F5F3F7"))
    }

    // Subtle unread indicator dot
    Rectangle {
        visible: widgetRoot.unread > 0 && !widgetRoot.dnd
        width: Math.max(5, Math.round(6 * widgetRoot.barScale))
        height: width
        radius: width / 2
        anchors {
            top: parent.top
            right: parent.right
            topMargin: Math.round(4 * widgetRoot.barScale)
            rightMargin: Math.round(4 * widgetRoot.barScale)
        }
        color: root.vibe ? root.vibe.accent : "#8EA6FF"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }
}
