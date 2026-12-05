import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// StatusNotifierItem (SNI) bar system tray with left-click activate and native right-click menus.
Item {
    id: trayRoot

    property real barScale: 1.0
    property bool vertical: false

    signal activated()

    readonly property var items: SystemTray.items.values || []
    readonly property bool hasItems: items.length > 0
    readonly property int iconSize: Math.round(15 * barScale)

    visible: hasItems
    implicitWidth: hasItems ? (vertical ? Math.round(24 * barScale) : trayRow.implicitWidth) : 0
    implicitHeight: hasItems ? (vertical ? trayCol.implicitHeight : Math.round(26 * barScale)) : 0

    Component {
        id: trayItemDelegate
        Item {
            id: sniItem
            required property var modelData
            implicitWidth: trayRoot.iconSize + Math.round(4 * trayRoot.barScale)
            implicitHeight: trayRoot.iconSize + Math.round(4 * trayRoot.barScale)
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter

            IconImage {
                anchors.centerIn: parent
                implicitSize: trayRoot.iconSize
                source: sniItem.modelData ? sniItem.modelData.icon : ""
            }

            QsMenuAnchor {
                id: menuAnchor
                menu: sniItem.modelData ? sniItem.modelData.menu : null
                anchor.item: sniItem
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
            }

            MouseArea {
                id: sniMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (ev) => {
                    if (!sniItem.modelData) return;
                    if (ev.button === Qt.RightButton) {
                        if (sniItem.modelData.hasMenu) {
                            menuAnchor.open();
                        } else {
                            sniItem.modelData.activate();
                        }
                    } else if (ev.button === Qt.MiddleButton) {
                        sniItem.modelData.secondaryActivate();
                    } else {
                        if (sniItem.modelData.onlyMenu && sniItem.modelData.hasMenu) {
                            menuAnchor.open();
                        } else {
                            sniItem.modelData.activate();
                        }
                    }
                }
            }

            ToolTip.visible: sniMouse.containsMouse && sniItem.modelData && (sniItem.modelData.tooltipTitle || sniItem.modelData.title) !== ""
            ToolTip.delay: 400
            ToolTip.text: sniItem.modelData ? (sniItem.modelData.tooltipTitle || sniItem.modelData.title || sniItem.modelData.id) : ""
            ToolTip.toolTip.popupType: Popup.Window
        }
    }

    RowLayout {
        id: trayRow
        visible: !trayRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(4 * trayRoot.barScale)
        Repeater {
            model: trayRoot.vertical ? [] : SystemTray.items
            delegate: trayItemDelegate
        }
    }

    ColumnLayout {
        id: trayCol
        visible: trayRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(4 * trayRoot.barScale)
        Repeater {
            model: trayRoot.vertical ? SystemTray.items : []
            delegate: trayItemDelegate
        }
    }
}
