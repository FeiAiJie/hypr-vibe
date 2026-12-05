import QtQuick
import Quickshell
import Quickshell.Io

// Shared fcitx5 active input method poller read by all monitor bars.
Scope {
    id: imeState

    property string currentIm: "keyboard-us"
    property bool _pendingRefresh: false
    property bool _hasFcitx5: false

    // Triggers an immediate fcitx5 input method query if fcitx5-remote is available.
    function refresh() {
        if (!_hasFcitx5) return
        if (imPoller.running) {
            _pendingRefresh = true
            return
        }
        imPoller.running = true
    }

    Process {
        id: fcitxProbe
        running: true
        command: ["sh", "-c", "command -v fcitx5-remote >/dev/null 2>&1 && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                imeState._hasFcitx5 = text.trim() === "1"
                if (imeState._hasFcitx5) imeState.refresh()
            }
        }
    }

    Timer {
        interval: 2000
        running: imeState._hasFcitx5 && !root.anyScreenFullscreen
        repeat: true
        triggeredOnStart: false
        onTriggered: imeState.refresh()
    }

    Process {
        id: imPoller
        command: ["fcitx5-remote", "-n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const im = text.trim()
                if (im !== "") imeState.currentIm = im
            }
        }
        onExited: {
            if (imeState._pendingRefresh) {
                imeState._pendingRefresh = false
                imPoller.running = true
            }
        }
    }
}
