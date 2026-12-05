import Quickshell
import Quickshell.Io
import QtQuick
import "modules/bar"
import "modules/Widgets"

// Standalone isolated session-lock shell launched via:
//   quickshell -n -p ~/.config/quickshell/lockscreen.qml
// Decoupled from the main desktop shell.qml process so bar/widget crashes
// or post-wake shell restarts never drop or disrupt the session lock.
ShellRoot {
    id: root

    readonly property bool isHyprland: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""
    readonly property bool anyScreenFullscreen: false

    VibeColors {
        id: liveColors
    }

    TimeSettingsState {
        id: timeSettingsState
    }
    property alias timeSettings: timeSettingsState

    BarLayoutConfig {
        id: barLayoutConfig
    }
    property alias barLayout: barLayoutConfig

    CavaState {
        id: cavaState
        enabled: false
    }
    property alias cava: cavaState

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

        property color background: liveColors.bg
        property color accent: liveColors.accent
        property color accentSecondary: liveColors.timeAccent

        property color border: {
            const a = liveColors.accent;
            return Qt.rgba(a.r, a.g, a.b, 0.40);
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
        property color text: liveColors.fg
        property color danger: "#f38ba8"
        property color warning: "#f9e2af"
        property color success: "#a6e3a1"
        property string fontMono: "JetBrainsMono Nerd Font Mono"
        property string fontBody: liveColors.fontBody
        property string fontHeading: liveColors.fontHeading
        property string fontFamily: fontMono
    }

    property QtObject easing: QtObject {
        readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
        readonly property int standardTime: 300
    }

    property var mainScreen: null
    readonly property string mainScreenName: mainScreen ? mainScreen.name : ""

    function _normalScreenList() {
        return Quickshell.screens.filter(s => s.name.indexOf("HEADLESS") !== 0);
    }

    function _resolveMainScreen() {
        const list = root._normalScreenList();
        if (list.length === 0) return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
        let best = list[0];
        for (let i = 1; i < list.length; i++) {
            const s = list[i];
            const bestPixels = best.width * best.height;
            const sPixels = s.width * s.height;
            if (sPixels > bestPixels || (sPixels === bestPixels && s.x < best.x)) best = s;
        }
        return best;
    }

    function _refreshScreens() {
        const best = root._resolveMainScreen();
        if (best) root.mainScreen = best;
    }

    readonly property real barTargetMM: 34 / 3.1882352941176473
    function barHeightFor(screen) {
        if (!screen || !screen.physicalPixelDensity || screen.physicalPixelDensity <= 0) return 34;
        return Math.round(root.barTargetMM * screen.physicalPixelDensity);
    }
    function screenScaleFor(screen) {
        const bh = root.barHeightFor(screen);
        return bh > 0 ? 48 / bh : 1.0;
    }

    Connections {
        target: Quickshell
        function onScreensChanged() { root._refreshScreens(); }
    }

    property bool _wasLocked: false

    LockScreen {
        id: lockScreen
        onLockedChanged: {
            if (locked) {
                root._wasLocked = true;
            } else if (root._wasLocked) {
                Qt.quit();
            }
        }
    }

    Component.onCompleted: {
        root._refreshScreens();
        lockScreen.lock();
    }
}
