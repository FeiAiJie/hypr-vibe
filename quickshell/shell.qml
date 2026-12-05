import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import QtQuick
import "modules/bar"
import "modules/Widgets"
import "modules/Widgets/base"

ShellRoot {
    id: root

    // Detects whether this Quickshell instance is running under Hyprland.
    readonly property bool isHyprland: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""

    // Compass azimuth (degrees) that the physical monitor faces for solar glint lighting.
    readonly property real screenFacingAzimuth: 180.0

    // Shared hardware audio sink and source resolution across all widgets.
    property string realSinkName: ""
    property string realSourceName: ""

    // Resolved PipeWire sink and source nodes updated on identity change.
    property var audioSink: null
    property var audioSource: null

    function _findAudioNode(name, wantSink) {
        const vals = Pipewire.nodes.values
        for (let i = 0; i < vals.length; i++) {
            if (vals[i] && vals[i].name === name && vals[i].isSink === wantSink) return vals[i]
        }
        return null
    }

    function _resolveAudioNodes() {
        const newSink   = root._findAudioNode(root.realSinkName, true)
        const newSource = root._findAudioNode(root.realSourceName, false)
        if (newSink   !== root.audioSink)   root.audioSink   = newSink
        if (newSource !== root.audioSource) root.audioSource = newSource
    }

    onRealSinkNameChanged:   _resolveAudioNodes()
    onRealSourceNameChanged: _resolveAudioNodes()
    Connections {
        target: Pipewire.nodes
        function onValuesChanged() { root._resolveAudioNodes() }
    }

    PwObjectTracker { objects: root.audioSink   ? [root.audioSink]   : [] }
    PwObjectTracker { objects: root.audioSource ? [root.audioSource] : [] }

    // Forces immediate re-resolution of active hardware audio endpoints.
    function refreshAudioEndpoints() {
        realSinkQuery.running   = false; realSinkQuery.running   = true
        realSourceQuery.running = false; realSourceQuery.running = true
    }

    Process {
        id: realSinkQuery
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "resolve-endpoint", "sink"]
        running: true
        stdout: StdioCollector { onStreamFinished: root.realSinkName = text.trim() }
    }
    Process {
        id: realSourceQuery
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "resolve-endpoint", "source"]
        running: true
        stdout: StdioCollector { onStreamFinished: root.realSourceName = text.trim() }
    }
    Socket {
        id: audioEndpointSubscribe
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/pactl-relay.sock"
        connected: true
        onConnectedChanged: {
            if (!connected) reconnectTimer.restart()
        }
        parser: SplitParser {
            onRead: (line) => {
                if (line.includes(" sink ")) sinkRefreshDebounce.restart()
                if (line.includes(" source ")) sourceRefreshDebounce.restart()
            }
        }
    }
    Timer {
        id: sinkRefreshDebounce
        interval: 100
        onTriggered: { realSinkQuery.running = false; realSinkQuery.running = true }
    }
    Timer {
        id: sourceRefreshDebounce
        interval: 100
        onTriggered: { realSourceQuery.running = false; realSourceQuery.running = true }
    }
    Timer {
        id: reconnectTimer
        interval: 1000
        onTriggered: audioEndpointSubscribe.connected = true
    }

    VibeColors {
        id: liveColors
    }

    BluetoothState {
        id: btState
    }
    property alias bt: btState

    NetworkState {
        id: netState
    }
    property alias net: netState

    WorkspaceState {
        id: wsState
    }
    property alias ws: wsState

    WorkspaceWheelData {
        id: workspaceWheelData
    }
    property alias workspaceWheelData: workspaceWheelData

    // Checks whether any connected monitor's active workspace shows widgetId.
    function _anyScreenNeedsWidget(widgetId) {
        if (!root.widgetLayout || !root.ws) return false
        const _cfg = root.widgetLayout.config
        const _ws = root.ws.byScreen
        const screens = Quickshell.screens
        for (let i = 0; i < screens.length; i++) {
            if (root.widgetLayout.isEnabledFor(widgetId, screens[i])) return true
        }
        return false
    }

    SystemMonitorState {
        id: sysMonitorState
        usageActive: root._anyScreenNeedsWidget("system-usage")
        tempsActive: root._anyScreenNeedsWidget("system-temps")
        storageActive: root._anyScreenNeedsWidget("system-storage")
    }
    property alias sysMonitor: sysMonitorState

    PluginRegistry {
        id: pluginRegistry
    }
    property alias plugins: pluginRegistry

    BarLayoutConfig {
        id: barLayoutConfig
    }
    property alias barLayout: barLayoutConfig

    CavaState {
        id: cavaState
        enabled: barLayoutConfig.visualizerMode !== "off"
    }
    property alias cava: cavaState

    TimeSettingsState {
        id: timeSettingsState
    }
    property alias timeSettings: timeSettingsState
    readonly property bool use24Hour: timeSettingsState.use24Hour
    function formatClock(d) { return timeSettingsState.formatTime(d); }
    function formatClockDigits(d) { return timeSettingsState.formatTimeDigits(d); }

    ProfileState {
        id: profileState
    }
    property alias profile: profileState

    WidgetLayoutConfig {
        id: widgetLayoutConfig
    }
    property alias widgetLayout: widgetLayoutConfig

    NetworkStatusState {
        id: networkStatusState
        active: root._anyScreenNeedsWidget("network-status")
    }
    property alias netStatus: networkStatusState

    ImeState {
        id: imeState
    }
    property alias ime: imeState

    // Global focused-window usage tracker shared across screens.
    AppUsageState {
        id: appUsageState
    }
    property alias appUsage: appUsageState

    // Global sharp-corners toggle persisted to ~/.cache/sharp_corners.
    property bool sharpCorners: false
    readonly property string sharpCornersPath: Quickshell.env("HOME") + "/.cache/sharp_corners"
    property bool _sharpCornersLoading: true
    property bool _sharpCornersDirty: false
    Process {
        id: sharpCornersReader
        command: ["cat", root.sharpCornersPath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.sharpCorners = (text.trim() === "1");
                root._sharpCornersLoading = false;
            }
        }
    }
    Process {
        id: sharpCornersWriter
        onExited: (code) => {
            if (root._sharpCornersDirty) {
                root._sharpCornersDirty = false;
                root._flushSharpCorners();
                return;
            }
            if (code === 0 && root.isHyprland) {
                sharpCornersReload.running = false;
                sharpCornersReload.running = true;
            }
        }
    }
    Process {
        id: sharpCornersReload
        command: ["hyprctl", "reload"]
    }
    // Atomically persists sharpCorners and reloads Hyprland on completion.
    function _flushSharpCorners() {
        if (sharpCornersWriter.running) {
            root._sharpCornersDirty = true;
            return;
        }
        const path = root.sharpCornersPath;
        const tmpPath = path + ".tmp";
        const value = root.sharpCorners ? "1" : "0";
        sharpCornersWriter.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$3\")\" && printf '%s' \"$1\" > \"$2\" && mv \"$2\" \"$3\"",
            "_", value, tmpPath, path
        ];
        sharpCornersWriter.running = true;
    }
    onSharpCornersChanged: {
        if (!root._sharpCornersLoading) root._flushSharpCorners();
    }

    property QtObject vibe: QtObject {
        readonly property bool isNight: liveColors.state.endsWith("-night") || liveColors.state.endsWith("-evening") || liveColors.state === "night"
        readonly property bool matugenActive: liveColors.matugenActive
        readonly property string matugenScheme: liveColors.matugenScheme
        readonly property string matugenMode: liveColors.matugenMode
        readonly property string matugenWallpaper: liveColors.matugenWallpaper
        readonly property var matugenWallpapers: liveColors.matugenWallpapers
        readonly property var matugenWorkspaceWallpapers: liveColors.matugenWorkspaceWallpapers
        readonly property var matugenWorkspaceColors: liveColors.matugenWorkspaceColors
        readonly property var matugenColors: liveColors.matugenColors
        property string state: liveColors.state
        readonly property string weatherState: liveColors._vibeState

        property color background: liveColors.bg
        property color accent:     liveColors.accent
        property color accentSecondary: liveColors.timeAccent
        property bool  mediaPlaying: liveColors.mediaPlaying
        property real  mediaBlendWeight: liveColors.mediaBlendWeight

        // Frosted-glass surface color tokens derived from vibe bg and accent.
        property color surface: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.6 + a.r * 0.12 + 0.04),
                           Math.min(1.0, b.g * 1.6 + a.g * 0.12 + 0.04),
                           Math.min(1.0, b.b * 1.6 + a.b * 0.12 + 0.04), 0.62);
        }
        property color surfaceVariant: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.8 + a.r * 0.18 + 0.08),
                           Math.min(1.0, b.g * 1.8 + a.g * 0.18 + 0.08),
                           Math.min(1.0, b.b * 1.8 + a.b * 0.18 + 0.08), 0.68);
        }
        // High-opacity popup surface for foreground legibility over wallpaper.
        property color surfaceOpaque: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.8 + a.r * 0.18 + 0.08),
                           Math.min(1.0, b.g * 1.8 + a.g * 0.18 + 0.08),
                           Math.min(1.0, b.b * 1.8 + a.b * 0.18 + 0.08), 0.92);
        }
        // Alpha-tiered surfaces for desktop widgets, OSDs, and menus.
        property color surfaceWidget: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.6 + a.r * 0.12 + 0.04),
                           Math.min(1.0, b.g * 1.6 + a.g * 0.12 + 0.04),
                           Math.min(1.0, b.b * 1.6 + a.b * 0.12 + 0.04), 0.35);
        }
        property color surfaceOsd: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.8 + a.r * 0.18 + 0.08),
                           Math.min(1.0, b.g * 1.8 + a.g * 0.18 + 0.08),
                           Math.min(1.0, b.b * 1.8 + a.b * 0.18 + 0.08), 0.72);
        }
        property color surfaceMenu: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.8 + a.r * 0.18 + 0.08),
                           Math.min(1.0, b.g * 1.8 + a.g * 0.18 + 0.08),
                           Math.min(1.0, b.b * 1.8 + a.b * 0.18 + 0.08), 0.94);
        }
        property color overlay: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.4 + a.r * 0.12),
                           Math.min(1.0, b.g * 1.4 + a.g * 0.12),
                           Math.min(1.0, b.b * 1.4 + a.b * 0.12), 0.70);
        }
        property color border: {
            const a = liveColors.accent;
            return Qt.rgba(a.r, a.g, a.b, 0.40);
        }
        property color accentBorder: {
            const a = liveColors.accent;
            return Qt.rgba(a.r, a.g, a.b, 0.50);
        }
        property color accentMuted: {
            const a = liveColors.accent;
            return Qt.rgba(a.r, a.g, a.b, 0.10);
        }

        // Top highlight and bottom shade tokens used by GlassSheen overlays.
        property color sheenHighlight: Qt.rgba(1, 1, 1, 0.10)
        property color sheenShadow: Qt.rgba(0, 0, 0, 0.10)

        // Progressive container surface depth ladder derived from vibe colors.
        property color surfaceContainerLowest: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.2 + a.r * 0.05),
                           Math.min(1.0, b.g * 1.2 + a.g * 0.05),
                           Math.min(1.0, b.b * 1.2 + a.b * 0.05), 0.60);
        }
        property color surfaceContainerLow: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.4 + a.r * 0.08),
                           Math.min(1.0, b.g * 1.4 + a.g * 0.08),
                           Math.min(1.0, b.b * 1.4 + a.b * 0.08), 0.64);
        }
        property color surfaceContainer: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.6 + a.r * 0.12 + 0.04),
                           Math.min(1.0, b.g * 1.6 + a.g * 0.12 + 0.04),
                           Math.min(1.0, b.b * 1.6 + a.b * 0.12 + 0.04), 0.68);
        }
        property color surfaceContainerHigh: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 1.8 + a.r * 0.16 + 0.06),
                           Math.min(1.0, b.g * 1.8 + a.g * 0.16 + 0.06),
                           Math.min(1.0, b.b * 1.8 + a.b * 0.16 + 0.06), 0.74);
        }
        property color surfaceContainerHighest: {
            const b = liveColors.bg; const a = liveColors.accent;
            return Qt.rgba(Math.min(1.0, b.r * 2.0 + a.r * 0.20 + 0.08),
                           Math.min(1.0, b.g * 2.0 + a.g * 0.20 + 0.08),
                           Math.min(1.0, b.b * 2.0 + a.b * 0.20 + 0.08), 0.80);
        }

        property color accentSecondaryBorder: {
            const a = liveColors.timeAccent;
            return Qt.rgba(a.r, a.g, a.b, 0.60);
        }

        // Primary and muted foreground text colors.
        property color text: liveColors.fg
        property color textMuted: {
            const f = liveColors.fg;
            return Qt.rgba(f.r * 0.75, f.g * 0.75, f.b * 0.75, 1.0);
        }

        // Semantic status colors independent of the active vibe palette.
        property color danger:  "#f38ba8"
        property color warning: "#f9e2af"
        property color success: "#a6e3a1"

        // Translucent hover and active interaction state overlays.
        property color hoverOverlay:  Qt.rgba(1, 1, 1, 0.08)
        property color activeOverlay: Qt.rgba(1, 1, 1, 0.16)

        property string fontMono:    "JetBrainsMono Nerd Font Mono"
        property string fontBody:    liveColors.fontBody
        property string fontHeading: liveColors.fontHeading
        property int    iconWeight:  liveColors.iconWeight
        property int    iconFill:    liveColors.iconFill
        property int    iconGrade:   liveColors.iconGrade
        // Monospace font alias retained for existing widget call sites.
        property string fontFamily:  fontMono
    }

    // Material 3 animation easing curves and standard durations.
    property QtObject easing: QtObject {
        readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
        readonly property list<real> standardAccel: [0.3, 0, 1, 1, 1, 1]
        readonly property int standardAccelTime: 200
        readonly property list<real> standardDecel: [0, 0, 0, 1, 1, 1]
        readonly property int standardDecelTime: 250
        readonly property int standardTime: 300
    }

    // Geometry-based monitor role resolution across hotplugs.
    property var mainScreen: null
    property var secondaryScreen: null
    property var panelScreen: null
    property var rightmostScreen: null
    readonly property string mainScreenName: mainScreen ? mainScreen.name : ""
    readonly property string secondaryScreenName: secondaryScreen ? secondaryScreen.name : ""
    readonly property bool multiMonitor: secondaryScreen !== null

    function _normalScreenList() {
        return Quickshell.screens.filter(s => s.name.indexOf("HEADLESS") !== 0);
    }

    function _resolveMainScreen() {
        const list = root._normalScreenList();
        if (list.length === 0) return null;
        let best = list[0];
        for (let i = 1; i < list.length; i++) {
            const s = list[i];
            const bestPixels = best.width * best.height;
            const sPixels = s.width * s.height;
            if (sPixels > bestPixels || (sPixels === bestPixels && s.x < best.x)) best = s;
        }
        return best;
    }

    property bool _screensPending: true

    function _refreshScreens() {
        const list = root._normalScreenList();
        if (list.length === 0) {
            root._screensPending = true;
            return;
        }
        const best = root._resolveMainScreen();
        let secondary = null;
        for (let i = 0; i < list.length; i++) {
            if (list[i] !== best) { secondary = list[i]; break; }
        }
        if (best.width <= 0 || best.height <= 0) {
            root._screensPending = true;
            return;
        }
        if (secondary && (secondary.width <= 0 || secondary.height <= 0)) {
            root._screensPending = true;
            return;
        }
        root._screensPending = false;
        root.mainScreen = best;
        root.secondaryScreen = secondary;
        root.panelScreen = secondary || root.mainScreen;

        let rightmost = list[0];
        for (let j = 1; j < list.length; j++) {
            if (list[j].x > rightmost.x) rightmost = list[j];
        }
        root.rightmostScreen = rightmost;
    }

    Connections {
        target: Quickshell
        function onScreensChanged() { root._refreshScreens(); }
    }

    // Retries screen discovery until all monitor geometries are populated.
    Timer {
        id: panelScreenRetry
        interval: 250
        repeat: true
        running: root._screensPending
        onTriggered: root._refreshScreens()
    }

    // Computes physical-density-normalized bar height and inverse screenScale.
    readonly property real barTargetMM: 34 / 3.1882352941176473
    function barHeightFor(screen) {
        if (!screen || !screen.physicalPixelDensity || screen.physicalPixelDensity <= 0) return 34;
        return Math.round(root.barTargetMM * screen.physicalPixelDensity);
    }
    function screenScaleFor(screen) {
        const bh = root.barHeightFor(screen);
        return bh > 0 ? 48 / bh : 1.0;
    }

    // Returns the configured bar edge for the given monitor.
    function barEdgeFor(screen) {
        return screen ? root.barLayout.positionFor(screen.name) : "top";
    }

    // Shared UI overlay, popup, and fullscreen state.
    property string trayPopupId:      ""
    property var    trayPopupScreen:  null
    property real   trayPopupX:       0
    property real   trayPopupY:       0
    property bool   sidePanelOpen:    false
    property int    sidePanelActiveTab: 0
    property bool   powerConfirmOpen: false
    property var    powerConfirmPending: null
    property string activePanel:      ""
    property bool   mainScreenFullscreen: false
    property bool   anyScreenFullscreen:  false

    // Excludes virtual HEADLESS-* outputs so desktop bars and widgets only render on physical displays.
    readonly property var normalScreens: Quickshell.screens.filter(s => s.name.indexOf("HEADLESS") !== 0)

    property int _mainScreenId: -1
    property int _mainActiveWorkspaceId: -1
    property var _activeWorkspaceIds: ({})

    onPowerConfirmOpenChanged: {
        if (root.powerConfirmOpen) root.closeAllOverlays("power");
    }

    // Closes competing exclusive overlays and popups except the named surface.
    function closeAllOverlays(except) {
        if (except !== "tray") root.trayPopupId = "";
        if (except !== "power") root.powerConfirmOpen = false;
        if (except !== "controlpanel") {
            const cInst = controlPanelVariants.instances;
            for (let i = 0; i < cInst.length; i++) cInst[i].panelOpen = false;
        }
        if (except !== "screenshot") {
            const sInst = screenshotDialogVariants.instances;
            for (let i = 0; i < sInst.length; i++) sInst[i].shotOpen = false;
        }
    }

    // Resolves main monitor ID and active workspace, then checks fullscreen.
    Process {
        id: monitorIdQuery
        command: ["hyprctl", "-j", "monitors"]
        running: root.isHyprland
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const mons = JSON.parse(text);
                    let found = null;
                    const activeMap = {};
                    let hasAny = false;
                    for (let i = 0; i < mons.length; i++) {
                        if (mons[i].activeWorkspace && mons[i].activeWorkspace.id !== undefined) {
                            activeMap[mons[i].activeWorkspace.id] = true;
                            hasAny = true;
                        }
                        if (mons[i].name === root.mainScreenName) {
                            found = mons[i];
                        }
                    }
                    root._mainScreenId = found ? found.id : -1;
                    root._mainActiveWorkspaceId = (found && found.activeWorkspace) ? found.activeWorkspace.id : -1;
                    root._activeWorkspaceIds = activeMap;
                    if (hasAny) {
                        wsFullscreenQuery.running = false;
                        wsFullscreenQuery.running = true;
                    } else {
                        root.mainScreenFullscreen = false;
                        root.anyScreenFullscreen = false;
                    }
                } catch (e) {
                    root.mainScreenFullscreen = false;
                    root.anyScreenFullscreen = false;
                }
            }
        }
    }

    // Checks fullscreen state across active workspaces on all monitors.
    Process {
        id: wsFullscreenQuery
        command: ["hyprctl", "-j", "workspaces"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    let mainFs = false;
                    let anyFs = false;
                    for (let i = 0; i < list.length; i++) {
                        const ws = list[i];
                        if (!ws.hasfullscreen) continue;
                        if (ws.id === root._mainActiveWorkspaceId) mainFs = true;
                        if (root._activeWorkspaceIds[ws.id]) anyFs = true;
                    }
                    root.mainScreenFullscreen = mainFs;
                    root.anyScreenFullscreen = anyFs;
                } catch (e) {
                    root.mainScreenFullscreen = false;
                    root.anyScreenFullscreen = false;
                }
            }
        }
    }

    Connections {
        target: root
        function onMainScreenNameChanged() {
            if (root.isHyprland) {
                monitorIdQuery.running = false;
                monitorIdQuery.running = true;
            }
        }
    }

    // Shared Hyprland IPC event stream broadcast to bar and widget consumers.
    signal hyprEvent(string line)

    Socket {
        id: hyprEventListener
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket2.sock"
        connected: root.isHyprland
        onConnectedChanged: if (!connected && root.isHyprland) hyprEventRestart.restart()
        parser: SplitParser {
            onRead: (line) => {
                root.hyprEvent(line);
                if (line.startsWith("fullscreen>>") || line.startsWith("activewindow>>") || line.startsWith("workspace>>")) {
                    monitorIdQuery.running = false;
                    monitorIdQuery.running = true;
                }
            }
        }
    }
    Timer {
        id: hyprEventRestart
        interval: 2000
        onTriggered: hyprEventListener.connected = true
    }

    property alias notifPopups: notifPopups

    NotificationServer {
        id: notifServer
        keepOnReload: true
        actionsSupported: true
        bodyMarkupSupported: true
        imageSupported: false

        onNotification: (notif) => {
            notif.tracked = true;
            notifPopups.receiveNotification(notif);
        }
    }

    NotificationPopups {
        id: notifPopups
    }

    // Per-workspace desktop widget drag/unlock state for the current session.
    property var widgetDragModeByWorkspace: ({})
    function isWorkspaceUnlocked(ws) {
        return !!widgetDragModeByWorkspace[ws];
    }
    function toggleWorkspaceLock(ws) {
        if (ws === undefined || ws === null) return;
        const copy = Object.assign({}, widgetDragModeByWorkspace);
        copy[ws] = !copy[ws];
        widgetDragModeByWorkspace = copy;
    }

    // Selected desktop widget ID and screen driving WidgetManageDialog.
    property string selectedWidgetId: ""
    property var selectedWidgetScreen: null

    IpcHandler {
        target: "widget"
        function toggleDrag(): void {
            const ws = (root.ws && root.mainScreen) ? root.ws.byScreen[root.mainScreen.name] : undefined;
            root.toggleWorkspaceLock(ws);
        }
        function toggleDragOn(screenName: string): void {
            const name = (screenName && screenName.length > 0) ? screenName : (root.mainScreen ? root.mainScreen.name : "");
            const ws = (root.ws && name) ? root.ws.byScreen[name] : undefined;
            root.toggleWorkspaceLock(ws);
        }
    }

    // Toggles ControlPanel on the target screen and closes competing overlays.
    function toggleControlPanelFor(targetScreen) {
        const instances = controlPanelVariants.instances;
        let opening = false;
        for (let i = 0; i < instances.length; i++) {
            if (instances[i].screen === targetScreen && !instances[i].panelOpen) opening = true;
        }
        if (opening) root.closeAllOverlays("controlpanel");
        for (let i = 0; i < instances.length; i++) {
            instances[i].panelOpen = (instances[i].screen === targetScreen) ? opening : false;
        }
    }

    // Opens ControlPanel directly to a named section (and optional appearance sub-tab).
    function openControlPanelSection(targetScreen, sectionId, subTab) {
        if (!subTab && (sectionId === "theme" || sectionId === "wallpaper" || sectionId === "display")) {
            subTab = sectionId;
            sectionId = "appearance";
        }
        const instances = controlPanelVariants.instances;
        let alreadyOnSection = false;
        for (let i = 0; i < instances.length; i++) {
            const sameTab = !subTab || sectionId !== "appearance" || instances[i].appearanceTab === subTab;
            if (instances[i].screen === targetScreen && instances[i].panelOpen && instances[i].activeSection === sectionId && sameTab) {
                alreadyOnSection = true;
            }
        }
        if (alreadyOnSection) {
            for (let i = 0; i < instances.length; i++) instances[i].panelOpen = false;
            return;
        }
        root.closeAllOverlays("controlpanel");
        for (let i = 0; i < instances.length; i++) {
            if (instances[i].screen === targetScreen) {
                instances[i].activeSection = sectionId;
                if (sectionId === "appearance" && subTab) instances[i].appearanceTab = subTab;
                instances[i].panelOpen = true;
            } else {
                instances[i].panelOpen = false;
            }
        }
    }

    // Opens ControlPanel inline fuzzy search on the target screen (toggles closed if active).
    function toggleCommandPaletteFor(targetScreen, initialPrefix) {
        const scr = targetScreen || root.mainScreen;
        const instances = controlPanelVariants.instances;
        let alreadySearching = false;
        for (let i = 0; i < instances.length; i++) {
            if (instances[i].screen === scr && instances[i].panelOpen && instances[i].showingSearch && !initialPrefix) {
                alreadySearching = true;
            }
        }
        if (alreadySearching) {
            for (let i = 0; i < instances.length; i++) instances[i].panelOpen = false;
            return;
        }
        root.closeAllOverlays("controlpanel");
        for (let i = 0; i < instances.length; i++) {
            if (instances[i].screen === scr) {
                instances[i].panelOpen = true;
                instances[i].openSearch(initialPrefix || "");
            } else {
                instances[i].panelOpen = false;
            }
        }
    }

    // Opens the ScreenshotDialog on a specific screen.
    function openScreenshotOn(targetScreen) {
        const scr = targetScreen || root.mainScreen;
        root.closeAllOverlays("screenshot");
        const instances = screenshotDialogVariants.instances;
        for (let i = 0; i < instances.length; i++) {
            instances[i].shotOpen = (instances[i].screen === scr);
        }
    }

    // Resolves whichever normal screen currently has Hyprland monitor focus.
    function _focusedNormalScreen() {
        const fname = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        const list = root.normalScreens || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === fname) return list[i];
        }
        return root.mainScreen || (list.length > 0 ? list[0] : null);
    }

    IpcHandler {
        target: "commandpalette"
        function toggle(): void {
            root.toggleCommandPaletteFor(root._focusedNormalScreen(), "");
        }
        function open(): void {
            const scr = root._focusedNormalScreen();
            root.closeAllOverlays("controlpanel");
            const instances = controlPanelVariants.instances;
            for (let i = 0; i < instances.length; i++) {
                if (instances[i].screen === scr) {
                    instances[i].panelOpen = true;
                    instances[i].openSearch("");
                } else {
                    instances[i].panelOpen = false;
                }
            }
        }
        function openWith(prefix: string): void {
            const scr = root._focusedNormalScreen();
            root.closeAllOverlays("controlpanel");
            const instances = controlPanelVariants.instances;
            for (let i = 0; i < instances.length; i++) {
                if (instances[i].screen === scr) {
                    instances[i].panelOpen = true;
                    instances[i].openSearch(prefix || "");
                } else {
                    instances[i].panelOpen = false;
                }
            }
        }
        function close(): void {
            const instances = controlPanelVariants.instances;
            for (let i = 0; i < instances.length; i++) {
                instances[i].clearSearch();
                instances[i].panelOpen = false;
            }
        }
    }

    IpcHandler {
        target: "controlpanel"
        function toggle(): void {
            root.toggleControlPanelFor(root.mainScreen);
        }
        function openSection(sectionId: string): void {
            root.openControlPanelSection(root.mainScreen, sectionId);
        }
    }

    // Legacy traypopup IPC redirected cleanly to ControlPanel sections.
    function _sectionForPluginId(pluginId) {
        if (pluginId === "omarchy.arch-logo") return "usage";
        if (pluginId === "omarchy.volume") return "audio";
        if (pluginId === "omarchy.network" || pluginId === "omarchy.bluetooth") return "connections";
        if (pluginId === "omarchy.power") return "power";
        if (pluginId === "omarchy.profile-avatar") return "profile";
        if (pluginId === "omarchy.notifications") return "notifications";
        if (pluginId === "omarchy.ime") return "ime";
        if (pluginId === "omarchy.hourly") return "weather";
        if (pluginId === "omarchy.weather") return (root.vibe && root.vibe.matugenActive) ? "appearance" : "weather";
        if (pluginId === "omarchy.clock") return "timelocation";
        if (pluginId === "omarchy.workspaces") return "spaces";
        return "appdrawer";
    }

    IpcHandler {
        target: "traypopup"
        function open(pluginId: string, x: string): void {
            root.openControlPanelSection(root.mainScreen, root._sectionForPluginId(pluginId));
        }
        function toggle(pluginId: string, x: string): void {
            root.openControlPanelSection(root.mainScreen, root._sectionForPluginId(pluginId));
        }
        function close(): void {
            root.closeAllOverlays("");
        }
    }

    // Per-monitor wallpaper background layer.
    Variants {
        id: wallpaperVariants
        model: root.normalScreens
        delegate: Wallpaper {}
    }

    // Per-monitor weather precipitation background overlay.
    Variants {
        id: precipitationVariants
        model: root.normalScreens
        delegate: PrecipitationOverlay {}
    }

    // Per-monitor bottom spectral audio visualizer (auto-pauses on silence & fullscreen gaming).
    Variants {
        id: spectralVisualizerVariants
        model: root.normalScreens
        delegate: SpectralVisualizer {}
    }

    // Watches cursor coordinates written by Super+Space keybind and opens ControlPanel App Drawer.
    Process {
        id: launcherToggleWatcher
        command: [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && touch \"$1\" && exec tail -n 0 -F \"$1\"",
            "_", Quickshell.env("HOME") + "/.cache/launcher_toggle"
        ]
        running: root.isHyprland
        onRunningChanged: if (!running && root.isHyprland) launcherWatcherRestart.restart()
        stdout: SplitParser {
            onRead: (line) => {
                const parts = line.split(",").map(s => parseInt(s.trim(), 10));
                const cx = parts[0], cy = parts[1];
                const screens = Quickshell.screens;

                let targetScreen = root.mainScreen || (screens.length > 0 ? screens[0] : null);
                if (!isNaN(cx) && !isNaN(cy)) {
                    for (let i = 0; i < screens.length; i++) {
                        const s = screens[i];
                        if (cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height) {
                            targetScreen = s;
                            break;
                        }
                    }
                }
                root.openControlPanelSection(targetScreen, "appdrawer");
            }
        }
    }
    Timer {
        id: launcherWatcherRestart
        interval: 2000
        onTriggered: launcherToggleWatcher.running = true
    }

    // Per-monitor ControlPanel overlay.
    Variants {
        id: controlPanelVariants
        model: root.normalScreens
        delegate: ControlPanel {
            screenScale: root.screenScaleFor(modelData)
            onDismissRequested: { panelOpen = false; }
        }
    }

    // Per-monitor ScreenshotDialog overlay.
    Variants {
        id: screenshotDialogVariants
        model: root.normalScreens
        delegate: ScreenshotDialog {
            screenScale: root.screenScaleFor(modelData)
            onDismissRequested: { shotOpen = false; }
        }
    }

    IpcHandler {
        target: "screenshot"
        function open(): void {
            const instances = screenshotDialogVariants.instances;
            let opening = false;
            for (let i = 0; i < instances.length; i++) {
                if (instances[i].screen === root.mainScreen && !instances[i].shotOpen) opening = true;
            }
            for (let i = 0; i < instances.length; i++) {
                instances[i].shotOpen = (instances[i].screen === root.mainScreen) ? opening : false;
            }
        }
    }

    // Watches cursor coords written by Print keybinds to toggle screenshots.
    Process {
        id: screenshotToggleWatcher
        command: [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && touch \"$1\" && exec tail -n 0 -F \"$1\"",
            "_", Quickshell.env("HOME") + "/.cache/screenshot_toggle"
        ]
        running: root.isHyprland
        onRunningChanged: if (!running && root.isHyprland) screenshotWatcherRestart.restart()
        stdout: SplitParser {
            onRead: (line) => {
                const parts = line.split(",").map(s => parseInt(s.trim(), 10));
                const cx = parts[0], cy = parts[1];
                const screens = Quickshell.screens;

                let targetScreen = root.mainScreen || (screens.length > 0 ? screens[0] : null);
                if (!isNaN(cx) && !isNaN(cy)) {
                    for (let i = 0; i < screens.length; i++) {
                        const s = screens[i];
                        if (cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height) {
                            targetScreen = s;
                            break;
                        }
                    }
                }

                const instances = screenshotDialogVariants.instances;
                let opening = false;
                for (let i = 0; i < instances.length; i++) {
                    if (instances[i].screen === targetScreen && !instances[i].shotOpen) opening = true;
                }
                for (let i = 0; i < instances.length; i++) {
                    instances[i].shotOpen = (instances[i].screen === targetScreen) ? opening : false;
                }
            }
        }
    }
    Timer {
        id: screenshotWatcherRestart
        interval: 2000
        onTriggered: screenshotToggleWatcher.running = true
    }

    // Modal power confirmation overlay stacked above sibling overlays.
    PowerConfirm {}

    // Per-screen desktop widget loaders gated by WidgetLayoutConfig.
    Variants {
        id: systemUsageWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: systemUsageWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("system-usage", modelData) : false
            sourceComponent: SystemUsageWidget { screen: systemUsageWidgetLoader.modelData }
        }
    }
    Variants {
        id: systemTempsWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: systemTempsWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("system-temps", modelData) : false
            sourceComponent: SystemTempsWidget { screen: systemTempsWidgetLoader.modelData }
        }
    }
    Variants {
        id: systemStorageWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: systemStorageWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("system-storage", modelData) : false
            sourceComponent: SystemStorageWidget { screen: systemStorageWidgetLoader.modelData }
        }
    }
    Variants {
        id: nowPlayingWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: nowPlayingWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("now-playing", modelData) : false
            sourceComponent: NowPlayingWidget { screen: nowPlayingWidgetLoader.modelData }
        }
    }
    Variants {
        id: timeWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: timeWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("time", modelData) : false
            sourceComponent: TimeWidget { screen: timeWidgetLoader.modelData }
        }
    }
    Variants {
        id: calendarWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: calendarWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("calendar", modelData) : false
            sourceComponent: CalendarWidget { screen: calendarWidgetLoader.modelData }
        }
    }
    Variants {
        id: weatherWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: weatherWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("weather", modelData) : false
            sourceComponent: WeatherStatusWidget { screen: weatherWidgetLoader.modelData }
        }
    }
    Variants {
        id: archNoteWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: archNoteWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("archnote", modelData) : false
            sourceComponent: ArchNoteWidget { screen: archNoteWidgetLoader.modelData }
        }
    }
    Variants {
        id: appUsageWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: appUsageWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("app-usage", modelData) : false
            sourceComponent: AppUsageWidget { screen: appUsageWidgetLoader.modelData }
        }
    }
    Variants {
        id: calculatorWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: calculatorWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("calculator", modelData) : false
            sourceComponent: CalculatorWidget { screen: calculatorWidgetLoader.modelData }
        }
    }
    Variants {
        id: coffeeTimerWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: coffeeTimerWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("coffee-timer", modelData) : false
            sourceComponent: CoffeeTimerWidget { screen: coffeeTimerWidgetLoader.modelData }
        }
    }
    Variants {
        id: networkStatusWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: networkStatusWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("network-status", modelData) : false
            sourceComponent: NetworkStatusWidget { screen: networkStatusWidgetLoader.modelData }
        }
    }
    Variants {
        id: flashcardWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: flashcardWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("flashcard", modelData) : false
            sourceComponent: FlashcardWidget { screen: flashcardWidgetLoader.modelData }
        }
    }
    Variants {
        id: lyricsWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: lyricsWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("lyrics", modelData) : false
            sourceComponent: LyricsWidget { screen: lyricsWidgetLoader.modelData }
        }
    }
    Variants {
        id: quickTogglesWidgetVariants
        model: root.normalScreens
        delegate: Loader {
            id: quickTogglesWidgetLoader
            required property var modelData
            active: root.widgetLayout ? root.widgetLayout.isEnabledFor("quick-toggles", modelData) : false
            sourceComponent: QuickTogglesWidget { screen: quickTogglesWidgetLoader.modelData }
        }
    }

    // Per-screen widget picker shown while its monitor workspace is unlocked.
    Variants {
        id: widgetPickerVariants
        model: root.normalScreens
        delegate: WidgetPicker {}
    }

    // Per-screen floating dialog managing the selected desktop widget.
    Variants {
        id: widgetManageDialogVariants
        model: root.normalScreens
        delegate: WidgetManageDialog {}
    }

    Variants {
        id: barVariants
        model: root.normalScreens
        delegate: Scope {
            id: barWrapper
            // Screen injected once by Variants per monitor.
            required property var modelData
            readonly property string edge: root.barEdgeFor(modelData)
            readonly property bool vertical: edge === "left" || edge === "right"

            // Recreates the bar PanelWindow when switching horizontal/vertical.
            Loader {
                id: barLoader
                active: true
                sourceComponent: barWindowComponent
            }
            onVerticalChanged: {
                barLoader.active = false;
                Qt.callLater(() => { barLoader.active = true; });
            }

            Component {
                id: barWindowComponent
                PanelWindow {
                    id: barWindow
                    property var modelData: barWrapper.modelData
                    screen: modelData

                    readonly property bool isMain: modelData !== null && modelData === root.mainScreen
                    readonly property bool barAllowed: root.barLayout && modelData ? root.barLayout.isBarEnabledFor(modelData.name) : true
                    readonly property bool showBar: barAllowed && (isMain || root.multiMonitor)
                    readonly property string edge: barWrapper.edge
                    readonly property bool vertical: barWrapper.vertical
                    readonly property real baseThickness: root.barHeightFor(modelData)
                    readonly property string _bStyle: root.barLayout ? root.barLayout.barStyle : "hug"
                    readonly property real outerThickness: (_bStyle === "float" || _bStyle === "islands") ? (baseThickness + 8) : baseThickness

                    visible: root.isHyprland && showBar
                    anchors {
                        top: vertical ? true : edge === "top"
                        bottom: vertical ? true : edge === "bottom"
                        left: vertical ? edge === "left" : true
                        right: vertical ? edge === "right" : true
                    }
                    implicitHeight: vertical ? -1 : outerThickness
                    implicitWidth: vertical ? outerThickness : -1
                    color: "transparent"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.namespace: "quickshell-bar"
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                    Loader {
                        anchors.fill: parent
                        active: barWindow.showBar
                        sourceComponent: Component {
                            TopBar {
                                role: barWindow.isMain ? "full" : "compact"
                                screen: barWindow.screen
                                barHeight: barWindow.baseThickness
                                edge: barWindow.edge
                            }
                        }
                    }
                }
            }
        }
    }

    Variants {
        id: workspaceWheelVariants
        model: root.normalScreens
        delegate: WorkspaceWheelOverlay {}
    }

    // Per-monitor slim volume / mute OSD pill (unmaps cleanly when idle).
    Variants {
        id: volumeOsdVariants
        model: root.normalScreens
        delegate: VolumeOsd {}
    }


    IpcHandler {
        target: "workspacewheel"
        function step(delta: string): void {
            const d = parseInt(delta, 10);
            if (isNaN(d)) return;
            // Routes wheel steps to whichever monitor currently has focus.
            const focusedName = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
            for (let i = 0; i < workspaceWheelVariants.instances.length; i++) {
                const inst = workspaceWheelVariants.instances[i];
                if (inst.screen && inst.screen.name === focusedName) inst.stepSelection(d);
            }
        }
        function isFullscreen(): string {
            return root.anyScreenFullscreen ? "1" : "0";
        }
    }

    Component.onCompleted: { _refreshScreens(); }
}
