import QtQuick
import QtQuick.Controls
import "../../../Widgets"

// Bar toggle locking or unlocking widget drag mode for the active workspace.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property var screen: null

    signal activated()

    readonly property int currentWs: (root.ws && widgetRoot.screen && root.ws.byScreen[widgetRoot.screen.name] !== undefined)
        ? root.ws.byScreen[widgetRoot.screen.name] : -1
    readonly property bool hasWorkspace: currentWs > 0
    readonly property bool unlocked: hasWorkspace && !!root.widgetDragModeByWorkspace[currentWs]

    implicitWidth: Math.round(26 * barScale)
    implicitHeight: Math.round(26 * barScale)

    Icon {
        anchors.centerIn: parent
        icon: widgetRoot.unlocked ? "lock_open" : "lock"
        font.pixelSize: Math.round(15 * widgetRoot.barScale)
        opacity: widgetRoot.hasWorkspace ? 1.0 : 0.4
        color: widgetRoot.unlocked
            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
            : (root.vibe ? root.vibe.text : "#F5F3F7")
    }
    MouseArea {
        id: hoverArea
        anchors.fill: parent
        enabled: widgetRoot.hasWorkspace
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (widgetRoot.currentWs > 0) root.toggleWorkspaceLock(widgetRoot.currentWs)
    }

    ToolTip.visible: hoverArea.containsMouse
    ToolTip.delay: 400
    ToolTip.text: widgetRoot.unlocked
        ? "Lock widget positions (this workspace)"
        : "Unlock to drag/add/remove widgets (this workspace)"
    ToolTip.toolTip.popupType: Popup.Window
}
