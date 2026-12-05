import QtQuick
import Quickshell
import Quickshell.Io

// Watches vibe, media, and optional Matugen (Material 3) state files for live per-workspace palette and typography.
Scope {
    id: colorProvider

    property string _vibeState:      "overcast-evening"
    property color  _vibeBg:         "#1c1412"
    property color  _vibeFg:         "#f5ebe0"
    property color  _vibeTimeAccent: "#a78bfa"
    property color  _vibeBaseAccent: "#5fa89a"
    property var    _vibeWallpapers: ({})
    property bool   _rawMediaPlaying: false

    // Matugen (Material 3) override state (pulls colors per workspace wallpaper and suppresses Vibe while active).
    property bool   matugenActive:    false
    property string matugenScheme:    "scheme-tonal-spot"
    property string matugenMode:      "dark"
    property string matugenWallpaper: ""
    property var    matugenWallpapers: ({})
    property var    matugenWorkspaceWallpapers: ({})
    property var    matugenWorkspaceColors: ({})
    property color  _matBg:           "#0f1417"
    property color  _matFg:           "#dee3e6"
    property color  _matAccent:       "#8ad0ee"
    property color  _matTimeAccent:   "#c5c3ea"
    property var    matugenColors:    ({})

    readonly property int activeWsId: (root.ws && root.ws.wsActiveMain > 0) ? root.ws.wsActiveMain : 1

    readonly property var _activeMatPalette: {
        const wsKey = String(activeWsId);
        if (matugenWorkspaceColors && matugenWorkspaceColors[wsKey]) {
            return matugenWorkspaceColors[wsKey];
        }
        return matugenColors || ({});
    }

    readonly property string _matSchemeLabel: matugenScheme.replace(/^scheme-/, "").replace(/-/g, " ")
    readonly property string state:       matugenActive ? ("material · " + _matSchemeLabel) : _vibeState
    readonly property color targetBg:         matugenActive ? (_activeMatPalette.background || _matBg) : _vibeBg
    readonly property color targetTimeAccent: matugenActive ? (_activeMatPalette.time_accent || _matTimeAccent) : _vibeTimeAccent
    property color  bg:          targetBg
    Behavior on bg { ColorAnimation { duration: 600; easing.type: Easing.OutCubic } }
    readonly property color  fg:          matugenActive ? (_activeMatPalette.foreground || _matFg) : _vibeFg
    property color  timeAccent:  targetTimeAccent
    Behavior on timeAccent { ColorAnimation { duration: 600; easing.type: Easing.OutCubic } }
    readonly property color  baseAccent:  matugenActive ? (_activeMatPalette.accent || _matAccent) : _vibeBaseAccent
    readonly property bool   mediaPlaying: matugenActive ? false : _rawMediaPlaying
    readonly property real   mediaBlendWeight: mediaPlaying ? Math.max(0.3, Math.min(0.8, 0.3 + mediaSaturation * 0.5)) : 0.0
    readonly property color targetAccent: mediaPlaying ? blendWeighted(baseAccent, mediaAccentColor, mediaSaturation) : baseAccent

    property color  accent: targetAccent
    Behavior on accent { ColorAnimation { duration: 750; easing.type: Easing.OutQuad } }
    property color  mediaAccentColor: "#5fa89a"
    property real   mediaSaturation: 0.0

    // Formats a QML color as a lowercase 6-digit hex string.
    function _colorToHex6(c) {
        const r = Math.max(0, Math.min(255, Math.round(c.r * 255))).toString(16).padStart(2, "0");
        const g = Math.max(0, Math.min(255, Math.round(c.g * 255))).toString(16).padStart(2, "0");
        const b = Math.max(0, Math.min(255, Math.round(c.b * 255))).toString(16).padStart(2, "0");
        return r + g + b;
    }

    property string _lastHyprBorderKey: ""
    property bool   _hyprBorderPending: false
    property string _lastObsidianKey: ""
    property bool   _obsidianSyncPending: false

    // Pushes live window border and glow colors to Hyprland via Lua eval.
    function _syncHyprlandBorders() {
        if (!root.isHyprland) return;
        const acc = _colorToHex6(targetAccent);
        const tert = _colorToHex6(targetTimeAccent);
        const bgHex = _colorToHex6(targetBg);
        const key = acc + "|" + tert + "|" + bgHex;
        if (key === _lastHyprBorderKey) return;
        if (hyprBorderSyncProc.running) {
            _hyprBorderPending = true;
            return;
        }
        _lastHyprBorderKey = key;
        const lua = "hl.config({general={['col.active_border']={colors={'rgba(" + acc + "ff)','rgba(" + tert + "ff)'},angle=45},"
            + "['col.inactive_border']='rgba(" + bgHex + "aa)'},"
            + "decoration={glow={color='rgba(" + acc + "bb)',color_inactive='rgba(" + bgHex + "00)'}}})";
        hyprBorderSyncProc.command = ["hyprctl", "eval", lua];
        hyprBorderSyncProc.running = true;
    }

    // Pushes live palette colors to Obsidian CSS snippet via sync-obsidian-theme.
    function _syncObsidianTheme() {
        const bgHex = "#" + _colorToHex6(targetBg);
        const fgHex = "#" + _colorToHex6(fg);
        const accHex = "#" + _colorToHex6(targetAccent);
        const tertHex = "#" + _colorToHex6(targetTimeAccent);
        const modeStr = matugenActive ? matugenMode : "";
        const key = bgHex + "|" + fgHex + "|" + accHex + "|" + tertHex + "|" + modeStr;
        if (key === _lastObsidianKey) return;
        if (obsidianSyncProc.running) {
            _obsidianSyncPending = true;
            return;
        }
        _lastObsidianKey = key;
        const bin = Quickshell.env("HOME") + "/.local/bin/sync-obsidian-theme";
        obsidianSyncProc.command = [
            "bash", "-c",
            "[ -x \"$1\" ] && exec \"$1\" --bg \"$2\" --fg \"$3\" --accent \"$4\" --tertiary \"$5\" --mode \"$6\" --source \"$7\"",
            "_", bin, bgHex, fgHex, accHex, tertHex, modeStr, state
        ];
        obsidianSyncProc.running = true;
    }

    Timer {
        id: hyprBorderDebounce
        interval: 80
        onTriggered: {
            colorProvider._syncHyprlandBorders();
            colorProvider._syncObsidianTheme();
        }
    }

    Process {
        id: hyprBorderSyncProc
        command: []
        onExited: {
            if (colorProvider._hyprBorderPending) {
                colorProvider._hyprBorderPending = false;
                colorProvider._syncHyprlandBorders();
            }
        }
    }

    Process {
        id: obsidianSyncProc
        command: []
        onExited: {
            if (colorProvider._obsidianSyncPending) {
                colorProvider._obsidianSyncPending = false;
                colorProvider._syncObsidianTheme();
            }
        }
    }

    onTargetBgChanged: hyprBorderDebounce.restart()
    onTargetAccentChanged: hyprBorderDebounce.restart()
    onTargetTimeAccentChanged: hyprBorderDebounce.restart()

    // Syncs Matugen colors for the active workspace wallpaper when stale.
    Process {
        id: wsMatugenSyncProc
        command: []
        onExited: {
            if (colorProvider._syncPending) {
                colorProvider._syncPending = false;
                colorProvider._ensureWorkspaceMatugenPalette();
            }
        }
    }

    property string _lastSyncedPair: ""
    property bool   _syncPending: false

    function _ensureWorkspaceMatugenPalette() {
        if (!matugenActive) return;
        const wsKey = String(activeWsId);
        const wp = (_vibeWallpapers && _vibeWallpapers[wsKey])
            ? String(_vibeWallpapers[wsKey])
            : ((matugenWorkspaceWallpapers && matugenWorkspaceWallpapers[wsKey])
                ? String(matugenWorkspaceWallpapers[wsKey]) : "");
        if (!wp) return;
        const syncedWp = matugenWorkspaceWallpapers ? String(matugenWorkspaceWallpapers[wsKey] || "") : "";
        if (syncedWp === wp && matugenWorkspaceColors && matugenWorkspaceColors[wsKey]) return;
        const pair = wsKey + "|" + wp;
        if (pair === _lastSyncedPair) return;
        if (wsMatugenSyncProc.running) {
            _syncPending = true;
            return;
        }
        _lastSyncedPair = pair;
        wsMatugenSyncProc.command = [Quickshell.env("HOME") + "/.local/bin/matugen-theme", "sync-workspace", wsKey, wp];
        wsMatugenSyncProc.running = true;
    }

    onActiveWsIdChanged: _ensureWorkspaceMatugenPalette()
    onMatugenActiveChanged: _ensureWorkspaceMatugenPalette()

    // Blends base and media accent colors weighted by normalized saturation.
    function blendWeighted(base, media, saturation) {
        const weight = Math.max(0.3, Math.min(0.8, 0.3 + saturation * 0.5));
        return Qt.rgba(
            base.r + (media.r - base.r) * weight,
            base.g + (media.g - base.g) * weight,
            base.b + (media.b - base.b) * weight,
            1.0
        );
    }

    property string fontBody:    "Inter"
    property string fontHeading: "Manrope"
    property int    iconWeight:  300
    property int    iconFill:    0
    property int    iconGrade:   -25

    // Applies parsed palette and typography tokens from vibe_state.json.
    function _applyVibeState(rawText) {
        const raw = (rawText || "").trim();
        if (!raw) return;
        try {
            const data = JSON.parse(raw);
            if (data.vibe) colorProvider._vibeState = String(data.vibe);
            if (data.wallpapers && typeof data.wallpapers === "object") {
                colorProvider._vibeWallpapers = data.wallpapers;
                colorProvider._ensureWorkspaceMatugenPalette();
            }
            if (data.colors) {
                if (data.colors.background)  colorProvider._vibeBg         = data.colors.background;
                if (data.colors.foreground)  colorProvider._vibeFg         = data.colors.foreground;
                if (data.colors.accent)      colorProvider._vibeBaseAccent = data.colors.accent;
                if (data.colors.time_accent) colorProvider._vibeTimeAccent = data.colors.time_accent;
            }
            if (data.fonts) {
                if (data.fonts.body)    colorProvider.fontBody    = data.fonts.body;
                if (data.fonts.heading) colorProvider.fontHeading = data.fonts.heading;
                if (Number.isFinite(Number(data.fonts.icon_weight))) colorProvider.iconWeight = Number(data.fonts.icon_weight);
                if (Number.isFinite(Number(data.fonts.icon_fill)))   colorProvider.iconFill   = Number(data.fonts.icon_fill);
                if (Number.isFinite(Number(data.fonts.icon_grade)))  colorProvider.iconGrade  = Number(data.fonts.icon_grade);
            }
        } catch (e) {}
    }

    // Applies parsed album-art accent and clamped saturation from media state.
    function _applyMediaState(rawText) {
        const raw = (rawText || "").trim();
        if (!raw) return;
        try {
            const data = JSON.parse(raw);
            colorProvider._rawMediaPlaying = !!data.playing;
            if (data.accent) colorProvider.mediaAccentColor = data.accent;
            if (data.saturation !== undefined) {
                const sat = Number(data.saturation);
                colorProvider.mediaSaturation = Number.isFinite(sat) ? Math.max(0.0, Math.min(1.0, sat)) : 0.0;
            }
        } catch (e) {}
    }

    // Applies Matugen Material 3 palette state (global + per-workspace maps) when enabled.
    function _applyMatugenState(rawText) {
        const raw = (rawText || "").trim();
        if (!raw) {
            colorProvider.matugenActive = false;
            return;
        }
        try {
            const data = JSON.parse(raw);
            colorProvider.matugenActive = !!data.enabled;
            if (data.scheme) colorProvider.matugenScheme = String(data.scheme);
            if (data.mode)   colorProvider.matugenMode   = String(data.mode);
            if (data.wallpaper !== undefined) colorProvider.matugenWallpaper = String(data.wallpaper || "");
            colorProvider.matugenWallpapers = (data.wallpapers && typeof data.wallpapers === "object") ? data.wallpapers : ({});
            colorProvider.matugenWorkspaceWallpapers = (data.workspaceWallpapers && typeof data.workspaceWallpapers === "object") ? data.workspaceWallpapers : ({});
            colorProvider.matugenWorkspaceColors = (data.workspaceColors && typeof data.workspaceColors === "object") ? data.workspaceColors : ({});
            if (data.colors) {
                colorProvider.matugenColors = data.colors;
                if (data.colors.background)  colorProvider._matBg         = data.colors.background;
                if (data.colors.foreground)  colorProvider._matFg         = data.colors.foreground;
                if (data.colors.accent)      colorProvider._matAccent     = data.colors.accent;
                if (data.colors.time_accent) colorProvider._matTimeAccent = data.colors.time_accent;
            }
            colorProvider._ensureWorkspaceMatugenPalette();
        } catch (e) {}
    }

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/vibe_state.json"
        watchChanges: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: colorProvider._applyVibeState(stateFile.text())
    }

    FileView {
        id: mediaStateFile
        path: Quickshell.env("HOME") + "/.cache/vibe_media_state.json"
        watchChanges: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: colorProvider._applyMediaState(mediaStateFile.text())
    }

    FileView {
        id: matugenFile
        path: Quickshell.env("HOME") + "/.cache/matugen_theme.json"
        watchChanges: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: colorProvider._applyMatugenState(matugenFile.text())
    }
}
