import QtQuick
import "base"

// Desktop clock widget displaying Japanese-locale date, time, and seconds.
WidgetBase {
    id: widgetRoot

    widgetId: "time"
    showBorder: true

    readonly property int contentMargin: widgetRoot.s(20)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property var jaLocale: Qt.locale("ja_JP")
    property date now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: widgetRoot.now = new Date()
    }

    Column {
        id: contentCol
        anchors.centerIn: parent
        spacing: widgetRoot.s(6)

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: widgetRoot.now.toLocaleDateString(widgetRoot.jaLocale, "M月d日 dddd")
            font.pixelSize: widgetRoot.s(18)
            font.bold: true
            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
            color: root.vibe ? root.vibe.text : "#F5F3F7"
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: widgetRoot.s(8)

            Text {
                anchors.bottom: parent.bottom
                text: root.timeSettings
                    ? root.timeSettings.formatTimeDigits(widgetRoot.now)
                    : Qt.formatDateTime(widgetRoot.now, "HH:mm:ss")
                font.pixelSize: widgetRoot.s(74)
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.text : "#F5F3F7"
            }
            Text {
                visible: root.timeSettings ? !root.timeSettings.use24Hour : false
                anchors.bottom: parent.bottom
                anchors.bottomMargin: widgetRoot.s(14)
                text: root.timeSettings ? root.timeSettings.periodLabel(widgetRoot.now) : ""
                font.pixelSize: widgetRoot.s(18)
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
        }
    }
}
