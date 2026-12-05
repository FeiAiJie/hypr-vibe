import QtQuick
import QtQuick.Effects
import Quickshell
import "../../../Widgets"

// Circular bar avatar icon opening the System tray popup on click.
Item {
    id: widgetRoot

    property real barScale: 1.0

    signal activated()

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.rgba(1, 1, 1, 0.06)
        border.color: root.vibe ? root.vibe.border : Qt.rgba(0.56, 0.65, 1.0, 0.18)
        border.width: 1

        Item {
            id: avatarMask
            anchors.fill: parent
            anchors.margins: 1
            visible: false
            layer.enabled: true
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "white"
            }
        }

        Image {
            id: avatarImage
            anchors.fill: parent
            anchors.margins: 1
            source: (root.profile && root.profile.avatarUrl !== "")
                ? root.profile.avatarUrl
                : ("file://" + Quickshell.env("HOME") + "/.config/quickshell/avatar.png")
            cache: false
            sourceSize: Qt.size(Math.max(1, Math.round(width * 2)), Math.max(1, Math.round(height * 2)))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            visible: status === Image.Ready
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: avatarMask
            }
        }

        Icon {
            anchors.centerIn: parent
            icon: "person"
            font.pixelSize: Math.round(16 * widgetRoot.barScale)
            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            visible: avatarImage.status !== Image.Ready
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }
}
