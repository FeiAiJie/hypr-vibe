import QtQuick
import Quickshell
import Quickshell.Wayland

// Interactive layer-shell menu base with click-outside and Escape dismiss.
PanelWindow {
    id: menuRoot

    property var modelData
    screen: modelData

    property bool shown: false
    property color surfaceColor: (typeof root !== "undefined" && root.vibe) ? root.vibe.surfaceMenu : "#181B24"

    default property alias content: contentHolder.data

    WlrLayershell.layer: WlrLayer.Top
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-menu-base"
    color: "transparent"
    visible: true

    // Masks pointer input to zero when closed so clicks pass through.
    Item {
        id: inputMask
        visible: false
        width: menuRoot.shown ? parent.width : 0
        height: menuRoot.shown ? parent.height : 0
    }
    mask: Region { item: inputMask }

    onShownChanged: if (shown) rootContainer.forceActiveFocus()

    // Wraps backdrop dismiss, card surface, and Escape key handling.
    Item {
        id: rootContainer
        anchors.fill: parent
        focus: menuRoot.shown
        Keys.onEscapePressed: (event) => {
            event.accepted = true;
            menuRoot.shown = false;
        }

        MouseArea {
            anchors.fill: parent
            enabled: menuRoot.shown
            onClicked: menuRoot.shown = false
        }

        Rectangle {
            id: background
            x: contentHolder.childrenRect.x
            y: contentHolder.childrenRect.y
            width: contentHolder.childrenRect.width
            height: contentHolder.childrenRect.height
            color: menuRoot.surfaceColor
            opacity: menuRoot.shown ? 1 : 0
            visible: opacity > 0
            radius: (typeof root !== "undefined" && root.sharpCorners) ? 0 : 12

            MouseArea {
                anchors.fill: parent
                enabled: menuRoot.shown
                onClicked: {}
            }
        }

        Item {
            id: contentHolder
            anchors.fill: parent
            opacity: menuRoot.shown ? 1 : 0
            visible: opacity > 0
        }
    }
}
