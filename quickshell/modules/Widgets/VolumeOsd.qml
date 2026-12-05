import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Slim floating bottom-center OSD pill shown briefly when volume or mute changes (unmaps cleanly when idle).
PanelWindow {
    id: osdWindow

    required property var modelData
    screen: modelData

    readonly property real screenScale: root.screenScaleFor(modelData)
    readonly property bool isFocusedScreen: {
        const focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : root.mainScreenName;
        return modelData && modelData.name === focused;
    }

    property bool osdShown: false
    property int currentPct: 0
    property bool currentMuted: false
    property bool _primed: false

    readonly property var sinkAudio: (root.audioSink && root.audioSink.audio) ? root.audioSink.audio : null
    readonly property real liveVol: sinkAudio ? sinkAudio.volume : -1
    readonly property bool liveMuted: sinkAudio ? !!sinkAudio.muted : false

    function _triggerOsd() {
        if (!osdWindow._primed || !osdWindow.isFocusedScreen) return;
        const pct = Math.round(Math.max(0, Math.min(1.5, osdWindow.liveVol)) * 100);
        osdWindow.currentPct = pct;
        osdWindow.currentMuted = osdWindow.liveMuted;
        osdWindow.osdShown = true;
        hideTimer.restart();
    }

    onLiveVolChanged: {
        if (liveVol < 0) return;
        if (!_primed) {
            _primed = true;
            return;
        }
        _triggerOsd();
    }
    onLiveMutedChanged: {
        if (!_primed) return;
        _triggerOsd();
    }

    Timer {
        id: hideTimer
        interval: 1550
        repeat: false
        onTriggered: osdWindow.osdShown = false
    }

    visible: root.isHyprland && (osdShown || osdPill.opacity > 0.01)
    anchors { bottom: true; left: true; right: true }
    margins.bottom: Math.round(52 / screenScale)
    implicitHeight: Math.round(44 / screenScale)

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-volume-osd"
    color: "transparent"

    // Strictly click-through so OSD never intercepts pointer events.
    mask: Region {}

    Rectangle {
        id: osdPill
        anchors.centerIn: parent
        width: Math.round(230 / osdWindow.screenScale)
        height: Math.round(38 / osdWindow.screenScale)
        radius: height / 2
        color: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.10, 0.11, 0.16, 0.92)
        border.width: 1
        border.color: osdWindow.currentMuted
            ? (root.vibe ? root.vibe.danger : "#f38ba8")
            : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55))

        opacity: osdWindow.osdShown ? 1.0 : 0.0
        scale: osdWindow.osdShown ? 1.0 : 0.92
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Math.round(14 / osdWindow.screenScale)
                rightMargin: Math.round(14 / osdWindow.screenScale)
            }
            spacing: Math.round(10 / osdWindow.screenScale)

            Icon {
                icon: osdWindow.currentMuted
                    ? "volume_off"
                    : (osdWindow.currentPct === 0 ? "volume_mute" : (osdWindow.currentPct < 45 ? "volume_down" : "volume_up"))
                font.pixelSize: Math.round(18 / osdWindow.screenScale)
                color: osdWindow.currentMuted
                    ? (root.vibe ? root.vibe.danger : "#f38ba8")
                    : (root.vibe ? root.vibe.accent : "#8EA6FF")
            }

            // Slim pill progress bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(6 / osdWindow.screenScale)
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.14)
                clip: true

                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: parent.width * Math.max(0, Math.min(1, osdWindow.currentPct / 100.0))
                    radius: height / 2
                    color: osdWindow.currentMuted
                        ? (root.vibe ? root.vibe.danger : "#f38ba8")
                        : (root.vibe ? root.vibe.accent : "#8EA6FF")
                    Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                }
            }

            Text {
                text: osdWindow.currentMuted ? "MUTE" : (osdWindow.currentPct + "%")
                Layout.preferredWidth: Math.round(36 / osdWindow.screenScale)
                horizontalAlignment: Text.AlignRight
                font.pixelSize: Math.round(11 / osdWindow.screenScale)
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: osdWindow.currentMuted
                    ? (root.vibe ? root.vibe.danger : "#f38ba8")
                    : (root.vibe ? root.vibe.text : "#F5F3F7")
            }
        }
    }
}
