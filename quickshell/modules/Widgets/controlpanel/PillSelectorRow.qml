import QtQuick
import QtQuick.Layouts

// Reusable horizontal pill choice row for Bar Style, Bar Layout, Visualizer, and Widget Presets.
Rectangle {
    id: pillSelRoot
    property string label: ""
    property var options: []
    property string selectedId: ""
    property real screenScale: 1.0
    signal picked(string optionId)

    Layout.fillWidth: true
    implicitHeight: psCol.implicitHeight + Math.round(16 / screenScale)
    radius: root.sharpCorners ? 0 : Math.round(9 / screenScale)
    color: Qt.rgba(1, 1, 1, 0.045)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.06)

    ColumnLayout {
        id: psCol
        anchors {
            left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
            leftMargin: Math.round(12 / pillSelRoot.screenScale)
            rightMargin: Math.round(12 / pillSelRoot.screenScale)
        }
        spacing: Math.round(6 / pillSelRoot.screenScale)

        Text {
            text: pillSelRoot.label
            font.pixelSize: Math.round(11 / pillSelRoot.screenScale)
            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
            color: root.vibe ? root.vibe.text : "#F5F3F7"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(5 / pillSelRoot.screenScale)

            Repeater {
                model: pillSelRoot.options
                delegate: Rectangle {
                    id: optPill
                    required property var modelData
                    readonly property bool sel: pillSelRoot.selectedId === modelData.id
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(26 / pillSelRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / pillSelRoot.screenScale)
                    color: sel
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                        : (optHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                    border.width: 1
                    border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Text {
                        anchors.centerIn: parent
                        text: optPill.modelData.label
                        font.pixelSize: Math.round(10 / pillSelRoot.screenScale)
                        font.bold: optPill.sel
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: optPill.sel
                            ? (root.vibe ? root.vibe.text : "#F5F3F7")
                            : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }
                    HoverHandler { id: optHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: pillSelRoot.picked(optPill.modelData.id) }
                }
            }
        }
    }
}
