import QtQuick

// Arch logo bar button opening the Control Center Usage section.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property var screen: null

    signal activated()

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    Text {
        anchors.centerIn: parent
        text: "\uf303"
        font.pixelSize: Math.round(14 * widgetRoot.barScale)
        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
        color: root.vibe ? root.vibe.accent : "#8EA6FF"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }
}
