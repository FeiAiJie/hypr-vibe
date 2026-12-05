import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "panel"

// Hosts per-icon domain tray popups lazily inside a scrollable frosted card.
Item {
    id: trayRoot

    required property string popupId
    property real screenScale: 1.0
    readonly property bool isOpen: popupId !== ""

    readonly property var contentMap: ({
        "omarchy.volume": "volume",
        "omarchy.network": "connectivity",
        "omarchy.bluetooth": "connectivity",
        "omarchy.power": "power",
        "omarchy.profile-avatar": "performance",
        "omarchy.notifications": "notifications",
        "omarchy.hourly": "forecast",
        "omarchy.weather": "forecast"
    })
    readonly property string activeKind: contentMap[popupId] || ""
    property string _renderedKind: ""
    onActiveKindChanged: if (activeKind !== "") _renderedKind = activeKind

    readonly property int cardWidth: Math.round(380 / screenScale)
    readonly property int maxContentHeight: Math.round(560 / screenScale)
    readonly property int targetHeight: Math.min(trayRoot.maxContentHeight, inner.implicitHeight + Math.round(40 / screenScale))
    implicitWidth: card.visible ? trayRoot.cardWidth : 0
    implicitHeight: card.visible ? trayRoot.targetHeight : 0

    Rectangle {
        id: card
        width: trayRoot.cardWidth
        height: trayRoot.targetHeight
        radius: root.sharpCorners ? 0 : Math.round(14 / trayRoot.screenScale)
        color: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.92)
        border.width: 1
        border.color: root.vibe ? root.vibe.border : "#261F3D"

        scale: trayRoot.isOpen ? 1.0 : 0.92
        opacity: trayRoot.isOpen ? 1.0 : 0.0
        visible: opacity > 0
        onVisibleChanged: if (!visible && !trayRoot.isOpen) trayRoot._renderedKind = ""
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 140 } }

        // Swallows inside clicks and dismisses open nested popup dropdowns.
        MouseArea {
            anchors.fill: parent
            onClicked: trayRoot.closeAllDropdowns()
        }

        ScrollView {
            id: scrollView
            anchors.fill: parent
            anchors.margins: Math.round(14 / trayRoot.screenScale)
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: VibeScrollBar {
                policy: (trayRoot.isOpen && inner.implicitHeight > scrollView.availableHeight)
                    ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }

            ColumnLayout {
                id: inner
                width: scrollView.availableWidth
                spacing: Math.round(10 / trayRoot.screenScale)

                Loader {
                    id: volumeLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "volume"
                    visible: active
                    sourceComponent: PanelVolume {
                        width: volumeLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
                Loader {
                    id: networkLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "connectivity"
                    visible: active
                    sourceComponent: PanelNetwork {
                        width: networkLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
                Loader {
                    id: bluetoothLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "connectivity"
                    visible: active
                    sourceComponent: PanelBluetooth {
                        width: bluetoothLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
                Loader {
                    id: powerLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "power"
                    visible: active
                    sourceComponent: PanelPower {
                        width: powerLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
                Loader {
                    id: processesLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "performance"
                    visible: active
                    sourceComponent: PanelProcesses {
                        width: processesLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
                Loader {
                    id: notificationsLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "notifications"
                    visible: active
                    sourceComponent: PanelNotifications {
                        width: notificationsLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
                Loader {
                    id: hourlyLoader
                    Layout.fillWidth: true
                    active: card.visible && trayRoot._renderedKind === "forecast"
                    visible: active
                    sourceComponent: PanelHourly {
                        width: hourlyLoader.width
                        screenScale: trayRoot.screenScale
                    }
                }
            }
        }
    }

    // Closes open child dropdown windows on card click or popup switch.
    function closeAllDropdowns() {
        if (volumeLoader.item) volumeLoader.item.closeAllPopups();
        if (networkLoader.item) networkLoader.item.closeAllPopups();
        if (bluetoothLoader.item) bluetoothLoader.item.closeAllPopups();
    }

    onPopupIdChanged: closeAllDropdowns()
}
