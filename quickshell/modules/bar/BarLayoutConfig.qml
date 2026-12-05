import QtQuick
import Quickshell
import Quickshell.Io

// Loads, watches, and atomically persists bar layout, presets, bar style, visualizer, and monitor settings.
Scope {
    id: configRoot

    readonly property string configPath: Quickshell.env("HOME") + "/.config/quickshell/bar.json"

    // Built-in bar layout presets (Noctalia default, End-4, Classic).
    readonly property var layoutPresets: ({
        "noctalia": {
            "left": [
                { "id": "omarchy.arch-logo" },
                { "id": "omarchy.clock" },
                { "id": "omarchy.weather" },
                { "id": "omarchy.hourly" }
            ],
            "center": [
                { "id": "omarchy.workspaces" },
                { "id": "workspace-apps" }
            ],
            "centerLeft": [],
            "centerRight": [],
            "right": [
                { "id": "omarchy.media" },
                { "id": "omarchy.systray" },
                { "id": "headset-battery" },
                { "id": "omarchy.ime" },
                { "id": "omarchy.notifications" },
                { "id": "omarchy.network" },
                { "id": "omarchy.bluetooth" },
                { "id": "omarchy.volume" },
                { "id": "omarchy.profile-avatar" },
                { "id": "omarchy.power" }
            ]
        },
        "end4": {
            "left": [
                { "id": "omarchy.arch-logo" },
                { "id": "workspace-apps" }
            ],
            "center": [
                { "id": "omarchy.clock" },
                { "id": "omarchy.workspaces" },
                { "id": "omarchy.weather" },
                { "id": "omarchy.hourly" }
            ],
            "centerLeft": [],
            "centerRight": [],
            "right": [
                { "id": "omarchy.media" },
                { "id": "omarchy.systray" },
                { "id": "headset-battery" },
                { "id": "omarchy.ime" },
                { "id": "omarchy.notifications" },
                { "id": "omarchy.network" },
                { "id": "omarchy.bluetooth" },
                { "id": "omarchy.volume" },
                { "id": "omarchy.profile-avatar" },
                { "id": "omarchy.power" }
            ]
        },
        "classic": {
            "left": [
                { "id": "omarchy.arch-logo" },
                { "id": "omarchy.power" },
                { "id": "omarchy.profile-avatar" },
                { "id": "omarchy.notifications" },
                { "id": "omarchy.workspaces" }
            ],
            "center": [],
            "centerLeft": [
                { "id": "workspace-apps" }
            ],
            "centerRight": [],
            "right": [
                { "id": "headset-battery" },
                { "id": "omarchy.weather" },
                { "id": "omarchy.hourly" },
                { "id": "omarchy.ime" },
                { "id": "omarchy.network" },
                { "id": "omarchy.bluetooth" },
                { "id": "omarchy.volume" },
                { "id": "omarchy.clock" }
            ]
        }
    })

    // Default bar section layout and edge position.
    readonly property var defaultLayout: ({
        "position": "top",
        "barStyle": "hug",
        "layoutPreset": "noctalia",
        "visualizerMode": "wave",
        "wallpaperFit": "cover",
        "monitors": {},
        "layout": layoutPresets["noctalia"]
    })

    property var config: defaultLayout
    property string _lastWrittenJson: ""

    readonly property string barStyle: (config && config.barStyle) ? String(config.barStyle) : "hug"
    readonly property string layoutPreset: (config && config.layoutPreset) ? String(config.layoutPreset) : "noctalia"
    readonly property string visualizerMode: (config && config.visualizerMode) ? String(config.visualizerMode) : "wave"
    readonly property string wallpaperFit: (config && config.wallpaperFit) ? String(config.wallpaperFit) : "cover"

    function _persist(newConfig) {
        config = newConfig;
        const json = JSON.stringify(newConfig, null, 4);
        _lastWrittenJson = json.trim();
        configFile.setText(json + "\n");
    }

    // Returns the widget list configured for a named bar section.
    function sectionFor(name) {
        return (config && config.layout && config.layout[name]) || [];
    }

    // Returns the configured bar edge for a monitor or the default edge.
    function positionFor(screenName) {
        if (config && config.monitors && config.monitors[screenName] && config.monitors[screenName].position) {
            return config.monitors[screenName].position;
        }
        return (config && config.position) || "top";
    }

    // Returns whether a monitor should display the bar (defaults to true).
    function isBarEnabledFor(screenName) {
        if (!screenName || !config || !config.monitors || !config.monitors[screenName]) return true;
        return config.monitors[screenName].enabled !== false;
    }

    // Persists per-monitor bar visibility (e.g. hiding bar on a dedicated gaming TV).
    function setBarEnabledFor(screenName, enabled) {
        if (!screenName) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        if (!newConfig.monitors) newConfig.monitors = {};
        if (!newConfig.monitors[screenName]) newConfig.monitors[screenName] = {};
        newConfig.monitors[screenName].enabled = !!enabled;
        _persist(newConfig);
    }

    // Validates and atomically persists a monitor's bar edge position.
    function setPositionFor(screenName, position) {
        const valid = ["top", "bottom", "left", "right"];
        if (!screenName || valid.indexOf(position) === -1) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        if (!newConfig.monitors) newConfig.monitors = {};
        if (!newConfig.monitors[screenName]) newConfig.monitors[screenName] = {};
        newConfig.monitors[screenName].position = position;
        _persist(newConfig);
    }

    // Persists bar visual style ("hug", "float", "rect", "islands").
    function setBarStyle(styleId) {
        const valid = ["hug", "float", "rect", "islands"];
        if (valid.indexOf(styleId) === -1) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        newConfig.barStyle = styleId;
        _persist(newConfig);
    }

    // Applies a named bar widget ordering preset ("noctalia", "end4", "classic").
    function applyLayoutPreset(presetId) {
        if (!layoutPresets[presetId]) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        newConfig.layoutPreset = presetId;
        newConfig.layout = JSON.parse(JSON.stringify(layoutPresets[presetId]));
        _persist(newConfig);
    }

    // Persists bottom spectral visualizer mode ("wave", "bars", "mirror", "off").
    function setVisualizerMode(modeId) {
        const valid = ["wave", "bars", "mirror", "off"];
        if (valid.indexOf(modeId) === -1) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        newConfig.visualizerMode = modeId;
        _persist(newConfig);
    }

    // Persists wallpaper scaling mode ("smart", "cover", "fit", "stretch").
    function setWallpaperFit(modeId) {
        const valid = ["smart", "cover", "fit", "stretch"];
        if (valid.indexOf(modeId) === -1) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        newConfig.wallpaperFit = modeId;
        _persist(newConfig);
    }

    // Parses external bar.json changes while ignoring self-write echoes.
    function _applyLoadedConfig(rawText) {
        const raw = (rawText || "").trim();
        if (!raw) {
            configRoot.config = configRoot.defaultLayout;
            return;
        }
        if (raw === configRoot._lastWrittenJson) return;
        try {
            const parsed = JSON.parse(raw);
            configRoot.config = Object.assign({}, configRoot.defaultLayout, parsed, {
                layout: Object.assign({ left: [], center: [], centerLeft: [], centerRight: [], right: [] }, parsed.layout || configRoot.defaultLayout.layout)
            });
        } catch (e) {
            console.warn("BarLayoutConfig: failed to parse " + configRoot.configPath + ": " + e);
            configRoot.config = configRoot.defaultLayout;
        }
    }

    // Watches and atomically persists ~/.config/quickshell/bar.json.
    FileView {
        id: configFile
        path: configRoot.configPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: configRoot._applyLoadedConfig(configFile.text())
        onLoadFailed: configRoot.config = configRoot.defaultLayout
    }
}
