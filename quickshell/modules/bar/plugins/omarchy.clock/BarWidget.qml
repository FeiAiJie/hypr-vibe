import QtQuick
import "../../../Widgets"

// Bar-widget wrapper rendering clickable Clock.qml linked to Control Center Time & Location.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property bool vertical: false

    signal activated()

    implicitWidth: clockContent.implicitWidth
    implicitHeight: Math.max(Math.round(26 * barScale), clockContent.implicitHeight)

    Clock {
        id: clockContent
        anchors.centerIn: parent
        barScale: widgetRoot.barScale
        vertical: widgetRoot.vertical
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: widgetRoot.activated()
    }
}
