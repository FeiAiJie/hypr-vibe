import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Usage monitor: CPU, RAM, GPU/VRAM/Power, Storage, Net I/O, and sortable top processes.
ColumnLayout {
    id: usageRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: usageRoot.visible && (usageRoot.panel ? usageRoot.panel.panelOpen : false)

    property string sortKey: "cpu" // "cpu" | "mem" | "gpu"

    property int    cpuPct: 0
    property int    cpuTemp: 0
    property int    ramPct: 0
    property real   ramUsedGb: 0
    property real   ramTotalGb: 0
    property int    gpuPct: 0
    property int    gpuTemp: 0
    property int    gpuWatts: 0
    property real   vramUsedGb: 0
    property real   vramTotalGb: 0
    property int    rootPct: 0
    property int    rootUsedGb: 0
    property int    rootTotalGb: 0
    property int    storPct: 0
    property int    storUsedGb: 0
    property int    storTotalGb: 0
    property real   netRxKbps: 0
    property real   netTxKbps: 0
    property var    processes: []

    property var _prevSnap: null

    function levelColor(pct) {
        if (pct >= 90) return root.vibe ? root.vibe.danger : "#f38ba8";
        if (pct >= 70) return root.vibe ? root.vibe.warning : "#f9e2af";
        return root.vibe ? root.vibe.accent : "#8EA6FF";
    }

    function fmtTemp(c) {
        const n = Number(c) || 0;
        if (n <= 0) return "";
        if (root.timeSettings && root.timeSettings.tempUnit === "F") {
            return Math.round(n * 9 / 5 + 32) + "°F";
        }
        return n + "°C";
    }

    function fmtRate(kbps) {
        const v = Number(kbps) || 0;
        if (v >= 1024) return (v / 1024).toFixed(1) + " MB/s";
        return Math.round(v) + " KB/s";
    }

    function sortedProcesses() {
        const arr = (usageRoot.processes || []).slice();
        const k = usageRoot.sortKey;
        arr.sort((a, b) => {
            if (k === "mem") return (b.mem - a.mem) || (b.cpu - a.cpu);
            if (k === "gpu") return (b.gpu - a.gpu) || (b.cpu - a.cpu);
            return (b.cpu - a.cpu) || (b.mem - a.mem);
        });
        return arr.slice(0, 12);
    }

    function killPid(pid) {
        const n = parseInt(pid, 10);
        if (!isFinite(n) || n <= 1) return;
        killProc.running = false;
        killProc.command = ["kill", "-TERM", String(n)];
        killProc.running = true;
    }

    Process {
        id: killProc
        command: []
        onExited: pollDelay.restart()
    }
    Timer { id: pollDelay; interval: 350; onTriggered: if (usageRoot.isActiveMenu && !usagePoller.running) usagePoller.running = true }

    // One-shot Python snapshot poller (runs every 2s ONLY while Usage tab is visible).
    Timer {
        interval: 2000
        running: usageRoot.isActiveMenu
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!usagePoller.running) usagePoller.running = true
    }

    Process {
        id: usagePoller
        command: [
            "python3", "-c",
            "import glob, json, os, shutil, subprocess, time\n" +
            "out = {'ts': time.monotonic()}\n" +
            "with open('/proc/stat') as f:\n" +
            "    p = [int(x) for x in f.readline().split()[1:8]]\n" +
            "out['cpu_total'] = sum(p); out['cpu_idle'] = p[3] + p[4]\n" +
            "mem = {}\n" +
            "with open('/proc/meminfo') as f:\n" +
            "    for line in f:\n" +
            "        k, v = line.split(':', 1)\n" +
            "        mem[k] = int(v.strip().split()[0])\n" +
            "mt = mem.get('MemTotal', 1); ma = mem.get('MemAvailable', 0)\n" +
            "out['ram_pct'] = int(100 * (mt - ma) / mt) if mt > 0 else 0\n" +
            "out['ram_used'] = round((mt - ma) / 1048576.0, 1)\n" +
            "out['ram_total'] = round(mt / 1048576.0, 1)\n" +
            "def rint(p):\n" +
            "    try:\n" +
            "        with open(p) as f: return int(f.read().strip())\n" +
            "    except Exception: return 0\n" +
            "gpu_pct = 0; vram_u = 0; vram_t = 0; gpu_w = 0; gpu_t = 0; cpu_t = 0\n" +
            "best_card = None\n" +
            "for c in sorted(glob.glob('/sys/class/drm/card[0-9]*/device')):\n" +
            "    if os.path.exists(c + '/gpu_busy_percent'):\n" +
            "        vt = rint(c + '/mem_info_vram_total')\n" +
            "        if best_card is None or vt > vram_t:\n" +
            "            best_card = c; vram_t = vt\n" +
            "if best_card:\n" +
            "    gpu_pct = rint(best_card + '/gpu_busy_percent')\n" +
            "    vram_u = rint(best_card + '/mem_info_vram_used')\n" +
            "    for hw in glob.glob(best_card + '/hwmon/hwmon*'):\n" +
            "        gpu_t = rint(hw + '/temp1_input') // 1000\n" +
            "        w = rint(hw + '/power1_average') or rint(hw + '/power1_input')\n" +
            "        gpu_w = int(round(w / 1000000.0)) if w > 0 else 0\n" +
            "for hw in glob.glob('/sys/class/hwmon/hwmon*'):\n" +
            "    try:\n" +
            "        nm = open(hw + '/name').read().strip()\n" +
            "        if nm in ('k10temp', 'coretemp'): cpu_t = rint(hw + '/temp1_input') // 1000\n" +
            "    except Exception: pass\n" +
            "out.update({'cpu_temp': cpu_t, 'gpu_pct': gpu_pct, 'gpu_temp': gpu_t, 'gpu_watts': gpu_w,\n" +
            "            'vram_used': round(vram_u / 1073741824.0, 1), 'vram_total': round(vram_t / 1073741824.0, 1)})\n" +
            "stor_path = os.environ.get('VIBE_STORAGE_MOUNT', '').strip()\n" +
            "if not stor_path:\n" +
            "    try:\n" +
            "        with open('/proc/mounts') as mf:\n" +
            "            for ln in mf:\n" +
            "                cols = ln.split()\n" +
            "                if len(cols) >= 3 and cols[1].startswith(('/mnt/', '/media/', '/run/media/')) and cols[2] not in ('tmpfs', 'devtmpfs', 'squashfs', 'overlay'):\n" +
            "                    stor_path = cols[1]; break\n" +
            "    except Exception: pass\n" +
            "mounts = [('root', '/')] + ([('stor', stor_path)] if stor_path else [])\n" +
            "for key, path in mounts:\n" +
            "    if os.path.exists(path):\n" +
            "        du = shutil.disk_usage(path)\n" +
            "        out[key] = {'pct': int(100 * du.used / du.total) if du.total else 0, 'used': int(du.used // 1073741824), 'total': int(du.total // 1073741824)}\n" +
            "rx = tx = 0\n" +
            "with open('/proc/net/dev') as f:\n" +
            "    for line in f.readlines()[2:]:\n" +
            "        iface, rest = line.split(':', 1)\n" +
            "        iface = iface.strip()\n" +
            "        if iface == 'lo' or iface.startswith(('docker', 'br-', 'veth', 'virbr')): continue\n" +
            "        cols = rest.split(); rx += int(cols[0]); tx += int(cols[8])\n" +
            "out['net_rx'] = rx; out['net_tx'] = tx\n" +
            "ps_out = subprocess.check_output(['ps', '-eo', 'pid,pcpu,pmem,comm', '--sort=-pcpu', '--no-headers'], text=True)\n" +
            "procs = []; seen = set()\n" +
            "for line in ps_out.splitlines()[:28]:\n" +
            "    parts = line.split(None, 3)\n" +
            "    if len(parts) < 4: continue\n" +
            "    pid = int(parts[0]); seen.add(pid)\n" +
            "    gfx_ns = 0\n" +
            "    try:\n" +
            "        for fd in os.listdir(f'/proc/{pid}/fdinfo'):\n" +
            "            try:\n" +
            "                txt = open(f'/proc/{pid}/fdinfo/{fd}').read()\n" +
            "                if 'drm-engine-gfx:' in txt:\n" +
            "                    for l in txt.splitlines():\n" +
            "                        if l.startswith('drm-engine-gfx:'): gfx_ns += int(l.split()[1])\n" +
            "            except Exception: pass\n" +
            "    except Exception: pass\n" +
            "    procs.append({'pid': pid, 'cpu': float(parts[1]), 'mem': float(parts[2]), 'name': parts[3].strip(), 'gfx_ns': gfx_ns})\n" +
            "out['procs'] = procs\n" +
            "print(json.dumps(out))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
                    const prev = usageRoot._prevSnap;
                    const dt = (prev && d.ts > prev.ts) ? (d.ts - prev.ts) : 0;

                    if (prev && d.cpu_total > prev.cpu_total) {
                        const cTot = d.cpu_total - prev.cpu_total;
                        const cIdle = d.cpu_idle - prev.cpu_idle;
                        usageRoot.cpuPct = Math.max(0, Math.min(100, Math.round(100 * (cTot - cIdle) / cTot)));
                    }
                    if (prev && dt > 0) {
                        usageRoot.netRxKbps = Math.max(0, (d.net_rx - prev.net_rx) / 1024.0 / dt);
                        usageRoot.netTxKbps = Math.max(0, (d.net_tx - prev.net_tx) / 1024.0 / dt);
                    }

                    usageRoot.cpuTemp = d.cpu_temp || 0;
                    usageRoot.ramPct = d.ram_pct || 0;
                    usageRoot.ramUsedGb = d.ram_used || 0;
                    usageRoot.ramTotalGb = d.ram_total || 0;
                    usageRoot.gpuPct = d.gpu_pct || 0;
                    usageRoot.gpuTemp = d.gpu_temp || 0;
                    usageRoot.gpuWatts = d.gpu_watts || 0;
                    usageRoot.vramUsedGb = d.vram_used || 0;
                    usageRoot.vramTotalGb = d.vram_total || 0;

                    if (d.root) {
                        usageRoot.rootPct = d.root.pct || 0;
                        usageRoot.rootUsedGb = d.root.used || 0;
                        usageRoot.rootTotalGb = d.root.total || 0;
                    }
                    if (d.stor) {
                        usageRoot.storPct = d.stor.pct || 0;
                        usageRoot.storUsedGb = d.stor.used || 0;
                        usageRoot.storTotalGb = d.stor.total || 0;
                    }

                    const prevGfx = (prev && prev.gfxMap) ? prev.gfxMap : {};
                    const nextGfx = {};
                    const dtNs = dt * 1e9;
                    const list = (d.procs || []).map(p => {
                        nextGfx[p.pid] = p.gfx_ns || 0;
                        let gpu = 0;
                        if (dtNs > 0 && prevGfx[p.pid] !== undefined) {
                            const dns = (p.gfx_ns || 0) - prevGfx[p.pid];
                            if (dns > 0) gpu = Math.min(100, Math.round(dns * 100 / dtNs));
                        }
                        return { pid: p.pid, name: p.name, cpu: p.cpu, mem: p.mem, gpu: gpu };
                    });
                    usageRoot.processes = list;
                    usageRoot._prevSnap = {
                        ts: d.ts, cpu_total: d.cpu_total, cpu_idle: d.cpu_idle,
                        net_rx: d.net_rx, net_tx: d.net_tx, gfxMap: nextGfx
                    };
                } catch (e) {}
            }
        }
    }

    // 2x2 Hardware Metrics Grid
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: Math.round(8 / usageRoot.screenScale)
        columnSpacing: Math.round(8 / usageRoot.screenScale)

        // CPU Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: cpuCol.implicitHeight + Math.round(20 / usageRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(11 / usageRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)

            ColumnLayout {
                id: cpuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / usageRoot.screenScale) }
                spacing: Math.round(6 / usageRoot.screenScale)
                RowLayout {
                    Layout.fillWidth: true
                    Icon { icon: "memory"; font.pixelSize: Math.round(14 / usageRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                    Text {
                        text: "CPU"
                        font.pixelSize: Math.round(10 / usageRoot.screenScale); font.bold: true; font.letterSpacing: 1.2
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                    }
                    Text {
                        text: usageRoot.fmtTemp(usageRoot.cpuTemp)
                        font.pixelSize: Math.round(10 / usageRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        text: usageRoot.cpuPct + "%"
                        font.pixelSize: Math.round(13 / usageRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: usageRoot.levelColor(usageRoot.cpuPct)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(5 / usageRoot.screenScale)
                    radius: Math.round(3 / usageRoot.screenScale); color: Qt.rgba(1, 1, 1, 0.08)
                    Rectangle {
                        width: parent.width * Math.min(1, usageRoot.cpuPct / 100.0)
                        height: parent.height; radius: parent.radius
                        color: usageRoot.levelColor(usageRoot.cpuPct)
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // RAM Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: ramCol.implicitHeight + Math.round(20 / usageRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(11 / usageRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)

            ColumnLayout {
                id: ramCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / usageRoot.screenScale) }
                spacing: Math.round(6 / usageRoot.screenScale)
                RowLayout {
                    Layout.fillWidth: true
                    Icon { icon: "storage"; font.pixelSize: Math.round(14 / usageRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                    Text {
                        text: "MEMORY"
                        font.pixelSize: Math.round(10 / usageRoot.screenScale); font.bold: true; font.letterSpacing: 1.2
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: usageRoot.ramTotalGb > 0
                        text: usageRoot.ramUsedGb.toFixed(1) + "/" + usageRoot.ramTotalGb.toFixed(0) + "G"
                        font.pixelSize: Math.round(10 / usageRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        text: usageRoot.ramPct + "%"
                        font.pixelSize: Math.round(13 / usageRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: usageRoot.levelColor(usageRoot.ramPct)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(5 / usageRoot.screenScale)
                    radius: Math.round(3 / usageRoot.screenScale); color: Qt.rgba(1, 1, 1, 0.08)
                    Rectangle {
                        width: parent.width * Math.min(1, usageRoot.ramPct / 100.0)
                        height: parent.height; radius: parent.radius
                        color: usageRoot.levelColor(usageRoot.ramPct)
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // GPU Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: gpuCol.implicitHeight + Math.round(20 / usageRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(11 / usageRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)

            ColumnLayout {
                id: gpuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / usageRoot.screenScale) }
                spacing: Math.round(6 / usageRoot.screenScale)
                RowLayout {
                    Layout.fillWidth: true
                    Icon { icon: "videogame_asset"; font.pixelSize: Math.round(14 / usageRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                    Text {
                        text: "GPU"
                        font.pixelSize: Math.round(10 / usageRoot.screenScale); font.bold: true; font.letterSpacing: 1.2
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                    }
                    Text {
                        text: (usageRoot.gpuTemp > 0 ? usageRoot.fmtTemp(usageRoot.gpuTemp) : "")
                            + (usageRoot.gpuWatts > 0 ? (" · " + usageRoot.gpuWatts + "W") : "")
                        font.pixelSize: Math.round(10 / usageRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        text: usageRoot.gpuPct + "%"
                        font.pixelSize: Math.round(13 / usageRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: usageRoot.levelColor(usageRoot.gpuPct)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(5 / usageRoot.screenScale)
                    radius: Math.round(3 / usageRoot.screenScale); color: Qt.rgba(1, 1, 1, 0.08)
                    Rectangle {
                        width: parent.width * Math.min(1, usageRoot.gpuPct / 100.0)
                        height: parent.height; radius: parent.radius
                        color: usageRoot.levelColor(usageRoot.gpuPct)
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    visible: usageRoot.vramTotalGb > 0
                    text: "VRAM " + usageRoot.vramUsedGb.toFixed(1) + " / " + usageRoot.vramTotalGb.toFixed(0) + " GB"
                    font.pixelSize: Math.round(9 / usageRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }
        }

        // Storage & Network I/O Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: ioCol.implicitHeight + Math.round(20 / usageRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(11 / usageRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)

            ColumnLayout {
                id: ioCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / usageRoot.screenScale) }
                spacing: Math.round(5 / usageRoot.screenScale)

                RowLayout {
                    Layout.fillWidth: true
                    Icon { icon: "hard_drive"; font.pixelSize: Math.round(13 / usageRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                    Text {
                        text: "DISK & NET"
                        font.pixelSize: Math.round(10 / usageRoot.screenScale); font.bold: true; font.letterSpacing: 1.2
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "/ " + usageRoot.rootPct + "%" + (usageRoot.storTotalGb > 0 ? (" · Data " + usageRoot.storPct + "%") : "")
                        font.pixelSize: Math.round(10 / usageRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(5 / usageRoot.screenScale)
                    radius: Math.round(3 / usageRoot.screenScale); color: Qt.rgba(1, 1, 1, 0.08)
                    Rectangle {
                        width: parent.width * Math.min(1, usageRoot.rootPct / 100.0)
                        height: parent.height; radius: parent.radius
                        color: usageRoot.levelColor(usageRoot.rootPct)
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    text: "↓ " + usageRoot.fmtRate(usageRoot.netRxKbps) + "   ↑ " + usageRoot.fmtRate(usageRoot.netTxKbps)
                    font.pixelSize: Math.round(9 / usageRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }
        }
    }

    // Top Processes Card with Sortable Columns + Kill Action
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: procCardCol.implicitHeight + Math.round(20 / usageRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(11 / usageRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: procCardCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / usageRoot.screenScale) }
            spacing: Math.round(5 / usageRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / usageRoot.screenScale)

                Text {
                    text: "TOP PROCESSES"
                    font.pixelSize: Math.round(10 / usageRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }

                Repeater {
                    model: [
                        { key: "cpu", label: "CPU%" },
                        { key: "mem", label: "RAM%" },
                        { key: "gpu", label: "GPU%" }
                    ]
                    delegate: Rectangle {
                        id: sortPill
                        required property var modelData
                        readonly property bool sel: usageRoot.sortKey === modelData.key
                        Layout.preferredWidth: Math.round(44 / usageRoot.screenScale)
                        Layout.preferredHeight: Math.round(20 / usageRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(5 / usageRoot.screenScale)
                        color: sel ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.25) : Qt.rgba(0.55, 0.65, 1.0, 0.25)) : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: sortPill.modelData.label
                            font.pixelSize: Math.round(9 / usageRoot.screenScale)
                            font.bold: sortPill.sel
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: sortPill.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: usageRoot.sortKey = sortPill.modelData.key }
                    }
                }
                Item { Layout.preferredWidth: Math.round(22 / usageRoot.screenScale) }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.07) }

            Repeater {
                model: usageRoot.sortedProcesses()
                delegate: Rectangle {
                    id: pRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(24 / usageRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / usageRoot.screenScale)
                    color: pRowHov.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                    HoverHandler { id: pRowHov }

                    RowLayout {
                        anchors { fill: parent; leftMargin: Math.round(4 / usageRoot.screenScale); rightMargin: Math.round(2 / usageRoot.screenScale) }
                        spacing: Math.round(6 / usageRoot.screenScale)

                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: pRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Math.round(11 / usageRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                        Text {
                            Layout.preferredWidth: Math.round(44 / usageRoot.screenScale)
                            horizontalAlignment: Text.AlignRight
                            text: pRow.modelData.cpu.toFixed(0) + "%"
                            font.pixelSize: Math.round(10 / usageRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: usageRoot.levelColor(pRow.modelData.cpu)
                        }
                        Text {
                            Layout.preferredWidth: Math.round(44 / usageRoot.screenScale)
                            horizontalAlignment: Text.AlignRight
                            text: pRow.modelData.mem.toFixed(1) + "%"
                            font.pixelSize: Math.round(10 / usageRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        }
                        Text {
                            Layout.preferredWidth: Math.round(44 / usageRoot.screenScale)
                            horizontalAlignment: Text.AlignRight
                            text: pRow.modelData.gpu > 0 ? (pRow.modelData.gpu + "%") : "-"
                            font.pixelSize: Math.round(10 / usageRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: pRow.modelData.gpu > 0 ? usageRoot.levelColor(pRow.modelData.gpu) : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Rectangle {
                            Layout.preferredWidth: Math.round(20 / usageRoot.screenScale)
                            Layout.preferredHeight: Math.round(20 / usageRoot.screenScale)
                            radius: Math.round(5 / usageRoot.screenScale)
                            color: kHov.hovered ? Qt.rgba(1, 0.25, 0.30, 0.28) : "transparent"
                            opacity: pRowHov.hovered || kHov.hovered ? 1.0 : 0.35
                            Icon {
                                anchors.centerIn: parent
                                icon: "close"
                                font.pixelSize: Math.round(12 / usageRoot.screenScale)
                                color: kHov.hovered ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            HoverHandler { id: kHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: usageRoot.killPid(pRow.modelData.pid) }
                        }
                    }
                }
            }
        }
    }
}
