import QtQuick
import QtQuick.Layouts

// Reusable tinted icon and label utility pill button.
Rectangle {
    id: utilBtn

    required property string icon
    required property string label
    property real screenScale: 1.0
    property color tint: root.vibe ? root.vibe.accent : Qt.color("#8EA6FF")
    signal clicked(var button)

    implicitWidth: contentRow.implicitWidth + Math.round(20 / utilBtn.screenScale)
    implicitHeight: Math.round(36 / utilBtn.screenScale)
    radius: root.sharpCorners ? 0 : Math.round(10 / utilBtn.screenScale)
    color: utilHov.hovered
        ? Qt.rgba(utilBtn.tint.r, utilBtn.tint.g, utilBtn.tint.b, 0.20)
        : Qt.rgba(utilBtn.tint.r, utilBtn.tint.g, utilBtn.tint.b, 0.10)
    Behavior on color { ColorAnimation { duration: 100 } }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        width: Math.min(implicitWidth, Math.max(0, utilBtn.width - Math.round(10 / utilBtn.screenScale)))
        spacing: Math.round(5 / utilBtn.screenScale)
        Icon {
            icon: utilBtn.icon
            font.pixelSize: Math.round(13 / utilBtn.screenScale)
            color: utilBtn.tint
        }
        Text {
            text: utilBtn.label
            font.pixelSize: Math.round(10 / utilBtn.screenScale)
            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
            color: utilBtn.tint
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        }
    }

    HoverHandler { id: utilHov; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onTapped: (eventPoint, button) => utilBtn.clicked(button)
    }
}
