import QtQuick
import Quickshell
import Quickshell.Io

// Tracks occupied workspaces and per-workspace app icons from Hyprland events.
Scope {
    id: wheelData

    readonly property var kanjiNumbers: ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
    property string occupiedWsStr: ","
    property var wsIcons: ({})

    function refreshGrid() { workspacesProcess.running = false; workspacesProcess.running = true; }
    function refreshIcons() { iconsProcess.running = false; iconsProcess.running = true; }

    Timer {
        id: refreshDebounce
        interval: 50
        repeat: false
        onTriggered: {
            wheelData.refreshGrid();
            wheelData.refreshIcons();
        }
    }

    Process {
        id: workspacesProcess
        command: ["hyprctl", "-j", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const wsList = JSON.parse(text);
                    let s = ",";
                    for (let i = 0; i < wsList.length; i++) {
                        const id = parseInt(wsList[i].id, 10);
                        if (!isNaN(id) && id > 0 && wsList[i].windows > 0) s += id + ",";
                    }
                    wheelData.occupiedWsStr = s;
                } catch (e) {}
            }
        }
    }
    Process {
        id: iconsProcess
        command: [Quickshell.shellDir + "/scripts/get_workspace_icons"]
        stdout: StdioCollector {
            onStreamFinished: { try { wheelData.wsIcons = JSON.parse(text); } catch (e) {} }
        }
    }

    // Debounces workspace and window lifecycle events before refreshing state.
    Connections {
        target: root
        function onHyprEvent(line) {
            const sep = line.indexOf(">>");
            if (sep === -1) return;
            const evt = line.slice(0, sep);
            if (evt === "workspacev2" || evt === "createworkspacev2" || evt === "destroyworkspacev2"
                || evt === "moveworkspacev2" || evt === "openwindow" || evt === "closewindow"
                || evt === "movewindowv2") {
                refreshDebounce.restart();
            }
        }
    }

    Component.onCompleted: { refreshGrid(); refreshIcons(); }
}
