import Quickshell
import QtQuick

// Bar pill displaying the active fcitx5 input method and routing clicks to Control Center.
Item {
    id: imeRoot
    property real barScale: 1.0
    property var screen: null
    property real barHeight: 34
    property real screenScale: 1.0

    signal activated()

    implicitWidth: Math.round(28 * barScale)
    implicitHeight: Math.round(26 * barScale)

    readonly property string currentIm: root.ime ? root.ime.currentIm : "keyboard-us"
    readonly property string displayLabel: {
        if (currentIm === "mozc")   return "JP";
        if (currentIm === "pinyin") return "ZH";
        return "EN";
    }

    Text {
        anchors.centerIn: parent
        text: imeRoot.displayLabel
        color: imeRoot.displayLabel !== "EN"
               ? (root.vibe ? root.vibe.accent : "#8EA6FF")
               : (root.vibe ? root.vibe.text : "#F5F3F7")
        font.pixelSize: Math.round(11 * imeRoot.barScale)
        font.bold: true
        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: imeRoot.activated()
    }
}
