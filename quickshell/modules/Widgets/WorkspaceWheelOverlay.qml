pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "."

PanelWindow {
    id: overlayRoot
    required property var modelData
    screen: modelData
    readonly property real screenScale: root.screenScaleFor(modelData)

    property bool shown: false
    property int previewWorkspaceId: 1
    visible: shown
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-workspacewheel"
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }

    // Click-through OSD so the full-screen Overlay never swallows clicks.
    mask: Region {}

    // Resolves the Hyprland monitor for this overlay screen.
    readonly property var hyprMon: overlayRoot.screen ? Hyprland.monitorFor(overlayRoot.screen) : null
    readonly property bool suppressedByFullscreen: {
        if (hyprMon && hyprMon.activeWorkspace) return hyprMon.activeWorkspace.hasFullscreen;
        return root.mainScreenFullscreen && overlayRoot.screen === root.mainScreen;
    }
    readonly property bool previewActive: overlayRoot.shown && !overlayRoot.suppressedByFullscreen

    function _activeWorkspaceOnThisScreen() {
        if (overlayRoot.hyprMon && overlayRoot.hyprMon.activeWorkspace) {
            return overlayRoot.hyprMon.activeWorkspace.id;
        }
        if (root.ws && overlayRoot.screen && root.ws.byScreen[overlayRoot.screen.name] !== undefined) {
            return root.ws.byScreen[overlayRoot.screen.name];
        }
        return -1;
    }

    onSuppressedByFullscreenChanged: {
        if (suppressedByFullscreen && shown) {
            hideTimer.stop();
            shown = false;
            wheel._opened = false;
        }
    }

    Timer {
        id: hideTimer
        // Closes the wheel after idle; dispatches the real workspace switch.
        interval: 1400
        onTriggered: {
            overlayRoot.shown = false;
            wheel._opened = false;
            if (overlayRoot.suppressedByFullscreen) return;

            const workspaceId = wheel.validWorkspaceIds[wheel.selectedIndex];
            if (workspaceId === undefined) return;

            // Skip spawning hyprctl if this monitor is already on workspaceId.
            if (workspaceId === overlayRoot._activeWorkspaceOnThisScreen()) return;

            focusDispatch.command = ["hyprctl", "dispatch", "hl.dsp.focus({workspace = " + workspaceId + "})"];
            focusDispatch.running = false;
            focusDispatch.running = true;
        }
    }

    Process { id: focusDispatch }

    function stepSelection(delta) {
        if (overlayRoot.suppressedByFullscreen) return;
        overlayRoot.shown = true;
        hideTimer.restart();
        if (!wheel._opened) {
            wheel._opened = true;
            const active = overlayRoot._activeWorkspaceOnThisScreen();
            // Only re-select for a recognized workspace id (active can be -1).
            if (wheel.validWorkspaceIds.indexOf(active) >= 0) {
                wheel.selectTo(wheel.indexForWorkspaceId(active));
            }
            star.snapTo(wheel.selectedIndex);
            star.selectedIndex = wheel.selectedIndex;
            overlayRoot.previewWorkspaceId = wheel.validWorkspaceIds[wheel.selectedIndex];
        } else {
            wheel.step(delta);
        }
    }

    Item {
        anchors.fill: parent
        visible: !overlayRoot.suppressedByFullscreen

        // Resolves the monitor currently owning previewWorkspaceId.
        readonly property var _previewHyprMon: {
            const wsList = Hyprland.workspaces.values;
            for (let i = 0; i < wsList.length; i++) {
                const w = wsList[i];
                if (w && w.id === overlayRoot.previewWorkspaceId && w.monitor) return w.monitor;
            }
            return overlayRoot.hyprMon;
        }

        // Computes logical aspect ratio accounting for monitor transform.
        readonly property real _aspect: {
            const m = _previewHyprMon;
            if (m && m.width > 0 && m.height > 0) {
                const t = m.lastIpcObject ? m.lastIpcObject.transform : 0;
                const rotated = (t === 1 || t === 3 || t === 5 || t === 7);
                return rotated ? (m.height / m.width) : (m.width / m.height);
            }
            return (overlayRoot.width > 0 && overlayRoot.height > 0)
                ? (overlayRoot.width / overlayRoot.height)
                : (16 / 9);
        }

        // Reserves right-side wheel width capped at 45% of screen width.
        readonly property real _wheelReserve: Math.min(
            Math.round(590 / overlayRoot.screenScale),
            Math.round(overlayRoot.width * 0.45)
        )
        readonly property real _sidePad: Math.round(32 / overlayRoot.screenScale)
        readonly property real _maxPreviewW: Math.max(120, overlayRoot.width - _wheelReserve - _sidePad * 2)
        readonly property real _maxPreviewH: overlayRoot.height * 0.56
        readonly property real previewWidth: Math.min(_maxPreviewW, _maxPreviewH * _aspect)
        readonly property real previewHeight: previewWidth / _aspect

        // Wide ambient shadow layer.
        RectangularShadow {
            anchors.fill: previewFrame
            radius: previewFrame.radius
            color: "#cc000000"
            blur: Math.round(72 / overlayRoot.screenScale)
            spread: Math.round(6 / overlayRoot.screenScale)
            offset.x: 0
            offset.y: Math.round(18 / overlayRoot.screenScale)
        }

        // Tighter key shadow layer.
        RectangularShadow {
            anchors.fill: previewFrame
            radius: previewFrame.radius
            color: "#d8000000"
            blur: Math.round(22 / overlayRoot.screenScale)
            spread: Math.round(2 / overlayRoot.screenScale)
            offset.x: 0
            offset.y: Math.round(6 / overlayRoot.screenScale)
        }

        Item {
            id: previewFrame
            width: parent.previewWidth
            height: parent.previewHeight
            readonly property real _desiredX: Math.round((parent.width - width) / 2 - 60 / overlayRoot.screenScale)
            x: Math.max(parent._sidePad, Math.min(_desiredX, parent.width - parent._wheelReserve - width))
            anchors.verticalCenter: parent.verticalCenter

            readonly property real radius: root.sharpCorners ? 0 : Math.round(10 / overlayRoot.screenScale)
            readonly property bool useRoundedMask: overlayRoot.previewActive && radius > 0

            Rectangle {
                id: previewMask
                anchors.fill: parent
                color: "white"
                radius: previewFrame.radius
                visible: false
                layer.enabled: previewFrame.useRoundedMask
                layer.smooth: true
            }

            Rectangle {
                anchors.fill: parent
                color: "#0a0b10"
                clip: true
                layer.enabled: previewFrame.useRoundedMask
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: previewMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Loader {
                    id: previewLoader
                    anchors.fill: parent
                    active: overlayRoot.previewActive
                    sourceComponent: WorkspaceWheelPreview {
                        workspaceId: overlayRoot.previewWorkspaceId
                        active: overlayRoot.previewActive
                    }
                }
            }
        }

        // Bounded band (not full monitor height) for the wheel's arc.
        Item {
            id: wheelArea
            width: parent.width
            height: parent.height * 0.9
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter

            // Strip reserved for the star hub, clear of the wheel's tiles.
            readonly property real starStripWidth: Math.round(55 / overlayRoot.screenScale)

            WorkspaceWheel {
                id: wheel
                property bool _opened: false
                activeWorkspaceIds: {
                    const mons = Hyprland.monitors.values;
                    if (mons && mons.length > 0) {
                        const ids = [];
                        for (let i = 0; i < mons.length; i++) {
                            if (mons[i] && mons[i].activeWorkspace) ids.push(mons[i].activeWorkspace.id);
                        }
                        return ids;
                    }
                    return root.ws ? Object.values(root.ws.byScreen) : [];
                }
                screenScale: overlayRoot.screenScale
                width: parent.width - parent.starStripWidth
                height: parent.height
                // Updates highlight and preview; hideTimer dispatches switch.
                onWorkspaceSwitched: (workspaceId) => {
                    star.selectedIndex = wheel.selectedIndex;
                    overlayRoot.previewWorkspaceId = workspaceId;
                }
            }

            // Fixed hub: vertically centered, in the reserved star strip.
            WorkspaceWheelStar {
                id: star
                screenScale: overlayRoot.screenScale
                count: wheel.count
                anchors.right: parent.right
                anchors.rightMargin: Math.round(14 / overlayRoot.screenScale)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
