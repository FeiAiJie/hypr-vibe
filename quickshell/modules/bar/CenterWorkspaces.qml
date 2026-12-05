import QtQuick

// Active workspace pill indicator in the status bar routing clicks to panel.
Item {
    id: containerHover

    property real barScale: 1.0
    property bool isSecondarySlot: false
    property var screen: null

    signal panelRequested()

    implicitWidth: workspaceRow.implicitWidth
    implicitHeight: Math.round(26 * barScale)

    readonly property var kanjiNumbers: root.workspaceWheelData
        ? root.workspaceWheelData.kanjiNumbers
        : ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

    readonly property int wsActiveMain: root.ws ? root.ws.wsActiveMain : 1
    readonly property int wsActiveSecondary: root.ws ? root.ws.wsActiveSecondary : 0
    readonly property int screenWsId: (screen && root.ws && root.ws.byScreen && root.ws.byScreen[screen.name] !== undefined)
        ? root.ws.byScreen[screen.name] : -1
    readonly property int maxWorkspaceCount: Math.max(10, wsActiveMain, wsActiveSecondary, screenWsId)

    Row {
        id: workspaceRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Repeater {
            model: containerHover.maxWorkspaceCount
            delegate: Item {
                id: delegateRoot
                required property int index

                readonly property int  wsId:              index + 1
                readonly property bool isActiveMain:      wsId === containerHover.wsActiveMain
                readonly property bool isActiveSecondary: wsId === containerHover.wsActiveSecondary
                readonly property bool isActive:          isActiveMain || isActiveSecondary
                readonly property bool inSlot: !root.multiMonitor
                    || (containerHover.isSecondarySlot ? (wsId % 2 === 0) : (wsId % 2 === 1))
                readonly property bool shouldShow: containerHover.screenWsId > 0
                    ? (wsId === containerHover.screenWsId)
                    : (inSlot && isActive)
                readonly property real pillWidth: Math.round(32 * containerHover.barScale)

                width: shouldShow ? pillWidth : 0
                height: Math.round(26 * containerHover.barScale)
                visible: width > 0
                clip: true

                Behavior on width {
                    NumberAnimation {
                        duration: root.easing ? root.easing.standardTime : 300
                        easing.bezierCurve: root.easing ? root.easing.standard : [0.2, 0, 0, 1, 1, 1]
                    }
                }

                readonly property color activeColor: {
                    if (isActiveMain && isActiveSecondary) {
                        const t = root.vibe ? root.vibe.accentSecondary : Qt.color("#f0b429");
                        const w = root.vibe ? root.vibe.accent : Qt.color("#5fa89a");
                        return Qt.rgba((t.r + w.r) * 0.5, (t.g + w.g) * 0.5, (t.b + w.b) * 0.5, 1.0);
                    }
                    if (isActiveMain)      return root.vibe ? root.vibe.accentSecondary : Qt.color("#f0b429");
                    if (isActiveSecondary) return root.vibe ? root.vibe.accent : Qt.color("#5fa89a");
                    return root.vibe ? root.vibe.surfaceContainerHigh : Qt.rgba(0.07, 0.08, 0.12, 0.88);
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Math.round(22 * containerHover.barScale)
                    radius: Math.round(10 * containerHover.barScale)
                    color: delegateRoot.activeColor
                    border.color: Qt.rgba(1, 1, 1, 0.15)
                    border.width: 1

                    Behavior on color {
                        ColorAnimation {
                            duration: root.easing ? root.easing.standardTime : 300
                            easing.bezierCurve: root.easing ? root.easing.standard : [0.2, 0, 0, 1, 1, 1]
                        }
                    }

                    Text {
                        id: wsLabel
                        anchors.centerIn: parent
                        text: delegateRoot.index < containerHover.kanjiNumbers.length
                            ? containerHover.kanjiNumbers[delegateRoot.index]
                            : String(delegateRoot.wsId)
                        font.family: (root.vibe && root.vibe.fontFamily) ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: Math.round(13 * containerHover.barScale)
                        font.bold: true
                        color: root.vibe ? root.vibe.background : "#0B1020"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: containerHover.panelRequested()
                    }
                }
            }
        }
    }
}
