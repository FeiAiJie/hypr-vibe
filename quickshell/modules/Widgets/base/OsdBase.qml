import QtQuick
import Quickshell
import Quickshell.Wayland

// Transient overlay-layer OSD panel with auto-hide timer and click-through.
PanelWindow {
    id: osdRoot

    property var modelData
    screen: modelData

    property bool shown: false
    property int timeoutMs: 2500
    property color surfaceColor: (typeof root !== "undefined" && root.vibe) ? root.vibe.surfaceOsd : "#181B24"

    default property alias content: contentHolder.data

    // Shows the OSD and restarts its auto-hide countdown.
    function show() {
        hideTimer.restart();
        shown = true;
    }

    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-osd-base"

    color: "transparent"
    visible: true

    onShownChanged: if (shown) hideTimer.restart(); else hideTimer.stop()

    Timer {
        id: hideTimer
        interval: osdRoot.timeoutMs
        onTriggered: osdRoot.shown = false
    }

    // Collapses pointer mask to zero while hidden so clicks pass through.
    Item {
        id: inputMask
        visible: false
        width: osdRoot.shown ? parent.width : 0
        height: osdRoot.shown ? parent.height : 0
    }
    mask: Region { item: inputMask }

    Rectangle {
        id: background
        anchors.fill: parent
        color: osdRoot.surfaceColor
        opacity: osdRoot.shown ? 1 : 0
        radius: (typeof root !== "undefined" && root.sharpCorners) ? 0 : 12

        Item {
            id: contentHolder
            anchors.fill: parent
        }
    }
}
