import QtQuick

// Floating pill glass island wrapper for the "islands" bar style (always rounded left/right ends).
Rectangle {
    id: zoneShellRoot
    property bool hasContent: true
    property bool isIslands: false
    property real barScale: 1.0
    property int padH: Math.round(9 * barScale)
    property int padV: Math.round(4 * barScale)

    // Keep item visible so child PillRow always mounts and computes its implicitWidth.
    radius: Math.round(Math.min(width, height) / 2)
    color: (isIslands && hasContent)
        ? (root.vibe ? root.vibe.surfaceContainer : Qt.rgba(0.08, 0.09, 0.14, 0.90))
        : "transparent"
    border.width: (isIslands && hasContent) ? 1 : 0
    border.color: root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.16)
}
