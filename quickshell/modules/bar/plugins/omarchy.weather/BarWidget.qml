import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../../../Widgets"

// Displays the active vibe weather icon and state label in the status bar.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property bool vertical: false
    property bool drawerOpen: false

    signal activated()

    readonly property bool isMatugen: !!(root.vibe && root.vibe.matugenActive)
    readonly property string vibeState: root.vibe ? root.vibe.state : ""
    readonly property string vibeIcon: isMatugen ? "palette" : vibeToIcon(vibeState)

    function vibeToIcon(v) {
        if (v.includes("rain"))    return "rainy";
        if (v.includes("storm"))   return "thunderstorm";
        if (v.includes("snow"))    return "weather_snowy";
        if (v.includes("fog"))     return "foggy";
        if (v.includes("overcast") || v.includes("cloud")) return "cloud";
        if (v.includes("night"))   return "clear_night";
        if (v.includes("evening")) return "wb_twilight";
        if (v.includes("dusk"))    return "wb_twilight";
        return "sunny";
    }

    visible: vibeState !== ""
    implicitWidth: visible ? vibeRow.implicitWidth : 0
    implicitHeight: visible ? vibeRow.implicitHeight : 0

    RowLayout {
        id: vibeRow
        anchors.fill: parent
        spacing: Math.round(6 * widgetRoot.barScale)

        Icon {
            icon: widgetRoot.vibeIcon
            font.pixelSize: Math.round(16 * widgetRoot.barScale)
            color: root.vibe ? root.vibe.accent : "#8EA6FF"
        }
        Text {
            visible: !widgetRoot.vertical
            text: widgetRoot.vibeState.replace(/-/g, " · ")
            font.pixelSize: Math.round(12 * widgetRoot.barScale)
            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
            color: widgetRoot.drawerOpen
                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
            font.letterSpacing: 0.5
        }
    }

    MouseArea {
        id: vibeHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }

    ToolTip.visible: widgetRoot.vertical && vibeHover.containsMouse
    ToolTip.delay: 400
    ToolTip.text: widgetRoot.vibeState.replace(/-/g, " · ")
    ToolTip.toolTip.popupType: Popup.Window
}
