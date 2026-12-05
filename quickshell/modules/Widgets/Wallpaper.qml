import QtQuick
import QtQuick.Effects
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Per-monitor wallpaper layer supporting static images (zero-jump ripple transitions + Smart/Cover/Fit/Stretch scaling),
// animated GIFs, and MP4/WebM videos.
PanelWindow {
    id: wallpaperWindow

    required property var modelData
    screen: modelData

    visible: true
    anchors { top: true; bottom: true; left: true; right: true; }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "quickshell-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    color: "black"

    property int currentWorkspaceId: 1
    property var _wallpaperMap: ({})
    readonly property string fitMode: root.barLayout ? (root.barLayout.wallpaperFit || "cover") : "cover"
    readonly property real screenAspect: (width > 0 && height > 0) ? (width / height) : (16.0 / 9.0)

    readonly property string _matugenWp: {
        if (!root.vibe || !root.vibe.matugenActive) return "";
        const wsKey = String(currentWorkspaceId);
        // Prefer synchronous vibe_state.json picks over delayed Matugen state.
        const freshPick = _wallpaperMap[wsKey];
        if (freshPick) return String(freshPick);
        const wsMap = root.vibe.matugenWorkspaceWallpapers;
        if (wsMap && wsMap[wsKey]) return String(wsMap[wsKey]);
        const monName = wallpaperWindow.modelData ? wallpaperWindow.modelData.name : "";
        const monMap = root.vibe.matugenWallpapers;
        if (monName && monMap && monMap[monName]) return String(monMap[monName]);
        return root.vibe.matugenWallpaper ? String(root.vibe.matugenWallpaper) : "";
    }
    readonly property string currentPath: {
        if (_matugenWp !== "") return _matugenWp;
        const mapped = _wallpaperMap[String(currentWorkspaceId)];
        return mapped ? String(mapped) : "";
    }
    readonly property string _lowerPath: currentPath.toLowerCase()
    readonly property bool isGif: _lowerPath.endsWith(".gif")
    readonly property bool isVideo: _lowerPath.endsWith(".mp4") || _lowerPath.endsWith(".webm") ||
                                    _lowerPath.endsWith(".mkv") || _lowerPath.endsWith(".mov") ||
                                    _lowerPath.endsWith(".m4v")
    readonly property bool isAnimatedMedia: isGif || isVideo

    // Encodes a local filesystem path as a file:// URL safely.
    function _toFileUrl(path) {
        if (!path) return "";
        return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    // Resolves this screen's active workspace ID from shared WorkspaceState.
    function workspaceIdForThisScreen() {
        if (!root.ws || !wallpaperWindow.modelData) return;
        const id = root.ws.byScreen[wallpaperWindow.modelData.name];
        const nextId = id !== undefined ? id : 1;
        if (nextId !== wallpaperWindow.currentWorkspaceId) {
            wallpaperWindow.currentWorkspaceId = nextId;
        }
    }

    Connections {
        target: root.ws
        function onByScreenChanged() {
            wallpaperWindow.workspaceIdForThisScreen();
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
                    wallpaperWindow._wallpaperMap = data.wallpapers;
                }
            } catch (e) {}
        }
    }

    Component.onCompleted: workspaceIdForThisScreen()

    // Ping-pong image slot state keeping only one texture loaded while idle.
    property int activeSlot: 0
    property string slot0Path: ""
    property string slot1Path: ""
    property bool transitionArmed: false
    property vector2d rippleOrigin: Qt.vector2d(0.5, 0.5)
    property real rippleFrequency: 24.0
    property real rippleRingWidth: 0.08
    property real rippleDecay: 3.5
    property real rippleAmplitude: 0.14
    property int rippleDuration: 1400

    readonly property string activeSlotPath: activeSlot === 0 ? slot0Path : slot1Path
    readonly property string stagingSlotPath: activeSlot === 0 ? slot1Path : slot0Path

    function _setStagingPath(path) {
        if (activeSlot === 0) slot1Path = path;
        else slot0Path = path;
    }

    function _setActivePath(path) {
        if (activeSlot === 0) slot0Path = path;
        else slot1Path = path;
    }

    // Arms a ripple transition when a static wallpaper path changes.
    onCurrentPathChanged: {
        if (currentPath === "" || isAnimatedMedia) {
            rippleAnim.stop();
            transitionArmed = false;
            return;
        }
        if (activeSlotPath === "") {
            transitionArmed = false;
            _setActivePath(currentPath);
            return;
        }
        if (currentPath === activeSlotPath) {
            rippleAnim.stop();
            transitionArmed = false;
            _setStagingPath("");
            return;
        }
        if (currentPath === stagingSlotPath && (transitionArmed || rippleAnim.running)) {
            return;
        }
        rippleAnim.stop();
        transitionArmed = true;
        rippleOrigin = Qt.vector2d(Math.random(), Math.random());
        rippleFrequency = 16.0 + Math.random() * 18.0;
        rippleRingWidth = 0.05 + Math.random() * 0.07;
        rippleDecay = 2.0 + Math.random() * 3.5;
        rippleAmplitude = 0.06 + Math.random() * 0.10;
        rippleDuration = 1000 + Math.round(Math.random() * 900);
        _setStagingPath(currentPath);
    }

    onSlot0PathChanged: {
        slot0Layer.imgNatW = 0;
        slot0Layer.imgNatH = 0;
    }

    onSlot1PathChanged: {
        slot1Layer.imgNatW = 0;
        slot1Layer.imgNatH = 0;
    }

    // Starts the ripple once the staging image and any Smart backdrop finish.
    function _tryStartRipple(slotIndex) {
        if (slotIndex === activeSlot) return;
        if (!transitionArmed) return;
        const layer = slotIndex === 0 ? slot0Layer : slot1Layer;
        const mainImg = slotIndex === 0 ? slot0Image : slot1Image;
        const bgImg = slotIndex === 0 ? slot0Bg : slot1Bg;
        if (mainImg.status === Image.Error) {
            transitionArmed = false;
            console.log("Wallpaper.qml: failed to load", mainImg.source, "- keeping previous");
            _setStagingPath("");
            return;
        }
        if (mainImg.status !== Image.Ready) return;
        if (layer.useAmbient && bgImg.status === Image.Loading) return;
        transitionArmed = false;
        slot0Source.scheduleUpdate();
        slot1Source.scheduleUpdate();
        rippleAnim.restart();
    }

    // Handles asynchronous load completion for the staging wallpaper slot.
    function _handleSlotStatus(slotIndex, status, sourceUrl) {
        if (slotIndex === activeSlot) {
            if (status === Image.Error) {
                console.log("Wallpaper.qml: failed to load", sourceUrl);
            }
            return;
        }
        _tryStartRipple(slotIndex);
    }

    // Helper: decides whether an image's natural aspect differs enough from the screen to need Smart ambient framing.
    function needsAmbientFraming(imgW, imgH) {
        if (wallpaperWindow.fitMode !== "smart") return false;
        if (imgW <= 0 || imgH <= 0 || wallpaperWindow.screenAspect <= 0) return false;
        const imgAspect = imgW / imgH;
        const ratio = Math.max(imgAspect / wallpaperWindow.screenAspect, wallpaperWindow.screenAspect / imgAspect);
        return ratio > 1.15;
    }

    // Slot 0 composite sampled by slot0Source during ripple transitions.
    Item {
        id: slot0Layer
        anchors.fill: parent
        visible: !wallpaperWindow.isAnimatedMedia && (wallpaperWindow.activeSlot === 0 || rippleAnim.running)

        Rectangle {
            anchors.fill: parent
            color: "black"
        }

        property int imgNatW: 0
        property int imgNatH: 0
        readonly property bool useAmbient: wallpaperWindow.needsAmbientFraming(imgNatW, imgNatH)
        readonly property int resolvedFill: {
            if (wallpaperWindow.fitMode === "stretch") return Image.Stretch;
            if (wallpaperWindow.fitMode === "fit" || useAmbient) return Image.PreserveAspectFit;
            return Image.PreserveAspectCrop;
        }

        // Blurred ambient backdrop for Smart mode on mismatched aspects.
        Image {
            id: slot0Bg
            anchors.fill: parent
            visible: slot0Layer.useAmbient
            source: slot0Layer.useAmbient ? wallpaperWindow._toFileUrl(wallpaperWindow.slot0Path) : ""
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
            onStatusChanged: wallpaperWindow._tryStartRipple(0)
        }

        Image {
            id: slot0Image
            anchors.fill: parent
            source: wallpaperWindow._toFileUrl(wallpaperWindow.slot0Path)
            fillMode: slot0Layer.resolvedFill
            asynchronous: true
            cache: false
            smooth: true
            mipmap: true
            onStatusChanged: {
                if (status === Image.Ready && sourceSize.width > 0 && sourceSize.height > 0) {
                    slot0Layer.imgNatW = sourceSize.width;
                    slot0Layer.imgNatH = sourceSize.height;
                }
                wallpaperWindow._handleSlotStatus(0, status, source);
            }
        }
    }

    // Slot 1 composite sampled by slot1Source during ripple transitions.
    Item {
        id: slot1Layer
        anchors.fill: parent
        visible: !wallpaperWindow.isAnimatedMedia && (wallpaperWindow.activeSlot === 1 || rippleAnim.running)

        Rectangle {
            anchors.fill: parent
            color: "black"
        }

        property int imgNatW: 0
        property int imgNatH: 0
        readonly property bool useAmbient: wallpaperWindow.needsAmbientFraming(imgNatW, imgNatH)
        readonly property int resolvedFill: {
            if (wallpaperWindow.fitMode === "stretch") return Image.Stretch;
            if (wallpaperWindow.fitMode === "fit" || useAmbient) return Image.PreserveAspectFit;
            return Image.PreserveAspectCrop;
        }

        Image {
            id: slot1Bg
            anchors.fill: parent
            visible: slot1Layer.useAmbient
            source: slot1Layer.useAmbient ? wallpaperWindow._toFileUrl(wallpaperWindow.slot1Path) : ""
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
            onStatusChanged: wallpaperWindow._tryStartRipple(1)
        }

        Image {
            id: slot1Image
            anchors.fill: parent
            source: wallpaperWindow._toFileUrl(wallpaperWindow.slot1Path)
            fillMode: slot1Layer.resolvedFill
            asynchronous: true
            cache: false
            smooth: true
            mipmap: true
            onStatusChanged: {
                if (status === Image.Ready && sourceSize.width > 0 && sourceSize.height > 0) {
                    slot1Layer.imgNatW = sourceSize.width;
                    slot1Layer.imgNatH = sourceSize.height;
                }
                wallpaperWindow._handleSlotStatus(1, status, source);
            }
        }
    }

    // Animated GIF wallpaper renderer supporting Cover/Smart/Fit/Stretch.
    Item {
        id: gifContainer
        anchors.fill: parent
        visible: wallpaperWindow.isGif

        readonly property bool useAmbient: wallpaperWindow.needsAmbientFraming(
            gifWallpaper.sourceSize.width, gifWallpaper.sourceSize.height
        )
        readonly property int resolvedFill: {
            if (wallpaperWindow.fitMode === "stretch") return Image.Stretch;
            if (wallpaperWindow.fitMode === "fit" || useAmbient) return Image.PreserveAspectFit;
            return Image.PreserveAspectCrop;
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
        }

        Image {
            anchors.fill: parent
            visible: gifContainer.visible && gifContainer.useAmbient
            source: visible ? wallpaperWindow._toFileUrl(wallpaperWindow.currentPath) : ""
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
        }

        AnimatedImage {
            id: gifWallpaper
            anchors.fill: parent
            source: gifContainer.visible ? wallpaperWindow._toFileUrl(wallpaperWindow.currentPath) : ""
            fillMode: gifContainer.resolvedFill
            asynchronous: true
            cache: false
            playing: gifContainer.visible && !root.anyScreenFullscreen
        }
    }

    // Looping hardware-accelerated video wallpaper with Smart ambient support.
    Loader {
        id: videoWallpaperLoader
        anchors.fill: parent
        active: wallpaperWindow.isVideo
        sourceComponent: Component {
            Item {
                id: vidContainer
                anchors.fill: parent

                readonly property bool useAmbient: wallpaperWindow.needsAmbientFraming(
                    vidOut.sourceRect.width, vidOut.sourceRect.height
                )
                readonly property int resolvedFill: {
                    if (wallpaperWindow.fitMode === "stretch") return VideoOutput.Stretch;
                    if (wallpaperWindow.fitMode === "fit" || useAmbient) return VideoOutput.PreserveAspectFit;
                    return VideoOutput.PreserveAspectCrop;
                }

                Rectangle {
                    anchors.fill: parent
                    color: "black"
                }

                ShaderEffectSource {
                    id: vidAmbientBg
                    anchors.fill: parent
                    visible: vidContainer.useAmbient
                    sourceItem: vidOut
                    sourceRect: (vidOut.contentRect.width > 0 && vidOut.contentRect.height > 0)
                        ? vidOut.contentRect : Qt.rect(0, 0, 1, 1)
                    live: visible && !root.anyScreenFullscreen
                    smooth: true
                    textureSize: Qt.size(480, 270)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 48
                        brightness: -0.22
                        saturation: 0.15
                    }
                }

                VideoOutput {
                    id: vidOut
                    anchors.fill: parent
                    fillMode: vidContainer.resolvedFill
                }

                MediaPlayer {
                    id: vidPlayer
                    source: wallpaperWindow._toFileUrl(wallpaperWindow.currentPath)
                    loops: MediaPlayer.Infinite
                    videoOutput: vidOut
                    audioOutput: AudioOutput { muted: true }
                    Component.onCompleted: if (!root.anyScreenFullscreen) play()
                }

                Connections {
                    target: root
                    function onAnyScreenFullscreenChanged() {
                        if (root.anyScreenFullscreen) vidPlayer.pause();
                        else vidPlayer.play();
                    }
                }
            }
        }
    }

    // Offscreen texture providers exposing fitted slots to rippleEffect.
    ShaderEffectSource {
        id: slot0Source
        sourceItem: slot0Layer
        live: rippleAnim.running && wallpaperWindow.slot0Path !== ""
        hideSource: rippleAnim.running
        smooth: true
        textureSize: Qt.size(Math.max(1, wallpaperWindow.width), Math.max(1, wallpaperWindow.height))
    }

    ShaderEffectSource {
        id: slot1Source
        sourceItem: slot1Layer
        live: rippleAnim.running && wallpaperWindow.slot1Path !== ""
        hideSource: rippleAnim.running
        smooth: true
        textureSize: Qt.size(Math.max(1, wallpaperWindow.width), Math.max(1, wallpaperWindow.height))
    }

    // Active ripple shader pass sampling both fitted slot texture providers.
    ShaderEffect {
        id: rippleEffect
        anchors.fill: parent
        visible: !wallpaperWindow.isAnimatedMedia && rippleAnim.running
        property var source1: wallpaperWindow.activeSlot === 0 ? slot0Source : slot1Source
        property var source2: wallpaperWindow.activeSlot === 0 ? slot1Source : slot0Source
        property real uProgress: 1.1
        property vector2d uOrigin: wallpaperWindow.rippleOrigin
        property real uFrequency: wallpaperWindow.rippleFrequency
        property real uRingWidth: wallpaperWindow.rippleRingWidth
        property real uDecay: wallpaperWindow.rippleDecay
        property real uAmplitude: wallpaperWindow.rippleAmplitude
        property real uAspect: width / Math.max(height, 1)
        fragmentShader: Qt.resolvedUrl("shaders/ripple.frag.qsb")
    }

    NumberAnimation {
        id: rippleAnim
        target: rippleEffect
        property: "uProgress"
        from: 0.0
        to: 1.1
        duration: wallpaperWindow.rippleDuration
        easing.type: Easing.OutCubic
        onFinished: {
            const oldSlot = wallpaperWindow.activeSlot;
            wallpaperWindow.activeSlot = 1 - oldSlot;
            if (oldSlot === 0) wallpaperWindow.slot0Path = "";
            else wallpaperWindow.slot1Path = "";
        }
    }

    // Media accent tint overlay synchronized with playback blend weight.
    Rectangle {
        anchors.fill: parent
        color: root.vibe ? root.vibe.accent : "transparent"
        opacity: root.vibe ? root.vibe.mediaBlendWeight * 0.35 : 0.0
        Behavior on opacity { NumberAnimation { duration: 2500; easing.type: Easing.OutQuad } }
    }
}
