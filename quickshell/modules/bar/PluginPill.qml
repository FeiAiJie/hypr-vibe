import QtQuick

// Loads a single bar plugin inside an elevated frosted pill background and forwards activation events.
Item {
    id: pillRoot

    required property string pluginId
    property real barScale: 1.0
    property bool isSecondarySlot: false
    property var screen: null
    property real barHeight: 0
    property real screenScale: 1.0
    property bool drawerOpen: false
    property bool vertical: false

    // Emitted with (pluginId, centerX, centerY) when the plugin is activated.
    signal activated(string pluginId, real pillX, real pillY)

    // Workspaces renders its own vibrant Kanji pill; profile-avatar renders its own circular avatar badge.
    readonly property bool isSelfStyled: pluginId === "omarchy.workspaces" || pluginId === "omarchy.profile-avatar"
    readonly property bool isWideContent: pluginId === "omarchy.clock" || pluginId === "omarchy.weather" || pluginId === "workspace-apps" || pluginId === "headset-battery" || pluginId === "omarchy.ime" || pluginId === "omarchy.media" || pluginId === "omarchy.systray"

    readonly property real itemW: loader.item ? loader.item.implicitWidth : 0
    readonly property real itemH: loader.item ? loader.item.implicitHeight : 0
    readonly property bool hasVisibleItem: loader.item !== null
        && loader.item.visible
        && itemW > 0
        && itemH > 0

    readonly property int hPad: isSelfStyled ? 0 : (vertical ? Math.round(2 * barScale) : Math.round((isWideContent ? 10 : 4) * barScale))
    readonly property int vPad: isSelfStyled ? 0 : (vertical ? Math.round((isWideContent ? 6 : 2) * barScale) : 0)

    implicitWidth: hasVisibleItem ? (itemW + hPad * 2) : 0
    implicitHeight: hasVisibleItem ? Math.max(Math.round(26 * barScale), itemH + vPad * 2) : 0

    // Frosted pill backdrop always keeping true rounded pill ends regardless of sharpCorners.
    Rectangle {
        id: pillBg
        anchors.fill: parent
        visible: !pillRoot.isSelfStyled && pillRoot.hasVisibleItem
        radius: Math.round(Math.min(width, height) / 2)
        color: pillHov.hovered
            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(1, 1, 1, 0.18))
            : (root.vibe ? Qt.rgba(root.vibe.surfaceContainerHigh.r, root.vibe.surfaceContainerHigh.g, root.vibe.surfaceContainerHigh.b, 0.88) : Qt.rgba(1, 1, 1, 0.09))
        border.width: 1
        border.color: pillHov.hovered
            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.60) : Qt.rgba(0.55, 0.65, 1.0, 0.60))
            : Qt.rgba(1, 1, 1, 0.13)
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    HoverHandler { id: pillHov }

    PluginLoader {
        id: loader
        anchors {
            fill: parent
            leftMargin: pillRoot.hPad
            rightMargin: pillRoot.hPad
            topMargin: pillRoot.vPad
            bottomMargin: pillRoot.vPad
        }
        pluginId: pillRoot.pluginId
    }

    Binding { target: loader.item; property: "barScale"; value: pillRoot.barScale; when: loader.item && loader.item.barScale !== undefined }
    Binding { target: loader.item; property: "isSecondarySlot"; value: pillRoot.isSecondarySlot; when: loader.item && loader.item.isSecondarySlot !== undefined }
    Binding { target: loader.item; property: "screen"; value: pillRoot.screen; when: loader.item && loader.item.screen !== undefined }
    Binding { target: loader.item; property: "barHeight"; value: pillRoot.barHeight; when: loader.item && loader.item.barHeight !== undefined }
    Binding { target: loader.item; property: "screenScale"; value: pillRoot.screenScale; when: loader.item && loader.item.screenScale !== undefined }
    Binding { target: loader.item; property: "drawerOpen"; value: pillRoot.drawerOpen; when: loader.item && loader.item.drawerOpen !== undefined }
    Binding { target: loader.item; property: "vertical"; value: pillRoot.vertical; when: loader.item && loader.item.vertical !== undefined }

    // Forwards the loaded plugin's activated signal with pill center coords.
    Connections {
        target: loader.item
        ignoreUnknownSignals: true
        function onActivated() {
            const pos = pillRoot.mapToItem(null, pillRoot.width / 2, pillRoot.height / 2);
            pillRoot.activated(pillRoot.pluginId, pos.x, pos.y);
        }
    }
}
