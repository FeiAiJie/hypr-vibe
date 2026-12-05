import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell

// Bar clock displaying Japanese-locale time/date or a vertical icon tooltip.
RowLayout {
    id: clockRoot
    property real barScale: 1.0
    property bool vertical: false
    spacing: Math.round(6 * barScale)
    SystemClock { id: timeEngine; precision: SystemClock.Seconds }

    readonly property var jaLocale: Qt.locale("ja_JP")
    readonly property string timeText: root.timeSettings
        ? root.timeSettings.formatTime(timeEngine.date)
        : Qt.formatDateTime(timeEngine.date, "HH:mm:ss")
    readonly property string dateText: timeEngine.date.toLocaleDateString(clockRoot.jaLocale, "M月d日 dddd")

    Text {
        visible: !clockRoot.vertical
        text: clockRoot.timeText
        color: root.vibe ? root.vibe.text : "#F5F3F7"
        font.pixelSize: Math.round(13 * clockRoot.barScale)
        font.bold: true
        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
        Layout.alignment: Qt.AlignVCenter
    }

    Text {
        visible: !clockRoot.vertical
        text: clockRoot.dateText
        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
        font.pixelSize: Math.round(10 * clockRoot.barScale)
        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
        Layout.alignment: Qt.AlignVCenter
    }

    Item {
        visible: clockRoot.vertical
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: Math.round(20 * clockRoot.barScale)
        implicitHeight: Math.round(20 * clockRoot.barScale)

        Icon {
            anchors.centerIn: parent
            icon: "schedule"
            font.pixelSize: Math.round(15 * clockRoot.barScale)
            color: root.vibe ? root.vibe.text : "#F5F3F7"
        }

        MouseArea {
            id: clockHover
            anchors.fill: parent
            hoverEnabled: true
        }

        ToolTip.visible: clockHover.containsMouse
        ToolTip.delay: 400
        ToolTip.text: clockRoot.timeText + "  " + clockRoot.dateText
        ToolTip.toolTip.popupType: Popup.Window
    }
}
