import QtQuick
import Quickshell
import Quickshell.Wayland

// Bottom-edge desktop spectral audio visualizer inspired by end-4 (wave, bars, or mirror).
// Automatically hides and stops painting during silence or fullscreen gaming.
PanelWindow {
    id: vizWindow

    required property var modelData
    screen: modelData

    readonly property string mode: root.barLayout ? root.barLayout.visualizerMode : "wave"
    readonly property bool barAllowed: root.barLayout && modelData ? root.barLayout.isBarEnabledFor(modelData.name) : true
    readonly property bool active: root.isHyprland
        && barAllowed
        && mode !== "off"
        && !root.anyScreenFullscreen
        && (root.cava ? root.cava.hasAudio : false)

    visible: active || fadeAnim.running || canvasRoot.opacity > 0.01
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Math.round(118 / Math.max(0.5, root.screenScaleFor(modelData)))

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-visualizer"
    color: "transparent"

    // Strictly click-through so desktop windows and clicks pass straight through.
    mask: Region {}

    Item {
        id: canvasRoot
        anchors.fill: parent
        opacity: vizWindow.active ? 1.0 : 0.0
        Behavior on opacity {
            NumberAnimation { id: fadeAnim; duration: 350; easing.type: Easing.OutCubic }
        }

        SpectralCanvas {
            anchors.fill: parent
            mode: vizWindow.mode
            active: vizWindow.visible
            sidePaddingRatio: 0.04
            heightRatio: 0.86
        }
    }
}
