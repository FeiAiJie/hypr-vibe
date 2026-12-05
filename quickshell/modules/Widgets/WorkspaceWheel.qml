import QtQuick
import "."

// Circular arc carousel positioning 10 workspace tiles by angular distance.
Item {
    id: wheelRoot
    property real screenScale: 1.0
    readonly property var validWorkspaceIds: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    readonly property int count: validWorkspaceIds.length
    property int selectedIndex: 0
    property var activeWorkspaceIds: []
    signal workspaceSwitched(int workspaceId)

    property real maxBulge: Math.round(160 / screenScale)
    property real edgeInset: Math.round(-120 / screenScale)
    property real wheelRadius: Math.round(372 / screenScale)
    property real thetaPower: 1.06
    property int maxVisibleDist: 4

    // Single animated selection index driving all tile positions together.
    property real animSelected: 0
    property bool _snapAnim: false
    Behavior on animSelected {
        enabled: !wheelRoot._snapAnim
        NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
    }
    onAnimSelectedChanged: _layout()

    // Computes signed shortest circular distance on the 10-tile ring.
    function circDist(i, sel) {
        var raw = i - sel;
        var wrapped = ((raw % count) + count) % count;
        if (wrapped > count / 2) wrapped -= count;
        return wrapped;
    }

    // Folds target index into animSelected's current revolution lap.
    function _shortestPathTarget(target) {
        return target + count * Math.round((animSelected - target) / count);
    }

    // Snaps the wheel immediately to the given index without animation.
    function selectTo(index) {
        selectedIndex = ((index % count) + count) % count;
        _snapAnim = true;
        animSelected = selectedIndex;
        _snapAnim = false;
        _layout();
    }

    // Advances selection by delta and emits workspaceSwitched.
    function step(delta) {
        selectedIndex = ((selectedIndex + delta) % count + count) % count;
        animSelected = _shortestPathTarget(selectedIndex);
        wheelRoot.workspaceSwitched(wheelRoot.validWorkspaceIds[selectedIndex]);
    }

    // Maps a 1-based Hyprland workspace ID to a 0-based tile index.
    function indexForWorkspaceId(wsId) {
        var idx = wheelRoot.validWorkspaceIds.indexOf(wsId);
        return idx >= 0 ? idx : 0;
    }

    // Recomputes depth, target size, coordinates, visibility, and z-order.
    function _layout() {
        for (var i = 0; i < count; i++) {
            var tile = tileRepeater.itemAt(i);
            if (!tile) continue;
            var dist = circDist(i, animSelected);
            var half = count / 2;
            var theta = Math.sign(dist) * (Math.PI / 2) * Math.pow(Math.abs(dist) / half, thetaPower);
            var depthFrac = Math.cos(theta);
            var targetW = Math.round((280 + 150 * depthFrac) / wheelRoot.screenScale);
            var targetH = Math.round((72 + 40 * depthFrac) / wheelRoot.screenScale);
            var y = wheelRoot.height / 2 + Math.sin(theta) * wheelRadius - targetH / 2;
            var bulge = maxBulge * depthFrac;
            var x = wheelRoot.width - edgeInset - targetW - bulge;

            tile.depthFrac = depthFrac;
            tile.selected = (i === selectedIndex);
            tile.isActive = wheelRoot.activeWorkspaceIds.indexOf(tile.wsId) !== -1;
            tile.x = x;
            tile.y = y;
            tile.visible = Math.abs(dist) <= maxVisibleDist;
            tile.z = tile.selected ? 1000 : Math.round(depthFrac * 100);
        }
    }

    onWidthChanged: _layout()
    onHeightChanged: _layout()
    onActiveWorkspaceIdsChanged: _layout()

    Repeater {
        id: tileRepeater
        model: wheelRoot.count
        delegate: WorkspaceWheelTile {
            id: wheelTile
            readonly property int wsId: wheelRoot.validWorkspaceIds[wheelTile.index]
            kanji: root.workspaceWheelData ? root.workspaceWheelData.kanjiNumbers[wsId - 1] : String(wsId)
            icons: {
                const list = root.workspaceWheelData ? root.workspaceWheelData.wsIcons[String(wsId)] : null;
                return (list && list.length > 0) ? list.slice(0, 3) : [];
            }
            screenScale: wheelRoot.screenScale
        }
    }

    Component.onCompleted: _layout()
}
