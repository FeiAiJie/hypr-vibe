import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// Bottom-layer desktop widget base with layout registration and drag mode.
PanelWindow {
    id: widgetRoot

    property var modelData
    screen: modelData

    required property string widgetId
    property color surfaceColor: (typeof root !== "undefined" && root.vibe) ? root.vibe.surfaceWidget : "#181B24"
    property bool showBorder: false
    property color borderColor: (typeof root !== "undefined" && root.vibe) ? root.vibe.border : Qt.rgba(1, 1, 1, 0.2)
    property bool interactive: false
    property bool acceptsKeyboardInput: false
    readonly property real uiScale: (typeof root !== "undefined" && root.barHeightFor && widgetRoot.screen)
        ? (root.barHeightFor(widgetRoot.screen) / 34.0) : 1.0
    function s(px) { return Math.round(px * widgetRoot.uiScale); }

    default property alias content: contentHolder.data

    readonly property bool unlockedHere: (typeof root !== "undefined" && root.ws && widgetRoot.screen)
        ? root.isWorkspaceUnlocked(root.ws.byScreen[widgetRoot.screen.name])
        : false

    readonly property bool selected: (typeof root !== "undefined")
        && root.selectedWidgetId === widgetRoot.widgetId
        && root.selectedWidgetScreen === widgetRoot.screen
    onUnlockedHereChanged: if (!unlockedHere && widgetRoot.selected) root.selectedWidgetId = ""

    WlrLayershell.layer: WlrLayer.Bottom
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: widgetRoot.acceptsKeyboardInput ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-widget-base"

    color: "transparent"
    anchors.top: true
    anchors.left: true

    property var dragOverride: null
    readonly property var layoutPos: root.widgetLayout ? root.widgetLayout.positionFor(widgetRoot.widgetId, widgetRoot.screen) : null
    property point startCursor

    readonly property point _rawPos: widgetRoot.dragOverride
        ? Qt.point(widgetRoot.dragOverride.left, widgetRoot.dragOverride.top)
        : (widgetRoot.layoutPos
            ? Qt.point(Math.round(widgetRoot.layoutPos.cx - widgetRoot.width / 2), Math.round(widgetRoot.layoutPos.cy - widgetRoot.height / 2))
            : Qt.point(0, 0))

    readonly property var _clampedPos: (root.widgetLayout && widgetRoot.screen)
        ? root.widgetLayout.clampToScreenBounds(widgetRoot.screen, widgetRoot._rawPos.x, widgetRoot._rawPos.y, widgetRoot.width, widgetRoot.height)
        : { left: widgetRoot._rawPos.x, top: widgetRoot._rawPos.y }
    margins.top: widgetRoot._clampedPos.top
    margins.left: widgetRoot._clampedPos.left
    Behavior on margins.top {
        enabled: !dragHandler.active
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }
    Behavior on margins.left {
        enabled: !dragHandler.active
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    // Reports this widget's measured size to the layout registry.
    function _reportSize() {
        if (root.widgetLayout && widgetRoot.screen) {
            root.widgetLayout.registerSize(widgetRoot.widgetId, widgetRoot.screen, widgetRoot.implicitWidth, widgetRoot.implicitHeight);
        }
    }

    // Reports this widget's live screen center to the layout registry.
    function _reportPosition() {
        if (root.widgetLayout && widgetRoot.screen) {
            root.widgetLayout.registerPosition(widgetRoot.widgetId, widgetRoot.screen,
                widgetRoot.margins.left + widgetRoot.width / 2,
                widgetRoot.margins.top + widgetRoot.height / 2);
        }
    }

    Component.onCompleted: {
        widgetRoot._reportSize();
        widgetRoot._reportPosition();
    }
    Component.onDestruction: {
        if (root.widgetLayout && widgetRoot.screen) {
            root.widgetLayout.unregisterPosition(widgetRoot.widgetId, widgetRoot.screen);
        }
    }

    onImplicitWidthChanged: { widgetRoot._reportSize(); widgetRoot._reportPosition(); }
    onImplicitHeightChanged: { widgetRoot._reportSize(); widgetRoot._reportPosition(); }
    on_ClampedPosChanged: widgetRoot._reportPosition()

    // Click-through zero-size input mask used when non-interactive and locked.
    Item {
        id: inputMask
        visible: false
        width: 0
        height: 0
    }
    Region {
        id: inputMaskRegion
        item: inputMask
    }
    mask: (widgetRoot.interactive || widgetRoot.unlockedHere) ? null : inputMaskRegion

    Rectangle {
        id: background
        anchors.fill: parent
        color: widgetRoot.surfaceColor
        radius: (typeof root !== "undefined" && root.sharpCorners) ? 0 : widgetRoot.s(12)
        border.width: widgetRoot.selected ? 3 : (widgetRoot.unlockedHere ? 2 : (widgetRoot.showBorder ? 1 : 0))
        border.color: widgetRoot.selected
            ? (root.vibe ? root.vibe.danger : "#F38BA8")
            : (widgetRoot.unlockedHere ? (root.vibe ? root.vibe.accent : "#8EA6FF") : widgetRoot.borderColor)

        Item {
            id: contentHolder
            anchors.fill: parent
        }

        // Captures drag and selection gestures across the card while unlocked.
        Item {
            id: dragOverlay
            anchors.fill: parent

            DragHandler {
                id: dragHandler
                target: null
                enabled: widgetRoot.unlockedHere
                grabPermissions: PointerHandler.TakeOverForbidden
                property point startMargin

                onActiveChanged: {
                    if (active) {
                        startMargin = Qt.point(widgetRoot.margins.left, widgetRoot.margins.top);
                        if (root.widgetLayout) root.widgetLayout.clearAxisChoice(widgetRoot.widgetId);
                        cursorStartQuery.running = false;
                        cursorStartQuery.running = true;
                    } else {
                        cursorPollTimer.stop();
                        if (root.widgetLayout && widgetRoot.screen && widgetRoot.screen.width > 0 && widgetRoot.screen.height > 0 && widgetRoot.dragOverride) {
                            const cx = widgetRoot.dragOverride.left + widgetRoot.width / 2;
                            const cy = widgetRoot.dragOverride.top + widgetRoot.height / 2;
                            root.widgetLayout.savePosition(widgetRoot.widgetId, cx / widgetRoot.screen.width, cy / widgetRoot.screen.height);
                        }
                        widgetRoot.dragOverride = null;
                    }
                }
            }

            TapHandler {
                id: selectTap
                enabled: widgetRoot.unlockedHere
                onTapped: {
                    if (widgetRoot.selected) {
                        root.selectedWidgetId = "";
                    } else {
                        root.selectedWidgetId = widgetRoot.widgetId;
                        root.selectedWidgetScreen = widgetRoot.screen;
                    }
                }
            }
        }

        // Captures cursor coordinates at drag start.
        Process {
            id: cursorStartQuery
            command: ["hyprctl", "cursorpos"]
            running: false
            stdout: StdioCollector {
                onStreamFinished: {
                    const parts = text.trim().split(",");
                    if (parts.length < 2) return;
                    const sx = parseInt(parts[0], 10);
                    const sy = parseInt(parts[1], 10);
                    if (isNaN(sx) || isNaN(sy)) return;
                    widgetRoot.startCursor = Qt.point(sx, sy);
                    if (dragHandler.active) cursorPollTimer.start();
                }
            }
        }

        // Polls cursor coordinates while a drag is active.
        Timer {
            id: cursorPollTimer
            interval: 16
            repeat: true
            running: false
            onTriggered: if (dragHandler.active) cursorQuery.running = true
        }

        // Resolves live drag coordinates against screen bounds and siblings.
        Process {
            id: cursorQuery
            command: ["hyprctl", "cursorpos"]
            running: false
            stdout: StdioCollector {
                onStreamFinished: {
                    if (!dragHandler.active) return;
                    const parts = text.trim().split(",");
                    if (parts.length < 2) return;
                    const curX = parseInt(parts[0], 10);
                    const curY = parseInt(parts[1], 10);
                    if (isNaN(curX) || isNaN(curY)) return;
                    const pendingLeft = Math.round(dragHandler.startMargin.x + (curX - widgetRoot.startCursor.x));
                    const pendingTop = Math.round(dragHandler.startMargin.y + (curY - widgetRoot.startCursor.y));
                    const resolved = (root.widgetLayout && widgetRoot.screen)
                        ? root.widgetLayout.resolveDragPosition(widgetRoot.widgetId, widgetRoot.screen,
                            pendingLeft, pendingTop,
                            widgetRoot.width, widgetRoot.height)
                        : { left: pendingLeft, top: pendingTop };
                    widgetRoot.dragOverride = { left: resolved.left, top: resolved.top };
                    widgetRoot._reportPosition();
                }
            }
        }
    }
}
