import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Full-screen overlay dialog for capturing screen, window, or area screenshots.
PanelWindow {
    id: shotWindow

    visible: root.isHyprland && (shotOpen || shotOpacAnim.running)
    anchors { top: true; bottom: true; left: true; right: true; }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-screenshot"
    WlrLayershell.keyboardFocus: shotOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    required property var modelData
    screen: modelData
    property real screenScale: 1.0
    color: "transparent"

    property bool shotOpen: false
    signal dismissRequested()

    Item {
        id: inputMask
        visible: false
        width: shotOpen ? parent.width : 0
        height: shotOpen ? parent.height : 0
    }
    mask: Region { item: inputMask }
    focusable: shotOpen

    MouseArea { anchors.fill: parent; enabled: shotOpen; onClicked: shotWindow.dismissRequested() }
    onDismissRequested: shotWindow.shotOpen = false

    // Builds a timestamped PNG output path under ~/Pictures.
    function outFile() {
        const d = new Date();
        const pad = (n) => String(n).padStart(2, "0");
        const ts = "" + d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate())
            + "_" + pad(d.getHours()) + "h" + pad(d.getMinutes()) + "m" + pad(d.getSeconds()) + "s";
        return Quickshell.env("HOME") + "/Pictures/" + ts + "_grim.png";
    }

    property var pendingCaptureCmd: null

    Process { id: captureProc }

    // Delays capture briefly so the overlay dismisses before grim reads.
    Timer {
        id: captureDelay
        interval: 150
        repeat: false
        onTriggered: {
            if (!shotWindow.pendingCaptureCmd) return;
            captureProc.running = false;
            captureProc.command = shotWindow.pendingCaptureCmd;
            shotWindow.pendingCaptureCmd = null;
            captureProc.running = true;
        }
    }

    // Dismisses the dialog and schedules capture after compositor redraw.
    function scheduleCapture(cmd) {
        shotWindow.pendingCaptureCmd = cmd;
        shotWindow.dismissRequested();
        captureDelay.restart();
    }

    // Captures the currently focused monitor.
    function captureFullScreen() {
        const mon = shotWindow.screen ? shotWindow.screen.name : "";
        scheduleCapture([
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && " +
            "mon=\"$2\"; [ -n \"$mon\" ] || mon=$(hyprctl monitors -j | jq -r '.[] | select(.focused==true) | .name'); " +
            "[ -n \"$mon\" ] && grim -o \"$mon\" \"$1\" && " +
            "notify-send -i image -- \"Screenshot saved\" \"$1\"",
            "_", outFile(), mon
        ]);
    }

    // Captures all connected outputs into a single image.
    function captureAllMonitors() {
        scheduleCapture([
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && grim \"$1\" && " +
            "notify-send -i image -- \"Screenshot saved\" \"$1\"",
            "_", outFile()
        ]);
    }

    // Captures a user-selected region via slurp.
    function captureCroppedArea() {
        scheduleCapture([
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && g=$(slurp) && [ -n \"$g\" ] && " +
            "grim -g \"$g\" \"$1\" && notify-send -i image -- \"Screenshot saved\" \"$1\"",
            "_", outFile()
        ]);
    }

    // Queries the focused window geometry before capturing it with grim.
    Process {
        id: activeWindowQuery
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const w = JSON.parse(text);
                    if (!w || !Array.isArray(w.at) || !Array.isArray(w.size)) {
                        shotWindow.dismissRequested();
                        return;
                    }
                    const x = Number(w.at[0]), y = Number(w.at[1]);
                    const bw = Number(w.size[0]), bh = Number(w.size[1]);
                    if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(bw) || !Number.isFinite(bh) || bw <= 0 || bh <= 0) {
                        shotWindow.dismissRequested();
                        return;
                    }
                    const geom = Math.round(x) + "," + Math.round(y) + " " + Math.round(bw) + "x" + Math.round(bh);
                    shotWindow.scheduleCapture([
                        "sh", "-c",
                        "mkdir -p \"$(dirname \"$1\")\" && grim -g \"$2\" \"$1\" && " +
                        "notify-send -i image -- \"Screenshot saved\" \"$1\"",
                        "_", shotWindow.outFile(), geom
                    ]);
                    return;
                } catch (e) {}
                shotWindow.dismissRequested();
            }
        }
    }

    // Starts the active-window geometry query for window capture.
    function captureWindow() {
        activeWindowQuery.running = false;
        activeWindowQuery.running = true;
    }

    Rectangle {
        id: shotBox
        anchors.centerIn: parent
        implicitWidth: Math.round(240 / screenScale)
        implicitHeight: shotColumn.implicitHeight + Math.round(30 / screenScale)
        color: root.vibe ? root.vibe.surface : "#1e1e2e"
        radius: root.sharpCorners ? 0 : Math.round(12 / screenScale)
        scale: 0.01; opacity: 0

        NumberAnimation {
            id: shotScaleAnim; target: shotBox; property: "scale"
            to: 1.0; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.8
        }
        NumberAnimation {
            id: shotOpacAnim; target: shotBox; property: "opacity"
            to: 1.0; duration: 180
        }
        Connections {
            target: shotWindow
            function onShotOpenChanged() {
                if (shotWindow.shotOpen) {
                    shotBox.scale = 0.01; shotBox.opacity = 0;
                    shotScaleAnim.start(); shotOpacAnim.start();
                } else {
                    shotScaleAnim.stop(); shotOpacAnim.stop();
                    shotBox.scale = 0.01; shotBox.opacity = 0;
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            propagateComposedEvents: false
            onClicked: (event) => event.accepted = true
        }

        Item {
            anchors.fill: parent
            focus: shotOpen
            Keys.onEscapePressed: shotWindow.dismissRequested()

            ColumnLayout {
                id: shotColumn
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    margins: Math.round(15 / screenScale)
                }
                spacing: Math.round(6 / screenScale)

                Text {
                    text: "SCREENSHOT"
                    font.pixelSize: Math.round(11 / screenScale); font.bold: true; font.letterSpacing: 1.5
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }

                Repeater {
                    model: [
                        { label: "Full Screen",  icon: "screenshot_monitor", action: "full" },
                        { label: "All Monitors", icon: "grid_view",          action: "all" },
                        { label: "Window",       icon: "crop_din",           action: "window" },
                        { label: "Cropped Area", icon: "crop",               action: "area" }
                    ]
                    delegate: Rectangle {
                        id: shotRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(32 / screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / screenScale)
                        color: rowHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.04)
                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: Math.round(10 / screenScale)
                                rightMargin: Math.round(10 / screenScale)
                            }
                            Icon {
                                icon: shotRow.modelData.icon
                                font.pixelSize: Math.round(13 / screenScale)
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }
                            Text {
                                Layout.fillWidth: true
                                text: shotRow.modelData.label
                                font.pixelSize: Math.round(12 / screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                        }
                        HoverHandler { id: rowHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (shotRow.modelData.action === "full") shotWindow.captureFullScreen();
                                else if (shotRow.modelData.action === "all") shotWindow.captureAllMonitors();
                                else if (shotRow.modelData.action === "window") shotWindow.captureWindow();
                                else if (shotRow.modelData.action === "area") shotWindow.captureCroppedArea();
                            }
                        }
                    }
                }
            }
        }
    }
}
