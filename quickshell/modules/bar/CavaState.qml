import QtQuick
import Quickshell
import Quickshell.Io

// Shared low-overhead CAVA audio spectrum service; stops automatically during fullscreen gaming or when disabled.
Scope {
    id: cavaRoot

    property bool enabled: false
    property int extraConsumers: 0
    property int barCount: 48
    property var values: []
    property bool hasAudio: false
    property real peakLevel: 0.0
    property int frameSeq: 0

    property int _silentFrames: 0

    function acquire() { extraConsumers += 1; }
    function release() { extraConsumers = Math.max(0, extraConsumers - 1); }

    readonly property bool shouldRun: root.isHyprland && ((enabled && !root.anyScreenFullscreen) || extraConsumers > 0)

    onShouldRunChanged: {
        if (!shouldRun) {
            hasAudio = false;
            peakLevel = 0.0;
            _silentFrames = 0;
            values = [];
        }
    }

    Process {
        id: cavaProc
        running: cavaRoot.shouldRun
        command: [
            "sh", "-c",
            "cfg=\"${XDG_RUNTIME_DIR:-/tmp}/quickshell-cava.conf\"\n" +
            "cat > \"$cfg\" << 'EOF'\n" +
            "[general]\n" +
            "framerate = 60\n" +
            "bars = 48\n" +
            "autosens = 1\n" +
            "sleep_timer = 2\n" +
            "[input]\n" +
            "method = pipewire\n" +
            "source = auto\n" +
            "[output]\n" +
            "method = raw\n" +
            "raw_target = /dev/stdout\n" +
            "data_format = ascii\n" +
            "ascii_max_range = 1000\n" +
            "bar_delimiter = 59\n" +
            "[smoothing]\n" +
            "monstercat = 1\n" +
            "waves = 0\n" +
            "noise_reduction = 72\n" +
            "EOF\n" +
            "exec cava -p \"$cfg\""
        ]
        onRunningChanged: {
            if (!running && cavaRoot.shouldRun) restartTimer.restart();
        }
        stdout: SplitParser {
            onRead: (line) => {
                if (!cavaRoot.shouldRun) return;
                const parts = line.split(";");
                const n = Math.min(parts.length, cavaRoot.barCount);
                if (n < 4) return;
                const next = new Array(n);
                let peak = 0.0;
                for (let i = 0; i < n; i++) {
                    const v = parseInt(parts[i], 10);
                    const norm = (!isNaN(v) && v > 0) ? Math.min(1.0, v / 1000.0) : 0.0;
                    next[i] = norm;
                    if (norm > peak) peak = norm;
                }
                cavaRoot.values = next;
                cavaRoot.peakLevel = peak;
                if (peak > 0.008) {
                    cavaRoot._silentFrames = 0;
                    if (!cavaRoot.hasAudio) cavaRoot.hasAudio = true;
                    cavaRoot.frameSeq += 1;
                } else {
                    cavaRoot._silentFrames += 1;
                    if (cavaRoot._silentFrames > 90) {
                        if (cavaRoot.hasAudio) cavaRoot.hasAudio = false;
                    } else if (cavaRoot.hasAudio) {
                        cavaRoot.frameSeq += 1;
                    }
                }
            }
        }
    }

    Timer {
        id: restartTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (cavaRoot.shouldRun) cavaProc.running = true;
        }
    }
}
