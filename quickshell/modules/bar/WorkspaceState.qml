import QtQuick
import Quickshell
import Quickshell.Io

// Shared Hyprland active-workspace-per-monitor state for bar and overlays.
Scope {
    id: wsState

    // Maps monitor name to active workspace ID.
    property var byScreen: ({})

    readonly property int wsActiveMain:      byScreen[root.mainScreenName]      !== undefined ? byScreen[root.mainScreenName]      : -1
    readonly property int wsActiveSecondary: byScreen[root.secondaryScreenName] !== undefined ? byScreen[root.secondaryScreenName] : -1

    // Schedules a debounced monitor query to coalesce burst IPC events.
    function refresh() {
        refreshDebounce.restart();
    }

    Timer {
        id: refreshDebounce
        interval: 30
        onTriggered: {
            monitorsProcess.running = false;
            monitorsProcess.running = true;
        }
    }

    Process {
        id: monitorsProcess
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const monitors = JSON.parse(text);
                    const map = {};
                    for (let i = 0; i < monitors.length; i++) {
                        const m = monitors[i];
                        map[m.name] = m.activeWorkspace ? m.activeWorkspace.id : -1;
                    }
                    wsState.byScreen = map;
                } catch (e) {}
            }
        }
    }

    // Refreshes on exact Hyprland workspace, focus, and monitor hotplug events.
    Connections {
        target: root
        function onHyprEvent(line) {
            if (line.startsWith("workspacev2>>")
                || line.startsWith("focusedmonv2>>")
                || line.startsWith("createworkspacev2>>")
                || line.startsWith("destroyworkspacev2>>")
                || line.startsWith("moveworkspacev2>>")
                || line.startsWith("monitoradded>>")
                || line.startsWith("monitorremoved>>")) {
                wsState.refresh();
            }
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: wsState.refresh()
    }
}
