import QtQuick
import Quickshell
import Quickshell.Io

// Shared Bluetooth power and connection status poller across bar and panel.
Scope {
    id: btState

    property bool powered: false
    property bool connected: false
    property bool _pendingRefresh: false

    // Triggers an immediate status poll or queues one if already running.
    function refresh() {
        if (statusPoller.running) {
            _pendingRefresh = true
            return
        }
        statusPoller.running = true
    }

    Timer {
        interval: 4000
        running: !root.anyScreenFullscreen
        repeat: true
        triggeredOnStart: true
        onTriggered: btState.refresh()
    }

    Process {
        id: statusPoller
        command: ["bash", "-c", [
            "powered=$(bluetoothctl show 2>/dev/null | grep -c 'Powered: yes' || true)",
            "devcount=$(bluetoothctl devices Connected 2>/dev/null | grep -c Device || true)",
            "echo \"${powered:-0}|${devcount:-0}\""
        ].join("; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|")
                if (p.length >= 2) {
                    btState.powered   = (parseInt(p[0], 10) || 0) > 0
                    btState.connected = (parseInt(p[1], 10) || 0) > 0
                }
            }
        }
        onExited: {
            if (btState._pendingRefresh) {
                btState._pendingRefresh = false
                statusPoller.running = true
            }
        }
    }
}
