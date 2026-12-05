import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

// Live workspace preview driven directly by hyprctl clients (100% accurate window count & geometry)
// with live ScreencopyView overlaid on top of a themed app-icon + title fallback card.
Item {
    id: previewRoot
    property bool active: false
    property int workspaceId: 1
    property var _wallpaperMap: ({})
    property var _allClients: []
    property var _monitorsById: ({})

    clip: true

    function _normAddr(addr) {
        if (!addr) return "";
        return String(addr).toLowerCase().replace(/^0x/, "");
    }

    function iconFor(cls) {
        if (!cls) return "";
        const entry = DesktopEntries.heuristicLookup(cls);
        return entry ? entry.icon : cls;
    }

    function refreshGeometry() {
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        if (!geomQuery.running) geomQuery.running = true;
    }

    onActiveChanged: if (active) refreshGeometry()
    onWorkspaceIdChanged: if (active) refreshGeometry()
    Component.onCompleted: if (active) refreshGeometry()

    // Queries fresh live monitor and client geometry directly from Hyprland.
    Process {
        id: geomQuery
        command: ["bash", "-c", "printf '%s\\x1e%s\\n' \"$(hyprctl -j monitors | tr -d '\\n')\" \"$(hyprctl -j clients | tr -d '\\n')\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split("\x1e");
                if (parts.length < 2) return;
                try {
                    const mons = JSON.parse(parts[0]);
                    const mMap = {};
                    if (Array.isArray(mons)) {
                        for (let i = 0; i < mons.length; i++) {
                            if (mons[i] && mons[i].id !== undefined) mMap[String(mons[i].id)] = mons[i];
                        }
                    }
                    previewRoot._monitorsById = mMap;
                } catch (e) {}
                try {
                    const clients = JSON.parse(parts[1]);
                    previewRoot._allClients = Array.isArray(clients) ? clients : [];
                } catch (e) {}
            }
        }
    }

    // Looks up the matching Wayland toplevel handle (when available) for live ScreencopyView capture.
    function findWaylandToplevel(address) {
        const key = _normAddr(address);
        if (!key) return null;
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (t && _normAddr(t.address) === key) return t.wayland || null;
        }
        return null;
    }

    // Finds the matching monitor geometry object for a client.
    function resolveMonitor(clientIpc) {
        if (clientIpc && clientIpc.monitor !== undefined && clientIpc.monitor !== null) {
            const byId = _monitorsById[String(clientIpc.monitor)];
            if (byId) return byId;
        }
        if (clientIpc && Array.isArray(clientIpc.at)) {
            const wx = clientIpc.at[0], wy = clientIpc.at[1];
            const keys = Object.keys(_monitorsById);
            for (let i = 0; i < keys.length; i++) {
                const m = _monitorsById[keys[i]];
                const sc = (m.scale > 0) ? m.scale : 1.0;
                const rot = (m.transform === 1 || m.transform === 3 || m.transform === 5 || m.transform === 7);
                const lw = (rot ? m.height : m.width) / sc;
                const lh = (rot ? m.width : m.height) / sc;
                if (wx >= m.x - 16 && wx < m.x + lw + 16 && wy >= m.y - 16 && wy < m.y + lh + 16) {
                    return m;
                }
            }
        }
        return null;
    }

    // All mapped, visible Hyprland clients on the previewed workspace (never misses duplicates or XWayland apps).
    readonly property var _windows: {
        if (!previewRoot.active) return [];
        const list = previewRoot._allClients || [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || !c.workspace || c.workspace.id !== previewRoot.workspaceId) continue;
            if (c.hidden === true || c.mapped === false) continue;
            if (!Array.isArray(c.at) || !Array.isArray(c.size) || c.size[0] <= 0 || c.size[1] <= 0) continue;
            out.push(c);
        }
        return out;
    }

    // Resolves the assigned wallpaper path for the previewed workspace (Matugen or Vibe).
    readonly property string _wallpaperPath: {
        const wsKey = String(previewRoot.workspaceId);
        const mapped = _wallpaperMap[wsKey];
        if (mapped) return String(mapped);
        if (root.vibe && root.vibe.matugenActive) {
            const wsMap = root.vibe.matugenWorkspaceWallpapers;
            if (wsMap && wsMap[wsKey]) return String(wsMap[wsKey]);
            if (root.vibe.matugenWallpaper) return String(root.vibe.matugenWallpaper);
        }
        return "";
    }

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/vibe_state.json"
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (stateFile.text() || "").trim();
            if (!raw) return;
            try {
                const data = JSON.parse(raw);
                if (data && data.wallpapers && typeof data.wallpapers === "object") {
                    previewRoot._wallpaperMap = data.wallpapers;
                }
            } catch (e) {}
        }
    }

    // Preview wallpaper composite matching Wallpaper.qml's active fit mode.
    Item {
        id: previewBgLayer
        z: 0
        anchors.fill: parent

        readonly property string fitMode: root.barLayout ? (root.barLayout.wallpaperFit || "cover") : "cover"
        readonly property real viewAspect: (width > 0 && height > 0) ? (width / height) : (16.0 / 9.0)
        property int imgNatW: 0
        property int imgNatH: 0
        readonly property bool useAmbient: {
            if (fitMode !== "smart" || imgNatW <= 0 || imgNatH <= 0 || viewAspect <= 0) return false;
            const imgAspect = imgNatW / imgNatH;
            return Math.max(imgAspect / viewAspect, viewAspect / imgAspect) > 1.15;
        }
        readonly property int resolvedFill: {
            if (fitMode === "stretch") return Image.Stretch;
            if (fitMode === "fit" || useAmbient) return Image.PreserveAspectFit;
            return Image.PreserveAspectCrop;
        }
        readonly property string imgUrl: (previewRoot.active && previewRoot._wallpaperPath)
            ? ("file://" + encodeURI(previewRoot._wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F")) : ""

        onImgUrlChanged: { imgNatW = 0; imgNatH = 0; }

        Image {
            anchors.fill: parent
            visible: previewBgLayer.useAmbient
            source: previewBgLayer.useAmbient ? previewBgLayer.imgUrl : ""
            sourceSize.width: 320
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            layer.enabled: visible
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1.0
                blurMax: 32
                brightness: -0.22
                saturation: 0.15
            }
        }

        Image {
            anchors.fill: parent
            source: previewBgLayer.imgUrl
            fillMode: previewBgLayer.resolvedFill
            asynchronous: true
            smooth: true
            onStatusChanged: {
                if (status === Image.Ready && sourceSize.width > 0 && sourceSize.height > 0) {
                    previewBgLayer.imgNatW = sourceSize.width;
                    previewBgLayer.imgNatH = sourceSize.height;
                }
            }
        }
    }

    Repeater {
        model: previewRoot._windows
        delegate: Item {
            id: winBox
            required property var modelData
            readonly property var mon: previewRoot.resolveMonitor(modelData)
            readonly property var wlToplevel: {
                const _t = Hyprland.toplevels.values;
                return previewRoot.findWaylandToplevel(modelData.address);
            }

            readonly property real monX: mon ? (mon.x || 0) : 0
            readonly property real monY: mon ? (mon.y || 0) : 0
            readonly property real monScale: (mon && mon.scale > 0) ? mon.scale : 1.0
            readonly property int monTransform: mon ? (mon.transform || 0) : 0
            readonly property bool monRotated: monTransform === 1 || monTransform === 3 || monTransform === 5 || monTransform === 7
            readonly property real rawW: (mon && mon.width > 0) ? mon.width : 1920
            readonly property real rawH: (mon && mon.height > 0) ? mon.height : 1080
            readonly property real logicalW: Math.max(1, (monRotated ? rawH : rawW) / monScale)
            readonly property real logicalH: Math.max(1, (monRotated ? rawW : rawH) / monScale)

            x: Math.round(previewRoot.width * ((modelData.at[0] - monX) / logicalW))
            y: Math.round(previewRoot.height * ((modelData.at[1] - monY) / logicalH))
            width: Math.max(16, Math.round(previewRoot.width * (modelData.size[0] / logicalW)))
            height: Math.max(16, Math.round(previewRoot.height * (modelData.size[1] / logicalH)))
            z: (modelData.floating ? 1000 : 100) - Math.min(90, modelData.focusHistoryID !== undefined ? modelData.focusHistoryID : 0)
            clip: true

            // Clean themed window fallback card (visible whenever Hyprland isn't rendering off-screen workspace frames).
            Rectangle {
                anchors.fill: parent
                radius: root.sharpCorners ? 0 : 6
                color: root.vibe ? Qt.rgba(root.vibe.surfaceMenu.r, root.vibe.surfaceMenu.g, root.vibe.surfaceMenu.b, 0.88) : Qt.rgba(0.10, 0.11, 0.16, 0.88)
                border.width: 1
                border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.35) : Qt.rgba(1, 1, 1, 0.16)

                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 16, 220)
                    spacing: 6

                    IconImage {
                        Layout.alignment: Qt.AlignHCenter
                        implicitSize: Math.max(20, Math.min(44, Math.round(Math.min(winBox.width, winBox.height) * 0.24)))
                        source: Quickshell.iconPath(previewRoot.iconFor(winBox.modelData.class || winBox.modelData.initialClass), true)
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        text: winBox.modelData.title || winBox.modelData.class || "Window"
                        font.pixelSize: Math.max(9, Math.min(12, Math.round(winBox.width * 0.045)))
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }

                    Text {
                        visible: winBox.height >= 72
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: winBox.modelData.class || ""
                        font.pixelSize: 9
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }
            }

            // Live compositor texture overlays seamlessly on top whenever Hyprland provides a live frame.
            ScreencopyView {
                anchors.fill: parent
                visible: !!winBox.wlToplevel
                captureSource: winBox.wlToplevel
                live: previewRoot.active && !!winBox.wlToplevel
            }

            Rectangle {
                anchors.fill: parent
                radius: root.sharpCorners ? 0 : 6
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)
            }
        }
    }
}
