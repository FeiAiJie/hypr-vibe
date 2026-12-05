import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../../../Widgets"

// Bar weather + hourly clock button opening the Control Center Weather menu.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property bool vertical: false
    property bool drawerOpen: false

    signal activated()

    readonly property string weatherState: root.vibe ? (root.vibe.weatherState || "") : ""
    readonly property string weatherIcon: weatherIconFor(weatherState)

    function weatherIconFor(v) {
        if (v.includes("rain"))    return "rainy";
        if (v.includes("storm"))   return "thunderstorm";
        if (v.includes("snow"))    return "weather_snowy";
        if (v.includes("fog"))     return "foggy";
        if (v.includes("overcast") || v.includes("cloud")) return "cloud";
        if (v.includes("night"))   return "clear_night";
        if (v.includes("evening") || v.includes("dusk"))   return "wb_twilight";
        return "partly_cloudy_day";
    }

    implicitWidth: vertical
        ? Math.round(26 * barScale)
        : Math.max(Math.round(26 * barScale), hRow.implicitWidth + Math.round(6 * barScale))
    implicitHeight: vertical
        ? Math.max(Math.round(26 * barScale), vCol.implicitHeight + Math.round(6 * barScale))
        : Math.round(26 * barScale)

    RowLayout {
        id: hRow
        visible: !widgetRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(3 * widgetRoot.barScale)

        Icon {
            icon: widgetRoot.weatherIcon
            font.pixelSize: Math.round(14 * widgetRoot.barScale)
            color: root.vibe ? root.vibe.accent : "#8EA6FF"
        }
        Icon {
            icon: "schedule"
            font.pixelSize: Math.round(11 * widgetRoot.barScale)
            color: widgetRoot.drawerOpen ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
        }
    }

    ColumnLayout {
        id: vCol
        visible: widgetRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(2 * widgetRoot.barScale)

        Icon {
            Layout.alignment: Qt.AlignHCenter
            icon: widgetRoot.weatherIcon
            font.pixelSize: Math.round(13 * widgetRoot.barScale)
            color: root.vibe ? root.vibe.accent : "#8EA6FF"
        }
        Icon {
            Layout.alignment: Qt.AlignHCenter
            icon: "schedule"
            font.pixelSize: Math.round(10 * widgetRoot.barScale)
            color: widgetRoot.drawerOpen ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
        }
    }

    MouseArea {
        id: hourlyHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }

    ToolTip.visible: hourlyHover.containsMouse
    ToolTip.delay: 400
    ToolTip.text: widgetRoot.weatherState !== ""
        ? ("Weather & Hourly (" + widgetRoot.weatherState.replace(/-/g, " · ") + ")")
        : "Weather & Hourly Forecast"
    ToolTip.toolTip.popupType: Popup.Window
}
