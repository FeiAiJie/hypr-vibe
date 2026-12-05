import QtQuick
import QtQuick.Layouts
import "."

// Single depth-scaled workspace card displaying kanji label and app icons.
Item {
    id: tileRoot
    required property int index
    required property string kanji
    property var icons: []
    property real depthFrac: 0
    property bool selected: false
    property bool isActive: false
    property real screenScale: 1.0

    width: Math.round((280 + 150 * depthFrac) / screenScale)
    height: Math.round((72 + 40 * depthFrac) / screenScale)

    // Soft drop shadow offset scaled by tile depth.
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: Math.round((4 + 20 * tileRoot.depthFrac) / tileRoot.screenScale)
        z: -1
        radius: root.sharpCorners ? 0 : Math.round(12 / tileRoot.screenScale)
        color: Qt.rgba(0, 0, 0, 0.15 + 0.45 * tileRoot.depthFrac)
    }

    // Theme-tinted card fill and state border.
    Rectangle {
        anchors.fill: parent
        radius: root.sharpCorners ? 0 : Math.round(12 / tileRoot.screenScale)
        border.width: tileRoot.selected || tileRoot.isActive ? Math.round(1.5 / tileRoot.screenScale) : Math.round(1 / tileRoot.screenScale)
        border.color: tileRoot.selected ? (root.vibe ? root.vibe.accentBorder : "#9db2ff") : (tileRoot.isActive ? (root.vibe ? root.vibe.success : "#4ade80") : (root.vibe ? root.vibe.border : "#454a70"))
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: tileRoot.selected ? (root.vibe ? root.vibe.accent : "#5a67e8") : (root.vibe ? root.vibe.surfaceContainerHigh : "#242740") }
            GradientStop { position: 1.0; color: tileRoot.selected ? (root.vibe ? root.vibe.accentSecondary : "#343a9e") : (root.vibe ? root.vibe.surfaceContainer : "#181B24") }
        }
    }

    // Depth dimming scrim applied to non-selected cards.
    Rectangle {
        anchors.fill: parent
        radius: root.sharpCorners ? 0 : Math.round(12 / tileRoot.screenScale)
        visible: !tileRoot.selected
        color: Qt.rgba(0, 0, 0, 0.35 * (1 - tileRoot.depthFrac))
    }

    // Left accent stripe indicating a workspace active on any monitor.
    Rectangle {
        visible: tileRoot.isActive
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.round(2 / tileRoot.screenScale)
        width: Math.round(3 / tileRoot.screenScale)
        radius: width / 2
        color: root.vibe ? root.vibe.success : "#4ade80"
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Math.round(10 / tileRoot.screenScale)
        anchors.rightMargin: Math.round(10 / tileRoot.screenScale)
        spacing: Math.round(8 / tileRoot.screenScale)

        Text {
            text: tileRoot.kanji
            font.pixelSize: Math.round((16 + 10 * tileRoot.depthFrac) / tileRoot.screenScale)
            font.bold: true
            color: tileRoot.selected ? (root.vibe ? root.vibe.text : "#ffffff") : (tileRoot.isActive ? (root.vibe ? root.vibe.success : "#4ade80") : (root.vibe ? root.vibe.accent : "#8ea6ff"))
        }

        // App icon strip decoded asynchronously once at max rendered size.
        RowLayout {
            spacing: Math.round(4 / tileRoot.screenScale)
            Repeater {
                model: tileRoot.icons
                delegate: Image {
                    id: appIcon
                    required property string modelData
                    readonly property int iconSize: Math.round((16 + 9 * tileRoot.depthFrac) / tileRoot.screenScale)
                    readonly property int maxIconSize: Math.round(25 / tileRoot.screenScale)
                    Layout.preferredWidth: iconSize
                    Layout.preferredHeight: iconSize
                    sourceSize.width: maxIconSize
                    sourceSize.height: maxIconSize
                    asynchronous: true
                    smooth: true
                    source: appIcon.modelData
                        ? ("file://" + encodeURI(appIcon.modelData).replace(/#/g, "%23").replace(/\?/g, "%3F"))
                        : ""
                    fillMode: Image.PreserveAspectFit
                }
            }
        }
        Item { Layout.fillWidth: true }
    }
}
