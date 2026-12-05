import QtQuick

// Decorative frosted-glass top highlight and bottom shade overlay.
Rectangle {
    id: sheen
    readonly property var _host: parent
    anchors.fill: parent
    color: "transparent"
    radius: (_host && _host.radius !== undefined) ? _host.radius : 0
    topLeftRadius: (_host && _host.topLeftRadius !== undefined) ? _host.topLeftRadius : radius
    topRightRadius: (_host && _host.topRightRadius !== undefined) ? _host.topRightRadius : radius
    bottomLeftRadius: (_host && _host.bottomLeftRadius !== undefined) ? _host.bottomLeftRadius : radius
    bottomRightRadius: (_host && _host.bottomRightRadius !== undefined) ? _host.bottomRightRadius : radius

    property color highlight: Qt.rgba(1, 1, 1, 0.10)
    property color shadow: Qt.rgba(0, 0, 0, 0.10)

    gradient: Gradient {
        GradientStop { position: 0.0;  color: sheen.highlight }
        GradientStop { position: 0.14; color: "transparent" }
        GradientStop { position: 0.86; color: "transparent" }
        GradientStop { position: 1.0;  color: sheen.shadow }
    }
}
