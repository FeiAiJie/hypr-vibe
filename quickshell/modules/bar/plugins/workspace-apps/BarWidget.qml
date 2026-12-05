import QtQuick
import QtQuick.Layouts

// Bar strip showing icons for applications running on the monitor's active workspace.
Item {
    id: widgetRoot

    property real barScale: 1.0
    property var screen: null
    property bool vertical: false

    signal activated()

    readonly property int activeWsId: {
        if (!root.ws || !root.ws.byScreen) return -1
        const name = widgetRoot.screen ? widgetRoot.screen.name : root.mainScreenName
        const id = root.ws.byScreen[name]
        return id !== undefined ? id : -1
    }

    readonly property var icons: {
        if (activeWsId <= 0 || !root.workspaceWheelData || !root.workspaceWheelData.wsIcons) return []
        return root.workspaceWheelData.wsIcons[String(activeWsId)] || []
    }

    readonly property bool hasIcons: icons.length > 0
    readonly property int iconSize: Math.round(18 * barScale)

    implicitWidth: hasIcons
        ? (vertical ? Math.round(26 * barScale) : iconRow.implicitWidth)
        : 0
    implicitHeight: hasIcons
        ? (vertical ? iconCol.implicitHeight : Math.round(26 * barScale))
        : 0
    visible: hasIcons

    Component {
        id: appIconDelegate
        Image {
            id: appIcon
            required property string modelData
            Layout.preferredWidth: widgetRoot.iconSize
            Layout.preferredHeight: widgetRoot.iconSize
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
            sourceSize.width: Math.max(1, Math.round(widgetRoot.iconSize * 2))
            sourceSize.height: Math.max(1, Math.round(widgetRoot.iconSize * 2))
            asynchronous: true
            smooth: true
            mipmap: true
            fillMode: Image.PreserveAspectFit
            source: appIcon.modelData
                ? ("file://" + encodeURI(appIcon.modelData).replace(/#/g, "%23").replace(/\?/g, "%3F"))
                : ""
        }
    }

    RowLayout {
        id: iconRow
        visible: !widgetRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(6 * widgetRoot.barScale)

        Repeater {
            model: widgetRoot.vertical ? [] : widgetRoot.icons
            delegate: appIconDelegate
        }
    }

    ColumnLayout {
        id: iconCol
        visible: widgetRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(6 * widgetRoot.barScale)

        Repeater {
            model: widgetRoot.vertical ? widgetRoot.icons : []
            delegate: appIconDelegate
        }
    }
}
