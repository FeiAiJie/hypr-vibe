import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "controlpanel"

// Movable, non-blocking two-pane Control Center with staged Accept / Close (Discard).
PanelWindow {
    id: panelWindow

    visible: root.isHyprland && (panelWindow.panelOpen || panelOpacAnim.running)
    anchors { top: true; bottom: true; left: true; right: true }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-controlpanel"
    // OnDemand stays non-blocking; Exclusive activates only while inline search is active.
    WlrLayershell.keyboardFocus: !panelOpen ? WlrKeyboardFocus.None
        : (showingSearch ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    required property var modelData
    screen: modelData
    property real screenScale: 1.0

    color: "transparent"

    property bool panelOpen: false
    signal dismissRequested()

    // Active top-level section ("appdrawer", "appearance", "windowmanager", "timelocation")
    // and Appearance sub-tab ("appearance", "theme", "wallpaper", "display").
    property string activeSection: "appearance"
    property string appearanceTab: "appearance"

    // Inline full-tree fuzzy-search state embedded inside ControlPanel.
    property string searchQuery: ""
    property bool   searchMode: false
    readonly property bool showingSearch: searchMode || searchQuery.trim().length > 0

    function openSearch(prefix) {
        panelWindow.searchMode = true;
        panelWindow.searchQuery = prefix || "";
        Qt.callLater(() => { sidebarSearchInput.forceActiveFocus(); });
    }

    function clearSearch() {
        panelWindow.searchQuery = "";
        panelWindow.searchMode = false;
    }

    function focusSearchInput() {
        Qt.callLater(() => { sidebarSearchInput.forceActiveFocus(); });
    }

    readonly property bool multiDisplay: (root.normalScreens ? root.normalScreens.length : 1) > 1
    readonly property string togglesPath: Quickshell.env("HOME") + "/.cache/vibe_rgb_toggles.json"
    readonly property string overridePath: Quickshell.env("HOME") + "/.cache/vibe_manual_override"
    readonly property string gamescopeEnvPath: Quickshell.env("HOME") + "/.cache/display-gamescope.env"
    readonly property string sizeStatePath: Quickshell.env("HOME") + "/.cache/controlpanel_size.json"

    // ── Resizable window state (persisted to ~/.cache/controlpanel_size.json) ─
    readonly property int defaultBoxWidth: 820
    readonly property int defaultBoxHeight: 600
    property real customBoxWidth: 0
    property real customBoxHeight: 0
    readonly property int minBoxWidth: Math.round(660 / screenScale)
    readonly property int minBoxHeight: Math.round(480 / screenScale)
    readonly property int maxBoxWidth: Math.max(minBoxWidth, (panelWindow.width > 0 ? panelWindow.width : (panelWindow.screen ? panelWindow.screen.width : 1920)) - Math.round(24 / screenScale))
    readonly property int maxBoxHeight: Math.max(minBoxHeight, (panelWindow.height > 0 ? panelWindow.height : (panelWindow.screen ? panelWindow.screen.height : 1080)) - Math.round(24 / screenScale))

    property string notifStatusMessage: ""
    Timer {
        id: notifStatusTimer
        interval: 4000
        onTriggered: panelWindow.notifStatusMessage = ""
    }
    function showNotifStatus(msg) {
        panelWindow.notifStatusMessage = String(msg || "");
        notifStatusTimer.restart();
    }

    function saveBoxSize() {
        const w = Math.round(panelBox.width * panelWindow.screenScale);
        const h = Math.round(panelBox.height * panelWindow.screenScale);
        sizeStateFile.setText(JSON.stringify({ width: w, height: h }, null, 2));
    }

    function applyResize(dx, dy, edgeLeft, edgeRight, edgeTop, edgeBottom) {
        const sc = panelWindow.screenScale > 0 ? panelWindow.screenScale : 1.0;
        const oldW = panelBox.width;
        const oldH = panelBox.height;
        let newW = oldW;
        let newH = oldH;
        if (edgeRight) newW = oldW + dx;
        if (edgeLeft)  newW = oldW - dx;
        if (edgeBottom) newH = oldH + dy;
        if (edgeTop)    newH = oldH - dy;
        newW = Math.max(panelWindow.minBoxWidth, Math.min(panelWindow.maxBoxWidth, Math.round(newW)));
        newH = Math.max(panelWindow.minBoxHeight, Math.min(panelWindow.maxBoxHeight, Math.round(newH)));
        panelWindow._userDragged = true;
        if (edgeLeft) {
            panelBox.x = Math.max(0, Math.min(panelWindow.width - newW, panelBox.x + (oldW - newW)));
        } else if (panelBox.x + newW > panelWindow.width) {
            panelBox.x = Math.max(0, panelWindow.width - newW);
        }
        if (edgeTop) {
            panelBox.y = Math.max(0, Math.min(panelWindow.height - newH, panelBox.y + (oldH - newH)));
        } else if (panelBox.y + newH > panelWindow.height) {
            panelBox.y = Math.max(0, panelWindow.height - newH);
        }
        panelWindow.customBoxWidth = newW * sc;
        panelWindow.customBoxHeight = newH * sc;
    }

    // ── Staged draft state (committed on Accept, discarded on Close / X) ────
    property bool   _origSharpCorners: false
    property string _origBarPosition: "top"
    property string _origBarStyle: "hug"
    property string _origBarLayoutPreset: "noctalia"
    property string _origVisualizerMode: "wave"
    property string _origWallpaperFit: "cover"
    property var    _origBarEnabledMap: ({})
    property bool   _origAudioReactive: true
    property bool   _origAlbumArt: true
    property string _origVibeName: ""
    property bool   _origVibeAuto: true
    property string _origGamingMonitor: ""
    property bool   _origUse24Hour: true
    property string _origLocationName: ""
    property string _origLat: ""
    property string _origLon: ""
    property string _origTempUnit: "both"
    property string _origWindUnit: "kmh"
    property bool   _origShowFeelsLike: true
    property bool   _origShowHumidity: true
    property bool   _origShowWind: true
    property bool   _origShowUv: true
    property bool   _origShowSunTimes: true
    property string _origNickname: ""
    property string _origAvatarPath: ""
    property bool   _origMatugenEnabled: false
    property string _origMatugenScheme: "scheme-tonal-spot"
    property string _origMatugenMode: "dark"
    property string _origMatugenWallpaper: ""

    property bool   draftSharpCorners: false
    property string draftBarPosition: "top"
    property string draftBarStyle: "hug"
    property string draftBarLayoutPreset: "noctalia"
    property string draftVisualizerMode: "wave"
    property string draftWallpaperFit: "cover"
    property var    draftBarEnabledMap: ({})
    property bool   draftAudioReactive: true
    property bool   draftAlbumArt: true
    property string draftVibeName: ""
    property bool   draftVibeAuto: false
    property bool   _vibeTouched: false
    property string draftWallpaper: ""
    property var    draftDisplayChanges: ({})
    property string draftGamingMonitor: ""
    property bool   draftUse24Hour: true
    property string draftLocationName: ""
    property string draftLat: ""
    property string draftLon: ""
    property string draftTempUnit: "both"
    property string draftWindUnit: "kmh"
    property bool   draftShowFeelsLike: true
    property bool   draftShowHumidity: true
    property bool   draftShowWind: true
    property bool   draftShowUv: true
    property bool   draftShowSunTimes: true
    property string draftNickname: ""
    property string draftAvatarPath: ""
    property bool   draftMatugenEnabled: false
    property string draftMatugenScheme: "scheme-tonal-spot"
    property string draftMatugenMode: "dark"
    property string draftMatugenWallpaper: ""
    property bool   detectingDraftLoc: false

    readonly property bool _barEnabledDirty: JSON.stringify(draftBarEnabledMap || {}) !== JSON.stringify(_origBarEnabledMap || {})

    readonly property bool hasPendingChanges:
        draftSharpCorners !== _origSharpCorners ||
        draftBarPosition !== _origBarPosition ||
        draftBarStyle !== _origBarStyle ||
        draftBarLayoutPreset !== _origBarLayoutPreset ||
        draftVisualizerMode !== _origVisualizerMode ||
        draftWallpaperFit !== _origWallpaperFit ||
        _barEnabledDirty ||
        draftAudioReactive !== _origAudioReactive ||
        draftAlbumArt !== _origAlbumArt ||
        _vibeTouched ||
        draftWallpaper !== "" ||
        Object.keys(draftDisplayChanges || {}).length > 0 ||
        draftGamingMonitor !== _origGamingMonitor ||
        draftUse24Hour !== _origUse24Hour ||
        draftLocationName !== _origLocationName ||
        draftLat !== _origLat ||
        draftLon !== _origLon ||
        draftTempUnit !== _origTempUnit ||
        draftWindUnit !== _origWindUnit ||
        draftShowFeelsLike !== _origShowFeelsLike ||
        draftShowHumidity !== _origShowHumidity ||
        draftShowWind !== _origShowWind ||
        draftShowUv !== _origShowUv ||
        draftShowSunTimes !== _origShowSunTimes ||
        draftNickname !== _origNickname ||
        draftAvatarPath !== _origAvatarPath ||
        draftMatugenEnabled !== _origMatugenEnabled ||
        draftMatugenScheme !== _origMatugenScheme ||
        draftMatugenMode !== _origMatugenMode ||
        draftMatugenWallpaper !== _origMatugenWallpaper

    function stageBarEnabled(monName, enabled) {
        if (!monName) return;
        const copy = Object.assign({}, panelWindow.draftBarEnabledMap || {});
        copy[monName] = !!enabled;
        panelWindow.draftBarEnabledMap = copy;
    }

    function isDraftBarEnabled(monName) {
        if (!monName) return true;
        if (panelWindow.draftBarEnabledMap && panelWindow.draftBarEnabledMap[monName] !== undefined) {
            return !!panelWindow.draftBarEnabledMap[monName];
        }
        return root.barLayout ? root.barLayout.isBarEnabledFor(monName) : true;
    }

    function stageVibe(name, isAuto) {
        panelWindow._vibeTouched = true;
        panelWindow.draftVibeAuto = !!isAuto;
        panelWindow.draftVibeName = isAuto ? "" : String(name || "");
    }

    function stageDisplayChange(monName, key, value) {
        if (!monName) return;
        const copy = Object.assign({}, panelWindow.draftDisplayChanges || {});
        const entry = Object.assign({}, copy[monName] || {});
        entry[key] = value;
        copy[monName] = entry;
        panelWindow.draftDisplayChanges = copy;
    }

    function autoDetectDraftLocation() {
        if (panelWindow.detectingDraftLoc) return;
        panelWindow.detectingDraftLoc = true;
        draftLocDetectProc.running = false;
        draftLocDetectProc.running = true;
    }

    function snapshotDraft() {
        panelWindow._origSharpCorners = !!root.sharpCorners;
        panelWindow.draftSharpCorners = panelWindow._origSharpCorners;

        panelWindow._origBarPosition = (root.barLayout && panelWindow.screen)
            ? root.barLayout.positionFor(panelWindow.screen.name) : "top";
        panelWindow.draftBarPosition = panelWindow._origBarPosition;

        panelWindow._origBarStyle = root.barLayout ? (root.barLayout.barStyle || "hug") : "hug";
        panelWindow.draftBarStyle = panelWindow._origBarStyle;

        panelWindow._origBarLayoutPreset = root.barLayout ? (root.barLayout.layoutPreset || "noctalia") : "noctalia";
        panelWindow.draftBarLayoutPreset = panelWindow._origBarLayoutPreset;

        panelWindow._origVisualizerMode = root.barLayout ? (root.barLayout.visualizerMode || "wave") : "wave";
        panelWindow.draftVisualizerMode = panelWindow._origVisualizerMode;

        panelWindow._origWallpaperFit = root.barLayout ? (root.barLayout.wallpaperFit || "cover") : "cover";
        panelWindow.draftWallpaperFit = panelWindow._origWallpaperFit;

        const barEnMap = {};
        const scrList = root.normalScreens || [];
        for (let si = 0; si < scrList.length; si++) {
            const sn = scrList[si].name;
            barEnMap[sn] = root.barLayout ? root.barLayout.isBarEnabledFor(sn) : true;
        }
        panelWindow._origBarEnabledMap = barEnMap;
        panelWindow.draftBarEnabledMap = Object.assign({}, barEnMap);

        panelWindow._origVibeName = root.vibe ? (root.vibe.state || "") : "";
        panelWindow.draftVibeName = panelWindow._origVibeName;
        panelWindow.draftVibeAuto = false;
        panelWindow._vibeTouched = false;
        panelWindow.draftWallpaper = "";
        panelWindow.draftDisplayChanges = ({});

        const fallbackMon = root.mainScreenName || ((root.normalScreens && root.normalScreens.length > 0) ? root.normalScreens[0].name : "");
        if (panelWindow._origGamingMonitor === "") panelWindow._origGamingMonitor = fallbackMon;
        panelWindow.draftGamingMonitor = panelWindow._origGamingMonitor;

        panelWindow._origUse24Hour = root.timeSettings ? root.timeSettings.use24Hour : true;
        panelWindow.draftUse24Hour = panelWindow._origUse24Hour;

        panelWindow._origLocationName = root.timeSettings ? (root.timeSettings.locationName || "") : "";
        panelWindow._origLat = root.timeSettings ? (root.timeSettings.lat || "") : "";
        panelWindow._origLon = root.timeSettings ? (root.timeSettings.lon || "") : "";
        panelWindow.draftLocationName = panelWindow._origLocationName;
        panelWindow.draftLat = panelWindow._origLat;
        panelWindow.draftLon = panelWindow._origLon;

        panelWindow._origTempUnit = root.timeSettings ? (root.timeSettings.tempUnit || "both") : "both";
        panelWindow._origWindUnit = root.timeSettings ? (root.timeSettings.windUnit || "kmh") : "kmh";
        panelWindow._origShowFeelsLike = root.timeSettings ? root.timeSettings.showFeelsLike : true;
        panelWindow._origShowHumidity = root.timeSettings ? root.timeSettings.showHumidity : true;
        panelWindow._origShowWind = root.timeSettings ? root.timeSettings.showWind : true;
        panelWindow._origShowUv = root.timeSettings ? root.timeSettings.showUv : true;
        panelWindow._origShowSunTimes = root.timeSettings ? root.timeSettings.showSunTimes : true;
        panelWindow.draftTempUnit = panelWindow._origTempUnit;
        panelWindow.draftWindUnit = panelWindow._origWindUnit;
        panelWindow.draftShowFeelsLike = panelWindow._origShowFeelsLike;
        panelWindow.draftShowHumidity = panelWindow._origShowHumidity;
        panelWindow.draftShowWind = panelWindow._origShowWind;
        panelWindow.draftShowUv = panelWindow._origShowUv;
        panelWindow.draftShowSunTimes = panelWindow._origShowSunTimes;

        panelWindow._origNickname = root.profile ? (root.profile.nickname || "") : "";
        panelWindow._origAvatarPath = root.profile ? (root.profile.effectiveAvatarPath || "") : "";
        panelWindow.draftNickname = panelWindow._origNickname;
        panelWindow.draftAvatarPath = panelWindow._origAvatarPath;

        panelWindow._origMatugenEnabled = root.vibe ? !!root.vibe.matugenActive : false;
        panelWindow._origMatugenScheme = root.vibe ? (root.vibe.matugenScheme || "scheme-tonal-spot") : "scheme-tonal-spot";
        panelWindow._origMatugenMode = root.vibe ? (root.vibe.matugenMode || "dark") : "dark";
        panelWindow._origMatugenWallpaper = root.vibe ? (root.vibe.matugenWallpaper || "") : "";
        panelWindow.draftMatugenEnabled = panelWindow._origMatugenEnabled;
        panelWindow.draftMatugenScheme = panelWindow._origMatugenScheme;
        panelWindow.draftMatugenMode = panelWindow._origMatugenMode;
        panelWindow.draftMatugenWallpaper = panelWindow._origMatugenWallpaper;

        rgbTogglesFile.reload();
        gamescopeEnvFile.reload();
        overrideCheckProc.running = false;
        overrideCheckProc.running = true;
    }

    property bool _userDragged: false

    function centerWindow() {
        const sw = panelWindow.width > 0 ? panelWindow.width : (panelWindow.screen ? panelWindow.screen.width : 1920);
        const sh = panelWindow.height > 0 ? panelWindow.height : (panelWindow.screen ? panelWindow.screen.height : 1080);
        panelBox.x = Math.max(0, Math.round((sw - panelBox.width) / 2));
        panelBox.y = Math.max(0, Math.round((sh - panelBox.height) / 2));
    }

    onWidthChanged: if (panelOpen && !_userDragged) centerWindow()
    onHeightChanged: if (panelOpen && !_userDragged) centerWindow()

    function acceptAndClose() {
        // 1. Corners
        if (panelWindow.draftSharpCorners !== panelWindow._origSharpCorners) {
            root.sharpCorners = panelWindow.draftSharpCorners;
        }
        // 2. Bar position, style, layout preset, visualizer mode & per-monitor visibility
        if (panelWindow.draftBarPosition !== panelWindow._origBarPosition && root.barLayout && panelWindow.screen) {
            root.barLayout.setPositionFor(panelWindow.screen.name, panelWindow.draftBarPosition);
        }
        if (panelWindow.draftBarStyle !== panelWindow._origBarStyle && root.barLayout) {
            root.barLayout.setBarStyle(panelWindow.draftBarStyle);
        }
        if (panelWindow.draftBarLayoutPreset !== panelWindow._origBarLayoutPreset && root.barLayout) {
            root.barLayout.applyLayoutPreset(panelWindow.draftBarLayoutPreset);
        }
        if (panelWindow.draftVisualizerMode !== panelWindow._origVisualizerMode && root.barLayout) {
            root.barLayout.setVisualizerMode(panelWindow.draftVisualizerMode);
        }
        if (panelWindow.draftWallpaperFit !== panelWindow._origWallpaperFit && root.barLayout) {
            root.barLayout.setWallpaperFit(panelWindow.draftWallpaperFit);
        }
        if (panelWindow._barEnabledDirty && root.barLayout) {
            const mKeys = Object.keys(panelWindow.draftBarEnabledMap || {});
            for (let mi = 0; mi < mKeys.length; mi++) {
                const mk = mKeys[mi];
                if (panelWindow.draftBarEnabledMap[mk] !== panelWindow._origBarEnabledMap[mk]) {
                    root.barLayout.setBarEnabledFor(mk, !!panelWindow.draftBarEnabledMap[mk]);
                }
            }
        }
        // 3. RGB toggles
        if (panelWindow.draftAudioReactive !== panelWindow._origAudioReactive ||
            panelWindow.draftAlbumArt !== panelWindow._origAlbumArt) {
            const json = JSON.stringify({
                audioReactive: panelWindow.draftAudioReactive,
                albumArt: panelWindow.draftAlbumArt
            }, null, 4);
            rgbTogglesFile.setText(json);
            if (panelWindow.draftAlbumArt !== panelWindow._origAlbumArt) {
                mediaServiceCtl.running = false;
                mediaServiceCtl.command = ["systemctl", "--user", panelWindow.draftAlbumArt ? "start" : "stop", "vibe-media.service"];
                mediaServiceCtl.running = true;
            }
        }
        // 4. Vibe theme override / auto
        if (panelWindow._vibeTouched) {
            if (panelWindow.draftVibeAuto) {
                overrideRemoveProc.running = false;
                overrideRemoveProc.running = true;
            } else if (panelWindow.draftVibeName !== "") {
                overrideFile.setText(panelWindow.draftVibeName);
            }
        }
        // 5. Wallpaper selection (also extracts per-workspace Matugen colors when Material mode is active)
        if (panelWindow.draftWallpaper !== "") {
            const monName = panelWindow.screen ? panelWindow.screen.name : "";
            const wsId = (root.ws && monName && root.ws.byScreen[monName] !== undefined)
                ? String(root.ws.byScreen[monName]) : "";
            wallpaperApplyProc.running = false;
            wallpaperApplyProc.command = ["bash", "-c",
                "ws=\"$3\"; [ -n \"$ws\" ] || ws=$(hyprctl -j monitors | jq -r --arg name \"$1\" '.[] | select(.name==$name) | .activeWorkspace.id'); " +
                "tmp=\"$HOME/.cache/vibe_state.json.tmp.$$\"; " +
                "if [ -n \"$ws\" ] && jq --arg ws \"$ws\" --arg p \"$2\" '.wallpapers[$ws]=$p' \"$HOME/.cache/vibe_state.json\" > \"$tmp\"; then " +
                "  mv \"$tmp\" \"$HOME/.cache/vibe_state.json\"; else rm -f \"$tmp\"; fi; " +
                "if [ \"$4\" = \"1\" ] && [ -n \"$ws\" ]; then " +
                "  \"$HOME/.local/bin/matugen-theme\" apply \"$2\" --workspace \"$ws\" --scheme \"$5\" --mode \"$6\" >/dev/null 2>&1 || true; " +
                "fi",
                "_", monName, panelWindow.draftWallpaper, wsId,
                panelWindow.draftMatugenEnabled ? "1" : "0",
                panelWindow.draftMatugenScheme || "scheme-tonal-spot",
                panelWindow.draftMatugenMode || "dark"];
            wallpaperApplyProc.running = true;
        }
        // 6. Display scale / rotation changes
        const monNames = Object.keys(panelWindow.draftDisplayChanges || {});
        if (monNames.length > 0) {
            const exprs = [];
            for (let i = 0; i < monNames.length; i++) {
                const rawName = monNames[i];
                const safeName = String(rawName).replace(/[^A-Za-z0-9._-]/g, "");
                const ch = panelWindow.draftDisplayChanges[rawName];
                if (!safeName || !ch) continue;
                if (ch.scale !== undefined && isFinite(Number(ch.scale)) && Number(ch.scale) > 0) {
                    exprs.push("hl.monitor({output=\"" + safeName + "\", scale=" + Number(ch.scale) + "})");
                }
                if (ch.transform !== undefined) {
                    const tr = parseInt(ch.transform, 10);
                    if (!isNaN(tr) && tr >= 0 && tr <= 7) {
                        exprs.push("hl.monitor({output=\"" + safeName + "\", transform=" + tr + "})");
                    }
                }
            }
            if (exprs.length > 0) {
                displayApplyProc.running = false;
                displayApplyProc.command = ["hyprctl", "eval", exprs.join("; ")];
                displayApplyProc.running = true;
            }
        }
        // 6b. Gaming Monitor designation (Gamescope env + XWayland primary + Workspace 1)
        if (panelWindow.draftGamingMonitor !== "" && panelWindow.draftGamingMonitor !== panelWindow._origGamingMonitor) {
            const safeMon = String(panelWindow.draftGamingMonitor).replace(/[^A-Za-z0-9._-]/g, "");
            if (safeMon !== "") {
                panelWindow._origGamingMonitor = safeMon;
                gamingMonitorApplyProc.running = false;
                gamingMonitorApplyProc.command = [
                    "bash", "-c",
                    "mon=\"$1\"; envf=\"$HOME/.cache/display-gamescope.env\"; tmp=\"$envf.tmp.$$\"; " +
                    "mkdir -p \"$HOME/.cache\" && printf 'OUTPUT_CONNECTOR=%s,*\\n' \"$mon\" > \"$tmp\" && mv \"$tmp\" \"$envf\"; " +
                    "command -v xrandr >/dev/null 2>&1 && xrandr --output \"$mon\" --primary 2>/dev/null || true; " +
                    "hyprctl dispatch moveworkspacetomonitor 1 \"$mon\" >/dev/null 2>&1 || true",
                    "_", safeMon
                ];
                gamingMonitorApplyProc.running = true;
            }
        }
        // 7. Time format (12h/24h synced with Echo Show)
        if (root.timeSettings && panelWindow.draftUse24Hour !== panelWindow._origUse24Hour) {
            root.timeSettings.setUse24Hour(panelWindow.draftUse24Hour);
        }
        // 8. Weather & Location coordinates
        if (root.timeSettings && (
            panelWindow.draftLocationName !== panelWindow._origLocationName ||
            panelWindow.draftLat !== panelWindow._origLat ||
            panelWindow.draftLon !== panelWindow._origLon
        )) {
            root.timeSettings.saveLocation(panelWindow.draftLocationName, panelWindow.draftLat, panelWindow.draftLon);
        }
        // 9. Weather display preferences (units & visible items)
        if (root.timeSettings && (
            panelWindow.draftTempUnit !== panelWindow._origTempUnit ||
            panelWindow.draftWindUnit !== panelWindow._origWindUnit ||
            panelWindow.draftShowFeelsLike !== panelWindow._origShowFeelsLike ||
            panelWindow.draftShowHumidity !== panelWindow._origShowHumidity ||
            panelWindow.draftShowWind !== panelWindow._origShowWind ||
            panelWindow.draftShowUv !== panelWindow._origShowUv ||
            panelWindow.draftShowSunTimes !== panelWindow._origShowSunTimes
        )) {
            root.timeSettings.saveWeatherDisplayPrefs({
                tempUnit: panelWindow.draftTempUnit,
                windUnit: panelWindow.draftWindUnit,
                showFeelsLike: panelWindow.draftShowFeelsLike,
                showHumidity: panelWindow.draftShowHumidity,
                showWind: panelWindow.draftShowWind,
                showUv: panelWindow.draftShowUv,
                showSunTimes: panelWindow.draftShowSunTimes
            });
        }

        // 10. User profile (nickname & avatar)
        if (root.profile && (
            panelWindow.draftNickname !== panelWindow._origNickname ||
            panelWindow.draftAvatarPath !== panelWindow._origAvatarPath
        )) {
            root.profile.saveProfile(panelWindow.draftNickname, panelWindow.draftAvatarPath);
        }
        // 11. Matugen (Material 3) theme engine toggle / generation (suppresses Vibe while enabled)
        if (panelWindow.draftMatugenEnabled !== panelWindow._origMatugenEnabled ||
            (panelWindow.draftMatugenEnabled && (
                panelWindow.draftMatugenScheme !== panelWindow._origMatugenScheme ||
                panelWindow.draftMatugenMode !== panelWindow._origMatugenMode ||
                panelWindow.draftMatugenWallpaper !== panelWindow._origMatugenWallpaper
            ))) {
            matugenApplyProc.running = false;
            const bin = Quickshell.env("HOME") + "/.local/bin/matugen-theme";
            if (panelWindow.draftMatugenEnabled) {
                const cmd = [bin, "apply"];
                if (panelWindow.draftMatugenWallpaper !== "") cmd.push(panelWindow.draftMatugenWallpaper);
                cmd.push("--scheme", panelWindow.draftMatugenScheme || "scheme-tonal-spot");
                cmd.push("--mode", panelWindow.draftMatugenMode || "dark");
                matugenApplyProc.command = cmd;
            } else {
                matugenApplyProc.command = [bin, "disable"];
            }
            matugenApplyProc.running = true;
        }

        panelWindow._vibeTouched = false;
        panelWindow.panelOpen = false;
    }

    function discardAndClose() {
        if (panelWindow._vibeTouched && panelWindow._origVibeName !== "" && appearanceLoader.item) {
            appearanceLoader.item.revertThemePreview(panelWindow._origVibeName);
        }
        panelWindow._vibeTouched = false;
        panelWindow.panelOpen = false;
    }

    function closeWithoutRevert() {
        panelWindow.panelOpen = false;
    }

    function closeAndReset() {
        panelWindow.discardAndClose();
    }

    // Legacy compatibility helpers
    function pushMenu(id) {
        if (id === "profile" || id === "appdrawer" || id === "spaces" || id === "usage" || id === "audio" ||
            id === "connections" || id === "notifications" || id === "clipboard" || id === "ime" || id === "weather" ||
            id === "windowmanager" || id === "timelocation" || id === "power") {
            panelWindow.activeSection = id;
        } else {
            panelWindow.activeSection = "appearance";
            panelWindow.appearanceTab = id;
        }
    }
    function popMenu() {
        panelWindow.appearanceTab = "appearance";
    }

    // Supporting FileViews & Processes for draft persistence
    FileView {
        id: rgbTogglesFile
        path: panelWindow.togglesPath
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onLoaded: {
            const raw = (rgbTogglesFile.text() || "").trim();
            if (!raw) return;
            try {
                const parsed = JSON.parse(raw);
                if (typeof parsed.audioReactive === "boolean") {
                    panelWindow._origAudioReactive = parsed.audioReactive;
                    panelWindow.draftAudioReactive = parsed.audioReactive;
                }
                if (typeof parsed.albumArt === "boolean") {
                    panelWindow._origAlbumArt = parsed.albumArt;
                    panelWindow.draftAlbumArt = parsed.albumArt;
                }
            } catch (e) {}
        }
    }
    FileView {
        id: overrideFile
        path: panelWindow.overridePath
        atomicWrites: true
        preload: false
        printErrors: false
    }
    Process {
        id: overrideCheckProc
        command: ["test", "-f", panelWindow.overridePath]
        onExited: (code) => {
            const isAuto = (code !== 0);
            panelWindow._origVibeAuto = isAuto;
            if (!panelWindow._vibeTouched) panelWindow.draftVibeAuto = isAuto;
        }
    }
    FileView {
        id: gamescopeEnvFile
        path: panelWindow.gamescopeEnvPath
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onLoaded: {
            const raw = (gamescopeEnvFile.text() || "").trim();
            const m = raw.match(/OUTPUT_CONNECTOR=([^,\s]+)/);
            const detected = m ? m[1] : (root.mainScreenName || "");
            if (detected !== "") {
                const untouched = (panelWindow.draftGamingMonitor === panelWindow._origGamingMonitor || panelWindow.draftGamingMonitor === "");
                panelWindow._origGamingMonitor = detected;
                if (untouched) panelWindow.draftGamingMonitor = detected;
            }
        }
    }
    FileView {
        id: sizeStateFile
        path: panelWindow.sizeStatePath
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(sizeStateFile.text() || "{}");
                if (parsed && typeof parsed.width === "number" && parsed.width >= 660 && parsed.width <= 3200) {
                    panelWindow.customBoxWidth = parsed.width;
                }
                if (parsed && typeof parsed.height === "number" && parsed.height >= 480 && parsed.height <= 2000) {
                    panelWindow.customBoxHeight = parsed.height;
                }
            } catch (e) {}
        }
    }
    Process { id: overrideRemoveProc; command: ["rm", "-f", panelWindow.overridePath] }
    Process { id: mediaServiceCtl }
    Process { id: wallpaperApplyProc; command: [] }
    Process { id: displayApplyProc; command: [] }
    Process { id: gamingMonitorApplyProc; command: [] }
    Process { id: matugenApplyProc; command: [] }
    Process {
        id: draftLocDetectProc
        command: [
            "python3", "-c",
            "import json, urllib.request\n" +
            "req = urllib.request.Request('https://ipinfo.io/json', headers={'User-Agent': 'Quickshell-Vibe/1.0'})\n" +
            "with urllib.request.urlopen(req, timeout=8) as r:\n" +
            "    d = json.loads(r.read().decode('utf-8'))\n" +
            "loc = (d.get('loc') or '').split(',')\n" +
            "if len(loc) == 2:\n" +
            "    parts = [d.get('city', ''), d.get('region', '')]\n" +
            "    print(json.dumps({'name': ', '.join([p for p in parts if p]), 'lat': loc[0], 'lon': loc[1]}))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                panelWindow.detectingDraftLoc = false;
                try {
                    const d = JSON.parse(text.trim());
                    if (d && d.lat && d.lon) {
                        panelWindow.draftLocationName = d.name || "";
                        panelWindow.draftLat = Number(d.lat).toFixed(4);
                        panelWindow.draftLon = Number(d.lon).toFixed(4);
                    }
                } catch (e) {}
            }
        }
        onExited: (code) => { if (code !== 0) panelWindow.detectingDraftLoc = false; }
    }

    readonly property var sections: [
        { id: "appdrawer", label: "App Drawer", subtitle: "Search & launch applications", icon: "apps" },
        { id: "spaces", label: "Workspaces", subtitle: "Switch workspaces across displays", icon: "workspaces" },
        { id: "usage", label: "Usage", subtitle: "CPU, memory, GPU, disk & processes", icon: "monitoring" },
        {
            id: "appearance",
            label: "Appearance",
            subtitle: "Style, bar, visualizer, themes & displays",
            icon: "palette"
        },
        { id: "audio", label: "Audio", subtitle: "Volume, devices, EQ & lockscreen audio", icon: "volume_up" },
        { id: "connections", label: "Connections", subtitle: "Wi-Fi, Ethernet, Bluetooth & VPN", icon: "wifi" },
        { id: "notifications", label: "Notifications", subtitle: "History, filters & Do Not Disturb", icon: "notifications" },
        { id: "clipboard", label: "Clipboard", subtitle: "Search & paste cliphist history", icon: "content_paste" },
        { id: "ime", label: "Language (IME)", subtitle: "Switch English, Japanese & Chinese input", icon: "translate" },
        { id: "weather", label: "Weather", subtitle: "Current conditions & hourly forecast", icon: "partly_cloudy_day" },
        { id: "windowmanager", label: "Windows", subtitle: "Running windows & kill actions", icon: "grid_view" },
        { id: "calendar", label: "Calendar", subtitle: "Monthly calendar, week numbers & date details", icon: "calendar_month" },
        { id: "timelocation", label: "Time & Location", subtitle: "Clock, weather units & coords", icon: "schedule" },
        { id: "keybinds", label: "Keybinds", subtitle: "Live system keybind cheatsheet", icon: "keyboard" },
        { id: "power", label: "Power", subtitle: "Power profile, session & displays", icon: "power_settings_new" }
    ]

    readonly property var appearanceTabs: [
        { id: "appearance", label: "Style" },
        { id: "theme", label: "Theme" },
        { id: "wallpaper", label: panelWindow.multiDisplay ? "Wallpapers" : "Wallpaper" },
        { id: "display", label: panelWindow.multiDisplay ? "Displays" : "Display" }
    ]

    readonly property var currentSectionMeta: {
        if (showingSearch) {
            return { id: "search", label: "Command Search", subtitle: "Fuzzy-search settings, themes, actions, workspaces & apps", icon: "search" };
        }
        if (activeSection === "profile") {
            return { id: "profile", label: "Profile & System", subtitle: "Nickname, profile icon & system info", icon: "account_circle" };
        }
        for (let i = 0; i < sections.length; i++) {
            if (sections[i].id === activeSection) return sections[i];
        }
        return sections[0];
    }

    // Input mask strictly scoped to panelBox only: zero clicks or keystrokes outside are ever swallowed!
    Item { id: emptyMask; visible: false; width: 0; height: 0 }
    mask: Region { item: panelWindow.panelOpen ? panelBox : emptyMask }
    focusable: panelOpen

    onDismissRequested: panelWindow.discardAndClose()

    // Movable, resizable, center-spawning two-pane Control Center card (no background dim/blur)
    Rectangle {
        id: panelBox
        visible: panelWindow.panelOpen || panelOpacAnim.running
        width: Math.max(panelWindow.minBoxWidth, Math.min(panelWindow.maxBoxWidth, Math.round((panelWindow.customBoxWidth > 0 ? panelWindow.customBoxWidth : panelWindow.defaultBoxWidth) / screenScale)))
        height: Math.max(panelWindow.minBoxHeight, Math.min(panelWindow.maxBoxHeight, Math.round((panelWindow.customBoxHeight > 0 ? panelWindow.customBoxHeight : panelWindow.defaultBoxHeight) / screenScale)))
        x: Math.max(0, Math.round((panelWindow.width - width) / 2))
        y: Math.max(0, Math.round((panelWindow.height - height) / 2))
        color: root.vibe ? root.vibe.surfaceMenu : Qt.rgba(0.10, 0.11, 0.16, 0.96)
        radius: root.sharpCorners ? 0 : Math.round(16 / screenScale)
        border.width: 1
        border.color: root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.14)
        scale: 0.95
        opacity: 0
        clip: true

        GlassSheen {
            highlight: root.vibe ? root.vibe.sheenHighlight : Qt.rgba(1, 1, 1, 0.10)
            shadow: root.vibe ? root.vibe.sheenShadow : Qt.rgba(0, 0, 0, 0.10)
        }

        NumberAnimation { id: panelScaleAnim; target: panelBox; property: "scale"; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { id: panelOpacAnim; target: panelBox; property: "opacity"; to: 1.0; duration: 150 }

        Connections {
            target: panelWindow
            function onPanelOpenChanged() {
                if (panelWindow.panelOpen) {
                    panelWindow._userDragged = false;
                    panelWindow.centerWindow();
                    Qt.callLater(panelWindow.centerWindow);
                    panelWindow.snapshotDraft();
                    panelBox.scale = 0.95;
                    panelBox.opacity = 0;
                    panelScaleAnim.start();
                    panelOpacAnim.start();
                } else {
                    panelWindow._userDragged = false;
                    panelWindow.clearSearch();
                    panelScaleAnim.stop();
                    panelOpacAnim.stop();
                    panelBox.scale = 0.95;
                    panelBox.opacity = 0;
                }
            }
        }

        // Flush top-right corner close (X) button
        Rectangle {
            id: cornerCloseBtn
            z: 35
            anchors {
                top: parent.top
                right: parent.right
                topMargin: Math.round(8 / panelWindow.screenScale)
                rightMargin: Math.round(8 / panelWindow.screenScale)
            }
            width: Math.round(26 / panelWindow.screenScale)
            height: Math.round(26 / panelWindow.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(8 / panelWindow.screenScale)
            color: closeHov.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06)
            Icon {
                anchors.centerIn: parent
                icon: "close"
                font.pixelSize: Math.round(14 / panelWindow.screenScale)
                color: closeHov.hovered
                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
            }
            HoverHandler { id: closeHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: panelWindow.discardAndClose() }
        }

        Item {
            anchors.fill: parent
            focus: panelOpen
            Keys.onEscapePressed: panelWindow.discardAndClose()

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // Left navigation sidebar
                Rectangle {
                    Layout.preferredWidth: Math.round(188 / panelWindow.screenScale)
                    Layout.fillHeight: true
                    color: Qt.rgba(0, 0, 0, 0.24)

                    ColumnLayout {
                        anchors {
                            fill: parent
                            margins: Math.round(14 / panelWindow.screenScale)
                        }
                        spacing: Math.round(4 / panelWindow.screenScale)

                        // Draggable sidebar header
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(20 / panelWindow.screenScale)

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "SYSTEM"
                                font.pixelSize: Math.round(10 / panelWindow.screenScale)
                                font.bold: true
                                font.letterSpacing: 2.0
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                property real pressX: 0
                                property real pressY: 0
                                onPressed: (m) => { pressX = m.x; pressY = m.y; }
                                onPositionChanged: (m) => {
                                    if (!pressed) return;
                                    panelWindow._userDragged = true;
                                    panelBox.x = Math.max(0, Math.min(panelWindow.width - panelBox.width, panelBox.x + (m.x - pressX)));
                                    panelBox.y = Math.max(0, Math.min(panelWindow.height - panelBox.height, panelBox.y + (m.y - pressY)));
                                }
                            }
                        }

                        // Clickable Profile & System card
                        Rectangle {
                            id: sidebarProfileCard
                            readonly property bool selected: panelWindow.activeSection === "profile"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(48 / panelWindow.screenScale)
                            Layout.bottomMargin: Math.round(4 / panelWindow.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(10 / panelWindow.screenScale)
                            color: selected
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                                : (spHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.04))
                            border.width: 1
                            border.color: selected
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55))
                                : Qt.rgba(1, 1, 1, 0.07)

                            RowLayout {
                                anchors { fill: parent; leftMargin: Math.round(9 / panelWindow.screenScale); rightMargin: Math.round(9 / panelWindow.screenScale) }
                                spacing: Math.round(9 / panelWindow.screenScale)

                                Rectangle {
                                    Layout.preferredWidth: Math.round(30 / panelWindow.screenScale)
                                    Layout.preferredHeight: Math.round(30 / panelWindow.screenScale)
                                    radius: width / 2
                                    color: Qt.rgba(0, 0, 0, 0.30)
                                    border.width: 1
                                    border.color: root.vibe ? root.vibe.accent : "#8EA6FF"

                                    Item {
                                        id: sbAvMask; anchors.fill: parent; anchors.margins: 1; visible: false; layer.enabled: true
                                        Rectangle { anchors.fill: parent; radius: width / 2; color: "white" }
                                    }
                                    Image {
                                        id: sbAvImg
                                        anchors.fill: parent; anchors.margins: 1
                                        source: (root.profile && root.profile.avatarUrl !== "") ? root.profile.avatarUrl : ""
                                        cache: false
                                        sourceSize: Qt.size(Math.round(60 / panelWindow.screenScale), Math.round(60 / panelWindow.screenScale))
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true; smooth: true
                                        visible: status === Image.Ready
                                        layer.enabled: visible
                                        layer.effect: MultiEffect { maskEnabled: true; maskSource: sbAvMask }
                                    }
                                    Icon {
                                        anchors.centerIn: parent
                                        icon: "person"
                                        font.pixelSize: Math.round(16 / panelWindow.screenScale)
                                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                        visible: sbAvImg.status !== Image.Ready
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 1
                                    Text {
                                        Layout.fillWidth: true; elide: Text.ElideRight
                                        text: (root.profile && root.profile.displayName) ? root.profile.displayName : (Quickshell.env("USER") || "User")
                                        font.pixelSize: Math.round(12 / panelWindow.screenScale)
                                        font.weight: Font.DemiBold
                                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                                    }
                                    Text {
                                        Layout.fillWidth: true; elide: Text.ElideRight
                                        text: (root.vibe && root.vibe.state) ? root.vibe.state : "Profile & System"
                                        font.pixelSize: Math.round(9 / panelWindow.screenScale)
                                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                    }
                                }
                            }
                            HoverHandler { id: spHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    panelWindow.clearSearch();
                                    panelWindow.activeSection = "profile";
                                }
                            }
                        }

                        // Inline fuzzy-search input inside ControlPanel sidebar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(32 / panelWindow.screenScale)
                            Layout.bottomMargin: Math.round(4 / panelWindow.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(8 / panelWindow.screenScale)
                            color: Qt.rgba(0, 0, 0, 0.26)
                            border.width: 1
                            border.color: (sidebarSearchInput.activeFocus || panelWindow.showingSearch)
                                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                : Qt.rgba(1, 1, 1, 0.10)

                            RowLayout {
                                anchors { fill: parent; leftMargin: Math.round(8 / panelWindow.screenScale); rightMargin: Math.round(6 / panelWindow.screenScale) }
                                spacing: Math.round(6 / panelWindow.screenScale)

                                Icon {
                                    icon: "search"
                                    font.pixelSize: Math.round(14 / panelWindow.screenScale)
                                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        visible: sidebarSearchInput.text.length === 0
                                        text: "Search… (> : # @)"
                                        font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                        elide: Text.ElideRight
                                    }

                                    TextInput {
                                        id: sidebarSearchInput
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: panelWindow.searchQuery
                                        onActiveFocusChanged: {
                                            if (activeFocus) panelWindow.searchMode = true;
                                        }
                                        onTextChanged: {
                                            if (panelWindow.searchQuery !== text) {
                                                panelWindow.searchQuery = text;
                                                if (text.length > 0) panelWindow.searchMode = true;
                                            }
                                        }
                                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                                        selectionColor: root.vibe ? root.vibe.accent : "#8EA6FF"
                                        selectedTextColor: root.vibe ? root.vibe.surfaceOpaque : "#11111b"
                                        font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                        clip: true

                                        Keys.onPressed: (event) => {
                                            if (event.key === Qt.Key_Escape) {
                                                if (panelWindow.showingSearch) {
                                                    panelWindow.clearSearch();
                                                    sidebarSearchInput.focus = false;
                                                } else {
                                                    panelWindow.dismissRequested();
                                                }
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                if (commandSearchLoader.item) commandSearchLoader.item.runCurrent();
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_J && (event.modifiers & Qt.ControlModifier))) {
                                                if (commandSearchLoader.item) commandSearchLoader.item.moveSelection(1);
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Up || (event.key === Qt.Key_K && (event.modifiers & Qt.ControlModifier))) {
                                                if (commandSearchLoader.item) commandSearchLoader.item.moveSelection(-1);
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Tab) {
                                                if (commandSearchLoader.item) commandSearchLoader.item.cycleCategory(1);
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Backtab) {
                                                if (commandSearchLoader.item) commandSearchLoader.item.cycleCategory(-1);
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_U && (event.modifiers & Qt.ControlModifier)) {
                                                panelWindow.searchQuery = "";
                                                event.accepted = true;
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: panelWindow.showingSearch
                                    Layout.preferredWidth: Math.round(18 / panelWindow.screenScale)
                                    Layout.preferredHeight: Math.round(18 / panelWindow.screenScale)
                                    radius: Math.round(5 / panelWindow.screenScale)
                                    color: clearSrchHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                                    Icon {
                                        anchors.centerIn: parent
                                        icon: "close"
                                        font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                    }
                                    HoverHandler { id: clearSrchHov; cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            panelWindow.clearSearch();
                                            sidebarSearchInput.focus = false;
                                        }
                                    }
                                }
                            }
                        }

                        // Scrollable top-level section buttons
                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: navCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: navCol
                                width: parent.width
                                spacing: Math.round(3 / panelWindow.screenScale)

                                Repeater {
                                    model: panelWindow.sections
                                    delegate: Rectangle {
                                        id: navRow
                                        required property var modelData
                                        readonly property bool selected: !panelWindow.showingSearch && panelWindow.activeSection === modelData.id

                                        Layout.fillWidth: true
                                        Layout.preferredHeight: Math.round(32 / panelWindow.screenScale)
                                        radius: root.sharpCorners ? 0 : Math.round(9 / panelWindow.screenScale)
                                        color: selected
                                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                                            : (navHov.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                                        border.width: selected ? 1 : 0
                                        border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55)
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        RowLayout {
                                            anchors {
                                                fill: parent
                                                leftMargin: Math.round(11 / panelWindow.screenScale)
                                                rightMargin: Math.round(10 / panelWindow.screenScale)
                                            }
                                            spacing: Math.round(10 / panelWindow.screenScale)

                                            Icon {
                                                icon: navRow.modelData.icon
                                                font.pixelSize: Math.round(16 / panelWindow.screenScale)
                                                color: navRow.selected
                                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: navRow.modelData.label
                                                font.pixelSize: Math.round(12 / panelWindow.screenScale)
                                                font.weight: navRow.selected ? Font.DemiBold : Font.Medium
                                                font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                                color: navRow.selected
                                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                                elide: Text.ElideRight
                                            }
                                        }

                                        HoverHandler { id: navHov; cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: {
                                                panelWindow.clearSearch();
                                                panelWindow.activeSection = navRow.modelData.id;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Vertical divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: Qt.rgba(1, 1, 1, 0.08)
                }

                // Right content pane + bottom action footer
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Draggable top content header
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(56 / panelWindow.screenScale)

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            property real pressX: 0
                            property real pressY: 0
                            onPressed: (m) => { pressX = m.x; pressY = m.y; }
                            onPositionChanged: (m) => {
                                if (!pressed) return;
                                panelWindow._userDragged = true;
                                panelBox.x = Math.max(0, Math.min(panelWindow.width - panelBox.width, panelBox.x + (m.x - pressX)));
                                panelBox.y = Math.max(0, Math.min(panelWindow.height - panelBox.height, panelBox.y + (m.y - pressY)));
                            }
                        }

                        ColumnLayout {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: Math.round(18 / panelWindow.screenScale)
                                rightMargin: Math.round(44 / panelWindow.screenScale)
                            }
                            spacing: Math.round(1 / panelWindow.screenScale)
                            Text {
                                text: panelWindow.currentSectionMeta.label
                                font.pixelSize: Math.round(16 / panelWindow.screenScale)
                                font.bold: true
                                font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                            Text {
                                text: panelWindow.currentSectionMeta.subtitle
                                font.pixelSize: Math.round(10 / panelWindow.screenScale)
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }
                    }

                    // Inline segmented sub-tab bar for Appearance (Style | Theme | Wallpaper(s) | Display(s))
                    Item {
                        visible: !panelWindow.showingSearch && panelWindow.activeSection === "appearance"
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? Math.round(36 / panelWindow.screenScale) : 0
                        Layout.leftMargin: Math.round(18 / panelWindow.screenScale)
                        Layout.rightMargin: Math.round(18 / panelWindow.screenScale)
                        Layout.bottomMargin: visible ? Math.round(8 / panelWindow.screenScale) : 0

                        Rectangle {
                            anchors.fill: parent
                            radius: root.sharpCorners ? 0 : Math.round(10 / panelWindow.screenScale)
                            color: Qt.rgba(0, 0, 0, 0.24)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.07)

                            readonly property int activeTabIdx: {
                                for (let i = 0; i < panelWindow.appearanceTabs.length; i++) {
                                    if (panelWindow.appearanceTabs[i].id === panelWindow.appearanceTab) return i;
                                }
                                return 0;
                            }

                            Rectangle {
                                y: Math.round(3 / panelWindow.screenScale)
                                height: parent.height - Math.round(6 / panelWindow.screenScale)
                                width: (parent.width - Math.round(6 / panelWindow.screenScale)) / 4
                                x: Math.round(3 / panelWindow.screenScale) + parent.activeTabIdx * width
                                radius: root.sharpCorners ? 0 : Math.round(8 / panelWindow.screenScale)
                                color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.26) : Qt.rgba(0.55, 0.65, 1.0, 0.26)
                                border.width: 1
                                border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                            }

                            Row {
                                anchors.fill: parent
                                anchors.margins: Math.round(3 / panelWindow.screenScale)

                                Repeater {
                                    model: panelWindow.appearanceTabs
                                    delegate: Item {
                                        id: aTab
                                        required property var modelData
                                        readonly property bool sel: panelWindow.appearanceTab === modelData.id
                                        width: parent.width / 4
                                        height: parent.height
                                        Text {
                                            anchors.centerIn: parent
                                            text: aTab.modelData.label
                                            font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                            font.weight: aTab.sel ? Font.DemiBold : Font.Medium
                                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                            color: aTab.sel
                                                ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                        }
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: {
                                                if (aTab.modelData.id === "wallpaper" && appearanceLoader.item) {
                                                    appearanceLoader.item.loadWallpaperCategoryForCurrentVibe();
                                                }
                                                panelWindow.appearanceTab = aTab.modelData.id;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Inline fuzzy-search results pane replacing section view while searching.
                    Loader {
                        id: commandSearchLoader
                        active: panelWindow.panelOpen && panelWindow.showingSearch
                        visible: active
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: Math.round(18 / panelWindow.screenScale)
                        Layout.rightMargin: Math.round(14 / panelWindow.screenScale)
                        Layout.bottomMargin: Math.round(8 / panelWindow.screenScale)
                        sourceComponent: CommandSearchView {
                            panel: panelWindow
                            screenScale: panelWindow.screenScale
                            queryText: panelWindow.searchQuery
                        }
                    }

                    // Pinned-header Notifications section (DND + category tabs fixed above internal scroll list).
                    Loader {
                        id: notificationsLoader
                        active: panelWindow.panelOpen && !panelWindow.showingSearch && panelWindow.activeSection === "notifications"
                        visible: active
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: Math.round(18 / panelWindow.screenScale)
                        Layout.rightMargin: Math.round(14 / panelWindow.screenScale)
                        Layout.bottomMargin: Math.round(8 / panelWindow.screenScale)
                        sourceComponent: NotificationsMenu {
                            panel: panelWindow
                            screenScale: panelWindow.screenScale
                        }
                    }

                    // Scrollable lazily-instantiated active section content (zero idle memory/CPU when closed)
                    ScrollView {
                        id: contentScroll
                        visible: !panelWindow.showingSearch && panelWindow.activeSection !== "notifications"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: Math.round(18 / panelWindow.screenScale)
                        Layout.rightMargin: Math.round(14 / panelWindow.screenScale)
                        Layout.bottomMargin: Math.round(8 / panelWindow.screenScale)
                        clip: true
                        contentWidth: availableWidth
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                        ColumnLayout {
                            width: contentScroll.availableWidth
                            spacing: Math.round(10 / panelWindow.screenScale)

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "profile"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: ProfileMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "appdrawer"
                                visible: active
                                Layout.fillWidth: true
                                Layout.preferredHeight: active ? Math.max(Math.round(320 / panelWindow.screenScale), contentScroll.availableHeight) : 0
                                sourceComponent: AppDrawerMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "spaces"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: SpacesMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "usage"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: UsageMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                id: appearanceLoader
                                active: panelWindow.panelOpen && panelWindow.activeSection === "appearance"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: AppearanceMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                    availableHeight: contentScroll.availableHeight
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "audio"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: AudioMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "connections"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: ConnectionsMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "clipboard"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: ClipboardMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "ime"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: ImeMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "weather"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: WeatherMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "windowmanager"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: WindowManagerMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "calendar"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: CalendarMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "timelocation"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: TimeLocationMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "keybinds"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: KeybindsMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }

                            Loader {
                                active: panelWindow.panelOpen && panelWindow.activeSection === "power"
                                visible: active
                                Layout.fillWidth: true
                                sourceComponent: PowerMenu {
                                    panel: panelWindow
                                    screenScale: panelWindow.screenScale
                                }
                            }
                        }
                    }

                    // Bottom action bar: Accept (apply) & Close (discard) tucked bottom-right
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(50 / panelWindow.screenScale)

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: Math.round(18 / panelWindow.screenScale)
                                rightMargin: Math.round(16 / panelWindow.screenScale)
                            }
                            spacing: Math.round(10 / panelWindow.screenScale)

                            Text {
                                visible: panelWindow.notifStatusMessage !== ""
                                text: panelWindow.notifStatusMessage
                                font.pixelSize: Math.round(10 / panelWindow.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                elide: Text.ElideRight
                                Layout.maximumWidth: Math.round(220 / panelWindow.screenScale)
                            }

                            Text {
                                visible: panelWindow.notifStatusMessage === "" && panelWindow.hasPendingChanges
                                text: "Unsaved changes"
                                font.pixelSize: Math.round(10 / panelWindow.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }

                            Item { Layout.fillWidth: true }

                            // Contextual Notifications actions: [Export to Log] [Clear All]
                            Rectangle {
                                id: exportLogBtn
                                visible: !panelWindow.showingSearch && panelWindow.activeSection === "notifications"
                                readonly property bool canExport: !!(notificationsLoader.item && notificationsLoader.item.filteredHistory && notificationsLoader.item.filteredHistory.length > 0)
                                Layout.preferredHeight: Math.round(32 / panelWindow.screenScale)
                                Layout.preferredWidth: exportLogLbl.implicitWidth + Math.round(22 / panelWindow.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(9 / panelWindow.screenScale)
                                opacity: canExport ? 1.0 : 0.45
                                color: (canExport && exportLogHov.hovered)
                                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                                    : Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: (canExport && exportLogHov.hovered)
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : Qt.rgba(1, 1, 1, 0.10)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: exportLogLbl
                                    anchors.centerIn: parent
                                    text: "Export to Log"
                                    font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                    font.weight: Font.Medium
                                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                    color: (exportLogBtn.canExport && exportLogHov.hovered)
                                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                        : (root.vibe ? root.vibe.text : "#F5F3F7")
                                }
                                HoverHandler { id: exportLogHov; cursorShape: exportLogBtn.canExport ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                TapHandler {
                                    enabled: exportLogBtn.canExport
                                    onTapped: if (notificationsLoader.item) notificationsLoader.item.exportToLog()
                                }
                            }

                            Rectangle {
                                id: clearAllNotifsBtn
                                visible: !panelWindow.showingSearch && panelWindow.activeSection === "notifications"
                                readonly property bool canClear: !!(root.notifPopups && root.notifPopups.history && root.notifPopups.history.length > 0)
                                Layout.preferredHeight: Math.round(32 / panelWindow.screenScale)
                                Layout.preferredWidth: clearAllNotifsLbl.implicitWidth + Math.round(22 / panelWindow.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(9 / panelWindow.screenScale)
                                opacity: canClear ? 1.0 : 0.45
                                color: (canClear && clearNotifsHov.hovered)
                                    ? Qt.rgba(0.95, 0.35, 0.45, 0.25)
                                    : Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: (canClear && clearNotifsHov.hovered)
                                    ? Qt.rgba(0.95, 0.35, 0.45, 0.55)
                                    : Qt.rgba(1, 1, 1, 0.10)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: clearAllNotifsLbl
                                    anchors.centerIn: parent
                                    text: "Clear All"
                                    font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                    font.weight: Font.Medium
                                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                    color: (clearAllNotifsBtn.canClear && clearNotifsHov.hovered)
                                        ? (root.vibe ? root.vibe.danger : "#f38ba8")
                                        : (root.vibe ? root.vibe.text : "#F5F3F7")
                                }
                                HoverHandler { id: clearNotifsHov; cursorShape: clearAllNotifsBtn.canClear ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                TapHandler {
                                    enabled: clearAllNotifsBtn.canClear
                                    onTapped: if (root.notifPopups) root.notifPopups.clearHistory()
                                }
                            }

                            // Accept (Apply staged changes)
                            Rectangle {
                                Layout.preferredWidth: Math.round(92 / panelWindow.screenScale)
                                Layout.preferredHeight: Math.round(32 / panelWindow.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(9 / panelWindow.screenScale)
                                color: panelWindow.hasPendingChanges
                                    ? (acceptHov.hovered
                                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.42) : Qt.rgba(0.55, 0.65, 1.0, 0.42))
                                        : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28)))
                                    : (acceptHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                                border.width: 1
                                border.color: panelWindow.hasPendingChanges
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : Qt.rgba(1, 1, 1, 0.14)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "Accept"
                                    font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                    font.bold: true
                                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                    color: panelWindow.hasPendingChanges
                                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                        : (root.vibe ? root.vibe.text : "#F5F3F7")
                                }
                                HoverHandler { id: acceptHov; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: panelWindow.acceptAndClose() }
                            }

                            // Close (Discard changes)
                            Rectangle {
                                Layout.preferredWidth: Math.round(84 / panelWindow.screenScale)
                                Layout.preferredHeight: Math.round(32 / panelWindow.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(9 / panelWindow.screenScale)
                                color: discardHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.10)
                                Text {
                                    anchors.centerIn: parent
                                    text: "Close"
                                    font.pixelSize: Math.round(11 / panelWindow.screenScale)
                                    font.weight: Font.Medium
                                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                                }
                                HoverHandler { id: discardHov; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: panelWindow.discardAndClose() }
                            }
                        }
                    }
                }
            }
        }

        // ── 8-way edge & corner resize handles ──────────────────────────────
        readonly property int _edgeHit: Math.max(5, Math.round(6 / panelWindow.screenScale))
        readonly property int _cornerHit: Math.max(12, Math.round(14 / panelWindow.screenScale))

        // Right edge
        MouseArea {
            z: 25
            anchors { top: parent.top; bottom: parent.bottom; right: parent.right; topMargin: panelBox._cornerHit; bottomMargin: panelBox._cornerHit }
            width: panelBox._edgeHit
            cursorShape: Qt.SizeHorCursor
            property real lastGX: 0
            onPressed: (m) => { lastGX = mapToItem(panelWindow.contentItem, m.x, m.y).x; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const gx = mapToItem(panelWindow.contentItem, m.x, m.y).x;
                panelWindow.applyResize(gx - lastGX, 0, false, true, false, false);
                lastGX = gx;
            }
            onReleased: panelWindow.saveBoxSize()
        }
        // Left edge
        MouseArea {
            z: 25
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left; topMargin: panelBox._cornerHit; bottomMargin: panelBox._cornerHit }
            width: panelBox._edgeHit
            cursorShape: Qt.SizeHorCursor
            property real lastGX: 0
            onPressed: (m) => { lastGX = mapToItem(panelWindow.contentItem, m.x, m.y).x; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const gx = mapToItem(panelWindow.contentItem, m.x, m.y).x;
                panelWindow.applyResize(gx - lastGX, 0, true, false, false, false);
                lastGX = gx;
            }
            onReleased: panelWindow.saveBoxSize()
        }
        // Bottom edge
        MouseArea {
            z: 25
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: panelBox._cornerHit; rightMargin: panelBox._cornerHit }
            height: panelBox._edgeHit
            cursorShape: Qt.SizeVerCursor
            property real lastGY: 0
            onPressed: (m) => { lastGY = mapToItem(panelWindow.contentItem, m.x, m.y).y; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const gy = mapToItem(panelWindow.contentItem, m.x, m.y).y;
                panelWindow.applyResize(0, gy - lastGY, false, false, false, true);
                lastGY = gy;
            }
            onReleased: panelWindow.saveBoxSize()
        }
        // Top edge
        MouseArea {
            z: 25
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: panelBox._cornerHit; rightMargin: panelBox._cornerHit }
            height: panelBox._edgeHit
            cursorShape: Qt.SizeVerCursor
            property real lastGY: 0
            onPressed: (m) => { lastGY = mapToItem(panelWindow.contentItem, m.x, m.y).y; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const gy = mapToItem(panelWindow.contentItem, m.x, m.y).y;
                panelWindow.applyResize(0, gy - lastGY, false, false, true, false);
                lastGY = gy;
            }
            onReleased: panelWindow.saveBoxSize()
        }
        // Bottom-right corner + subtle visual resize grip
        MouseArea {
            id: brResize
            z: 30
            anchors { right: parent.right; bottom: parent.bottom }
            width: panelBox._cornerHit
            height: panelBox._cornerHit
            hoverEnabled: true
            cursorShape: Qt.SizeFDiagCursor
            property real lastGX: 0
            property real lastGY: 0
            onPressed: (m) => {
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                lastGX = pt.x; lastGY = pt.y;
            }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                panelWindow.applyResize(pt.x - lastGX, pt.y - lastGY, false, true, false, true);
                lastGX = pt.x; lastGY = pt.y;
            }
            onReleased: panelWindow.saveBoxSize()

            Icon {
                anchors { right: parent.right; bottom: parent.bottom; rightMargin: 2; bottomMargin: 1 }
                icon: "drag_handle"
                rotation: -45
                font.pixelSize: Math.round(11 / panelWindow.screenScale)
                color: brResize.containsMouse || brResize.pressed
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                opacity: brResize.containsMouse || brResize.pressed ? 0.9 : 0.4
            }
        }
        // Bottom-left corner
        MouseArea {
            z: 30
            anchors { left: parent.left; bottom: parent.bottom }
            width: panelBox._cornerHit
            height: panelBox._cornerHit
            cursorShape: Qt.SizeBDiagCursor
            property real lastGX: 0
            property real lastGY: 0
            onPressed: (m) => {
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                lastGX = pt.x; lastGY = pt.y;
            }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                panelWindow.applyResize(pt.x - lastGX, pt.y - lastGY, true, false, false, true);
                lastGX = pt.x; lastGY = pt.y;
            }
            onReleased: panelWindow.saveBoxSize()
        }
        // Top-left corner
        MouseArea {
            z: 30
            anchors { left: parent.left; top: parent.top }
            width: panelBox._cornerHit
            height: panelBox._cornerHit
            cursorShape: Qt.SizeFDiagCursor
            property real lastGX: 0
            property real lastGY: 0
            onPressed: (m) => {
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                lastGX = pt.x; lastGY = pt.y;
            }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                panelWindow.applyResize(pt.x - lastGX, pt.y - lastGY, true, false, true, false);
                lastGX = pt.x; lastGY = pt.y;
            }
            onReleased: panelWindow.saveBoxSize()
        }
        // Top-right corner (under cornerCloseBtn z:35 so close button wins)
        MouseArea {
            z: 30
            anchors { right: parent.right; top: parent.top }
            width: panelBox._edgeHit
            height: panelBox._edgeHit
            cursorShape: Qt.SizeBDiagCursor
            property real lastGX: 0
            property real lastGY: 0
            onPressed: (m) => {
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                lastGX = pt.x; lastGY = pt.y;
            }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const pt = mapToItem(panelWindow.contentItem, m.x, m.y);
                panelWindow.applyResize(pt.x - lastGX, pt.y - lastGY, false, true, true, false);
                lastGX = pt.x; lastGY = pt.y;
            }
            onReleased: panelWindow.saveBoxSize()
        }
    }
}
