import QtQuick
import Quickshell
import Quickshell.Io

// Shared system-metrics poller gated per group on active desktop widgets.
Scope {
    id: sysMonitor

    property bool usageActive: true
    property bool tempsActive: true
    property bool storageActive: true

    property int cpuPct:  0
    property int ramPct:  0
    property int gpu0Pct: 0
    property int gpu1Pct: 0

    property int cpuTemp:         0
    property int gpu0Temp:        0
    property int gpu0HotspotTemp: 0
    property int gpu1Temp:        0
    property int nvme0Temp:       0
    property int nvme1Temp:       0

    property int rootPct:   0
    property int rootUsed:  0
    property int rootTotal: 0
    property int storPct:   0
    property int storUsed:  0
    property int storTotal: 0

    property double _prevCpuTotal: 0
    property double _prevCpuIdle:  0

    // Polls CPU, RAM, and GPU utilization while a usage widget is visible.
    Timer {
        interval: 2000
        running: sysMonitor.usageActive
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!usageProc.running) usageProc.running = true
    }
    Process {
        id: usageProc
        command: ["bash", "-c", [
            "read -r _ u n s id io irq sirq _ < /proc/stat",
            "ram=$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{printf \"%d\", (t>0 ? int(100*(t-a)/t) : 0)}' /proc/meminfo)",
            "g0=0; g1=0; idx=0",
            "for f in /sys/class/drm/card[0-9]*/device/gpu_busy_percent; do",
            "  [ -r \"$f\" ] || continue",
            "  v=$(cat \"$f\" 2>/dev/null); v=${v:-0}",
            "  bv=$(cat \"$(dirname \"$f\")/boot_vga\" 2>/dev/null || echo 0)",
            "  if [ \"$bv\" = \"1\" ] && [ \"$g0\" = \"0\" ]; then g0=$v",
            "  elif [ $idx -eq 0 ]; then g1=$v; else g0=$v; fi",
            "  idx=$((idx + 1))",
            "done",
            "echo \"${u:-0} ${n:-0} ${s:-0} ${id:-0} ${io:-0} ${irq:-0} ${sirq:-0} ${ram:-0} $g0 $g1\""
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(/\s+/);
                if (p.length < 10) return;
                const u = Number(p[0]) || 0, n = Number(p[1]) || 0;
                const s = Number(p[2]) || 0, id = Number(p[3]) || 0;
                const io = Number(p[4]) || 0, irq = Number(p[5]) || 0, sirq = Number(p[6]) || 0;
                const total = u + n + s + id + io + irq + sirq;
                const idle = id + io;
                if (sysMonitor._prevCpuTotal > 0 && total > sysMonitor._prevCpuTotal) {
                    const dt = total - sysMonitor._prevCpuTotal;
                    const di = idle - sysMonitor._prevCpuIdle;
                    sysMonitor.cpuPct = Math.max(0, Math.min(100, Math.round(100 * (dt - di) / dt)));
                }
                sysMonitor._prevCpuTotal = total;
                sysMonitor._prevCpuIdle = idle;
                sysMonitor.ramPct  = parseInt(p[7], 10) || 0;
                sysMonitor.gpu0Pct = parseInt(p[8], 10) || 0;
                sysMonitor.gpu1Pct = parseInt(p[9], 10) || 0;
            }
        }
    }

    // Polls CPU, GPU, and NVMe hwmon sensors while a temps widget is visible.
    Timer {
        interval: 4000
        running: sysMonitor.tempsActive
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!tempProc.running) tempProc.running = true
    }
    Process {
        id: tempProc
        command: ["bash", "-c", [
            "read_c() { local v; v=$(cat \"$1\" 2>/dev/null); echo $(( ${v:-0} / 1000 )); }",
            "ct=0; g0t=0; g0h=0; g1t=0; n0t=0; n1t=0; nv=0",
            "for d in /sys/class/hwmon/hwmon*; do",
            "  [ -r \"$d/name\" ] || continue",
            "  nm=$(cat \"$d/name\" 2>/dev/null)",
            "  if [ \"$nm\" = \"k10temp\" ] || [ \"$nm\" = \"coretemp\" ]; then",
            "    ct=$(read_c \"$d/temp1_input\")",
            "  elif [ \"$nm\" = \"amdgpu\" ]; then",
            "    edge=$(read_c \"$d/temp1_input\")",
            "    junc=0",
            "    for lf in \"$d\"/temp*_label; do",
            "      [ -r \"$lf\" ] || continue",
            "      if [ \"$(cat \"$lf\" 2>/dev/null)\" = \"junction\" ]; then",
            "        junc=$(read_c \"${lf%_label}_input\")",
            "      fi",
            "    done",
            "    if [ \"$junc\" -gt 0 ] || [ \"$g0t\" -eq 0 ]; then",
            "      if [ \"$junc\" -gt 0 ]; then g0t=$edge; g0h=$junc; else g1t=$edge; fi",
            "    else",
            "      g1t=$edge",
            "    fi",
            "  elif [ \"$nm\" = \"nvme\" ]; then",
            "    if [ $nv -eq 0 ]; then n0t=$(read_c \"$d/temp1_input\"); elif [ $nv -eq 1 ]; then n1t=$(read_c \"$d/temp1_input\"); fi",
            "    nv=$((nv + 1))",
            "  fi",
            "done",
            "echo \"$ct $g0t $g0h $g1t $n0t $n1t\""
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(/\s+/);
                if (p.length >= 6) {
                    sysMonitor.cpuTemp         = parseInt(p[0], 10) || 0;
                    sysMonitor.gpu0Temp        = parseInt(p[1], 10) || 0;
                    sysMonitor.gpu0HotspotTemp = parseInt(p[2], 10) || 0;
                    sysMonitor.gpu1Temp        = parseInt(p[3], 10) || 0;
                    sysMonitor.nvme0Temp       = parseInt(p[4], 10) || 0;
                    sysMonitor.nvme1Temp       = parseInt(p[5], 10) || 0;
                }
            }
        }
    }

    // Polls disk usage while a storage desktop widget is visible.
    Timer {
        interval: 30000
        running: sysMonitor.storageActive
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!dfProc.running) dfProc.running = true
    }
    Process {
        id: dfProc
        command: ["bash", "-c",
            "stor=\"${VIBE_STORAGE_MOUNT:-}\"; " +
            "if [ -z \"$stor\" ]; then " +
            "  stor=$(df --output=target,fstype 2>/dev/null | awk 'NR>1 && ($1 ~ /^\\/(mnt|media|run\\/media)\\//) && $2 !~ /^(tmpfs|devtmpfs|squashfs|overlay)$/ {print $1; exit}'); " +
            "fi; " +
            "targets=\"/\"; [ -n \"$stor\" ] && [ -d \"$stor\" ] && targets=\"/ $stor\"; " +
            "df -P -BG $targets 2>/dev/null | awk 'NR>1 {gsub(/[G%]/,\"\",$2); gsub(/[G%]/,\"\",$3); gsub(/%/,\"\",$5); print $6, $2, $3, $5}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let seenStor = false;
                const lines = text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim().split(/\s+/);
                    if (p.length < 4) continue;
                    if (p[0] === "/") {
                        sysMonitor.rootTotal = parseInt(p[1], 10) || 0;
                        sysMonitor.rootUsed  = parseInt(p[2], 10) || 0;
                        sysMonitor.rootPct   = parseInt(p[3], 10) || 0;
                    } else if (!seenStor) {
                        seenStor = true;
                        sysMonitor.storTotal = parseInt(p[1], 10) || 0;
                        sysMonitor.storUsed  = parseInt(p[2], 10) || 0;
                        sysMonitor.storPct   = parseInt(p[3], 10) || 0;
                    }
                }
                if (!seenStor) {
                    sysMonitor.storTotal = 0;
                    sysMonitor.storUsed  = 0;
                    sysMonitor.storPct   = 0;
                }
            }
        }
    }
}
