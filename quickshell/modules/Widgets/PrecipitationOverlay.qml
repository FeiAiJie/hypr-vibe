import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Background-layer rain and snow shader overlay driven by live weather state.
PanelWindow {
    id: precipWindow

    required property var modelData
    screen: modelData

    visible: resolvedMode !== "off" && !root.anyScreenFullscreen
    anchors { top: true; bottom: true; left: true; right: true; }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "quickshell-precipitation"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    color: "transparent"

    property string overrideMode: "auto"
    property var _wallpaperMap: ({})
    property int currentWorkspaceId: 1
    readonly property string wallpaperPath: {
        const mapped = _wallpaperMap[String(currentWorkspaceId)];
        return mapped ? String(mapped) : "";
    }

    // Encodes a local filesystem path as a file:// URL safely.
    function _toFileUrl(path) {
        if (!path) return "";
        return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    // Resolves rain, snow, or off from the active vibe weather state.
    readonly property string weatherMode: {
        const state = root.vibe ? root.vibe.state : "";
        if (state.indexOf("rain") !== -1 || state.indexOf("storm") !== -1) return "rain";
        if (state.indexOf("snow") !== -1) return "snow";
        return "off";
    }
    readonly property string resolvedMode: overrideMode === "auto" ? weatherMode : overrideMode

    onResolvedModeChanged: precipWindow.elapsed = 0.0

    // Watches ~/.cache/precip_override for manual precipitation mode overrides.
    FileView {
        id: overrideFile
        path: Quickshell.env("HOME") + "/.cache/precip_override"
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: {
            const cleaned = (overrideFile.text() || "").trim();
            const allowed = cleaned === "auto" || cleaned === "rain" || cleaned === "snow" || cleaned === "off";
            precipWindow.overrideMode = allowed ? cleaned : "auto";
        }
        onLoadFailed: precipWindow.overrideMode = "auto"
    }

    // Updates this screen's active workspace ID from shared WorkspaceState.
    function workspaceIdForThisScreen() {
        if (!root.ws || !precipWindow.modelData) return;
        const id = root.ws.byScreen[precipWindow.modelData.name];
        const nextId = id !== undefined ? id : 1;
        if (nextId !== precipWindow.currentWorkspaceId) {
            precipWindow.currentWorkspaceId = nextId;
        }
    }

    Connections {
        target: root.ws
        function onByScreenChanged() {
            precipWindow.workspaceIdForThisScreen();
        }
    }

    // Watches ~/.cache/vibe_state.json for workspace wallpaper path mappings.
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
                    precipWindow._wallpaperMap = data.wallpapers;
                }
            } catch (e) {}
        }
    }

    // Live wind angle, rainfall intensity, and solar glint lighting uniforms.
    property real windAngle: 0.32
    property real precipInches: 0.0
    property real sunLightDirX: 0.0
    property real sunLightDirY: -0.4
    property color sunGlintTint: Qt.rgba(1.0, 1.0, 1.0, 1.0)
    property real _cachedLat: 0.0
    property real _cachedLon: 0.0
    readonly property real latitude: {
        const s = root.timeSettings ? parseFloat(root.timeSettings.lat) : NaN;
        return Number.isFinite(s) ? s : _cachedLat;
    }
    readonly property real longitude: {
        const s = root.timeSettings ? parseFloat(root.timeSettings.lon) : NaN;
        return Number.isFinite(s) ? s : _cachedLon;
    }
    onLatitudeChanged: if (visible) updateSunPosition()
    onLongitudeChanged: if (visible) updateSunPosition()

    // Computes solar elevation and azimuth relative to screenFacingAzimuth.
    function updateSunPosition() {
        if (latitude === 0.0 && longitude === 0.0) return;
        const rad = Math.PI / 180.0;
        const now = new Date();
        const JD = now.getTime() / 86400000.0 + 2440587.5;
        const n = JD - 2451545.0;
        const L = (280.460 + 0.9856474 * n) % 360;
        const g = (357.528 + 0.9856003 * n) % 360;
        const lambda = L + 1.915 * Math.sin(g * rad) + 0.020 * Math.sin(2 * g * rad);
        const epsilon = 23.439 - 0.0000004 * n;
        const alpha = Math.atan2(Math.cos(epsilon * rad) * Math.sin(lambda * rad), Math.cos(lambda * rad)) / rad;
        const sinDelta = Math.max(-1.0, Math.min(1.0, Math.sin(epsilon * rad) * Math.sin(lambda * rad)));
        const delta = Math.asin(sinDelta) / rad;

        let GMST = (18.697374558 + 24.06570982441908 * n) % 24;
        if (GMST < 0) GMST += 24;
        const LST_deg = (GMST * 15 + longitude) % 360;
        let H = (LST_deg - alpha + 360) % 360;
        if (H > 180) H -= 360;

        const latRad = latitude * rad, deltaRad = delta * rad, Hrad = H * rad;
        const sinElev = Math.max(-1.0, Math.min(1.0, Math.sin(latRad) * Math.sin(deltaRad) + Math.cos(latRad) * Math.cos(deltaRad) * Math.cos(Hrad)));
        const elevation = Math.asin(sinElev) / rad;
        let azimuth = Math.atan2(-Math.sin(Hrad), Math.tan(deltaRad) * Math.cos(latRad) - Math.sin(latRad) * Math.cos(Hrad)) / rad;
        azimuth = (azimuth + 360) % 360;

        let relAz = azimuth - root.screenFacingAzimuth;
        while (relAz > 180) relAz -= 360;
        while (relAz < -180) relAz += 360;
        const relAzRad = relAz * rad;
        const elevRad = elevation * rad;

        precipWindow.sunLightDirX = Math.sin(relAzRad);
        precipWindow.sunLightDirY = -Math.max(0.15, Math.sin(Math.max(elevRad, 0.05)));

        if (elevation > 0) {
            const t = Math.max(0, Math.min(1, elevation / 30.0));
            precipWindow.sunGlintTint = Qt.rgba(
                1.0 - 0.08 * t,
                0.72 + 0.24 * t,
                0.45 + 0.51 * t,
                1.0
            );
        } else {
            precipWindow.sunGlintTint = Qt.rgba(0.75, 0.82, 1.0, 1.0);
        }
    }

    // Periodically updates solar lighting direction while overlay is active.
    Timer {
        interval: 120000
        running: precipWindow.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: precipWindow.updateSunPosition()
    }

    // Parses wind speed, wind bearing, precipitation, and coordinates.
    FileView {
        id: weatherFile
        path: Quickshell.env("HOME") + "/.cache/weather_full.json"
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (weatherFile.text() || "").trim();
            if (!raw) return;
            try {
                const data = JSON.parse(raw);
                const cond = data.current_condition && data.current_condition[0];
                if (cond) {
                    const speedMps = parseFloat(cond.windspeedKmph) / 3.6;
                    const bearingRad = parseFloat(cond.winddirDegree) * Math.PI / 180.0;
                    if (Number.isFinite(speedMps) && Number.isFinite(bearingRad)) {
                        const magnitude = Math.atan(speedMps / 9.0);
                        const sign = Math.sin(bearingRad) >= 0 ? 1.0 : -1.0;
                        precipWindow.windAngle = Math.max(0.15, Math.min(0.75, magnitude)) * sign;
                    }
                    const precip = parseFloat(cond.precipInches);
                    precipWindow.precipInches = Number.isFinite(precip) ? Math.max(0.0, precip) : 0.0;
                }
                const area = data.nearest_area && data.nearest_area[0];
                if (area) {
                    const lat = parseFloat(area.latitude);
                    const lon = parseFloat(area.longitude);
                    precipWindow._cachedLat = Number.isFinite(lat) ? lat : 0.0;
                    precipWindow._cachedLon = Number.isFinite(lon) ? lon : 0.0;
                    if (precipWindow.visible) precipWindow.updateSunPosition();
                }
            } catch (e) {}
        }
    }

    Component.onCompleted: workspaceIdForThisScreen()

    readonly property string fitMode: root.barLayout ? (root.barLayout.wallpaperFit || "cover") : "cover"
    readonly property real screenAspect: (width > 0 && height > 0) ? (width / height) : (16.0 / 9.0)

    function needsAmbientFraming(imgW, imgH) {
        if (precipWindow.fitMode !== "smart") return false;
        if (imgW <= 0 || imgH <= 0 || precipWindow.screenAspect <= 0) return false;
        const imgAspect = imgW / imgH;
        const ratio = Math.max(imgAspect / precipWindow.screenAspect, precipWindow.screenAspect / imgAspect);
        return ratio > 1.15;
    }

    function _refreshBgSource() {
        if (precipWindow.visible) precipBgSource.scheduleUpdate();
    }

    onFitModeChanged: _refreshBgSource()
    onWidthChanged: _refreshBgSource()
    onHeightChanged: _refreshBgSource()
    onVisibleChanged: _refreshBgSource()
    onWallpaperPathChanged: {
        precipBgLayer.imgNatW = 0;
        precipBgLayer.imgNatH = 0;
    }

    // Composite wallpaper texture matching Wallpaper.qml's active fit mode.
    Item {
        id: precipBgLayer
        anchors.fill: parent
        visible: precipWindow.visible

        property int imgNatW: 0
        property int imgNatH: 0
        readonly property bool useAmbient: precipWindow.needsAmbientFraming(imgNatW, imgNatH)
        readonly property int resolvedFill: {
            if (precipWindow.fitMode === "stretch") return Image.Stretch;
            if (precipWindow.fitMode === "fit" || useAmbient) return Image.PreserveAspectFit;
            return Image.PreserveAspectCrop;
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
        }

        Image {
            id: precipAmbientBg
            anchors.fill: parent
            visible: precipBgLayer.useAmbient
            source: (precipWindow.visible && precipBgLayer.useAmbient && precipWindow.wallpaperPath)
                ? precipWindow._toFileUrl(precipWindow.wallpaperPath) : ""
            sourceSize.width: 480
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            layer.enabled: visible
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1.0
                blurMax: 48
                brightness: -0.22
                saturation: 0.15
            }
            onStatusChanged: if (status === Image.Ready) precipWindow._refreshBgSource()
        }

        Image {
            id: wallpaperSource
            anchors.fill: parent
            source: (precipWindow.visible && precipWindow.wallpaperPath) ? precipWindow._toFileUrl(precipWindow.wallpaperPath) : ""
            fillMode: precipBgLayer.resolvedFill
            asynchronous: true
            cache: false
            smooth: true
            onStatusChanged: {
                if (status === Image.Ready && sourceSize.width > 0 && sourceSize.height > 0) {
                    precipBgLayer.imgNatW = sourceSize.width;
                    precipBgLayer.imgNatH = sourceSize.height;
                    precipWindow._refreshBgSource();
                }
            }
        }
    }

    ShaderEffectSource {
        id: precipBgSource
        sourceItem: precipBgLayer
        live: false
        hideSource: true
        smooth: true
        textureSize: Qt.size(Math.max(1, precipWindow.width), Math.max(1, precipWindow.height))
    }

    // Drives shader time and rain droplet physics in lockstep with VSync.
    property real elapsed: 0.0
    FrameAnimation {
        running: precipWindow.visible
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            precipWindow.elapsed += dt;
            if (precipWindow.resolvedMode === "rain" && rainLoader.item) {
                rainLoader.item.step(dt);
            }
        }
    }

    // Caps physical droplet diameter in UV units using screen pixel density.
    readonly property real maxDropletRadiusUv: {
        const density = screen && screen.physicalPixelDensity ? screen.physicalPixelDensity : 4.0;
        const diameterPx = 0.25 * 25.4 * density;
        const w = width > 0 ? width : (screen && screen.width > 0 ? screen.width : 1920);
        return (diameterPx / 2) / w;
    }

    // Loads droplet simulation and rain shader only while rain mode is active.
    Loader {
        id: rainLoader
        anchors.fill: parent
        active: precipWindow.resolvedMode === "rain"
        sourceComponent: Item {
            anchors.fill: parent
            function step(dt) { dropletSim.tick(dt); }

            RainDropletSimulation {
                id: dropletSim
                precipInches: precipWindow.precipInches
                maxVisualRadius: precipWindow.maxDropletRadiusUv
            }

            ShaderEffect {
                anchors.fill: parent
                property var source: precipBgSource
                property real uTime: precipWindow.elapsed
                property vector2d uResolution: Qt.vector2d(Math.max(1, width), Math.max(1, height))
                property real uIntensity: 0.85
                property real uWindAngle: precipWindow.windAngle
                property real uPrecipIntensity: Math.max(0.0, Math.min(1.0, precipWindow.precipInches / 0.3))
                property real uCavaExclusionY: height > 0 ? Math.round(140 / root.screenScaleFor(precipWindow.screen)) / height : 0.0
                property var uDroplets: dropletSim.dropletTexture
                property int uDropletCount: dropletSim.dropletCount
                property vector2d uSunLightDir: Qt.vector2d(precipWindow.sunLightDirX, precipWindow.sunLightDirY)
                property vector3d uGlintTint: Qt.vector3d(precipWindow.sunGlintTint.r, precipWindow.sunGlintTint.g, precipWindow.sunGlintTint.b)
                fragmentShader: Qt.resolvedUrl("shaders/rain.frag.qsb")
            }
        }
    }

    // Loads snow shader pass only while snow mode is active.
    Loader {
        id: snowLoader
        anchors.fill: parent
        active: precipWindow.resolvedMode === "snow"
        sourceComponent: ShaderEffect {
            anchors.fill: parent
            property var source: precipBgSource
            property real uTime: precipWindow.elapsed
            property vector2d uResolution: Qt.vector2d(Math.max(1, width), Math.max(1, height))
            property real uIntensity: 0.9
            property real uWindAngle: precipWindow.windAngle
            property real uPrecipIntensity: Math.max(0.35, Math.min(1.0, 0.35 + (precipWindow.precipInches / 0.3) * 0.65))
            property vector2d uSunLightDir: Qt.vector2d(precipWindow.sunLightDirX, precipWindow.sunLightDirY)
            property vector3d uGlintTint: Qt.vector3d(precipWindow.sunGlintTint.r, precipWindow.sunGlintTint.g, precipWindow.sunGlintTint.b)
            fragmentShader: Qt.resolvedUrl("shaders/snow.frag.qsb")
        }
    }
}
