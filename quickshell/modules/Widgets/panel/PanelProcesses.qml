import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../"

// Displays top processes by CPU% with per-process DRM GPU% usage.
Item {
    id: panelProcs
    implicitHeight: cardLayout.implicitHeight + 20

    property real screenScale: 1.0

    ListModel { id: procsModel }

    // Updates procsModel rows in place to avoid delegate destruction churn.
    function _syncProcs(rows) {
        const count = rows.length;
        for (let i = 0; i < count; i++) {
            if (i < procsModel.count) procsModel.set(i, rows[i]);
            else procsModel.append(rows[i]);
        }
        while (procsModel.count > count) {
            procsModel.remove(procsModel.count - 1);
        }
    }

    // Polls top 13 processes and pruned DRM gfx deltas every 3s while visible.
    Process {
        id: proc
        property var buffer: []
        command: ["bash", "-c", [
            "declare -A PREV_NS PREV_TS",
            "while true; do",
            "  ts_now=$(date +%s%N)",
            "  declare -A NEXT_NS=() NEXT_TS=()",
            "  while IFS='|' read -r pid cpu comm; do",
            "    ns=$(cat /proc/$pid/fdinfo/* 2>/dev/null | awk '/^drm-engine-gfx:/{s+=$2} END{printf \"%.0f\\n\", s+0}')",
            "    prev_ns=${PREV_NS[$pid]:-$ns}",
            "    prev_ts=${PREV_TS[$pid]:-$ts_now}",
            "    dns=$((ns - prev_ns)); dts=$((ts_now - prev_ts))",
            "    gpu=0",
            "    if [ \"$dts\" -gt 0 ] && [ \"$dns\" -gt 0 ]; then",
            "      gpu=$(( dns * 100 / dts )); [ \"$gpu\" -gt 100 ] && gpu=100",
            "    fi",
            "    NEXT_NS[$pid]=$ns; NEXT_TS[$pid]=$ts_now",
            "    echo \"$pid|$cpu|$gpu|$comm\"",
            "  done < <(ps -eo pid,pcpu,comm --sort=-pcpu --no-headers | awk '{pid=$1; cpu=$2; $1=\"\"; $2=\"\"; sub(/^ +/,\"\"); print pid\"|\"cpu\"|\"$0}' | head -13)",
            "  PREV_NS=(); PREV_TS=()",
            "  for k in \"${!NEXT_NS[@]}\"; do PREV_NS[$k]=${NEXT_NS[$k]}; PREV_TS[$k]=${NEXT_TS[$k]}; done",
            "  echo END",
            "  sleep 3",
            "done"
        ].join("\n")]
        running: panelProcs.visible
        stdout: SplitParser {
            onRead: (line) => {
                if (line === "END") {
                    panelProcs._syncProcs(proc.buffer);
                    proc.buffer = [];
                    return;
                }
                const p = line.split("|");
                if (p.length >= 4) {
                    proc.buffer.push({
                        pid: p[0],
                        cpu: parseFloat(p[1]) || 0,
                        gpu: parseInt(p[2], 10) || 0,
                        name: p.slice(3).join("|")
                    });
                }
            }
        }
    }

    // Returns status color for a usage percentage.
    function levelColor(pct) {
        if (pct >= 90) return root.vibe ? root.vibe.danger : "#f38ba8";
        if (pct >= 70) return root.vibe ? root.vibe.warning : "#f9e2af";
        return root.vibe ? root.vibe.accent : "#8EA6FF";
    }

    Rectangle {
        anchors.fill: parent
        radius: 10
        clip: true
        color: root.vibe ? root.vibe.surfaceVariant : "#181B24"
        border.width: 0

        ColumnLayout {
            id: cardLayout
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / panelProcs.screenScale) }
            spacing: Math.round(1 / panelProcs.screenScale)

            // Column headers for process name, CPU%, and GPU%.
            RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Math.round(8 / panelProcs.screenScale)

                Text {
                    text: "PROCESS"
                    font.pixelSize: Math.round(14 / panelProcs.screenScale)
                    font.bold: true
                    font.letterSpacing: 2
                    horizontalAlignment: Text.AlignLeft
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                }
                Text {
                    text: "CPU%"
                    font.pixelSize: Math.round(14 / panelProcs.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    Layout.preferredWidth: Math.round(46 / panelProcs.screenScale)
                    horizontalAlignment: Text.AlignRight
                }
                Text {
                    text: "GPU%"
                    font.pixelSize: Math.round(14 / panelProcs.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    Layout.preferredWidth: Math.round(46 / panelProcs.screenScale)
                    horizontalAlignment: Text.AlignRight
                }
            }

            // Renders each polled process row in place via ListModel.
            Repeater {
                model: procsModel

                delegate: RowLayout {
                    id: procRow
                    required property string name
                    required property real cpu
                    required property int gpu
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Math.round(8 / panelProcs.screenScale)

                    Text {
                        text: procRow.name
                        font.pixelSize: Math.round(12 / panelProcs.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignLeft
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                    }
                    Text {
                        text: Math.round(procRow.cpu) + "%"
                        font.pixelSize: Math.round(12 / panelProcs.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: panelProcs.levelColor(procRow.cpu)
                        Layout.preferredWidth: Math.round(46 / panelProcs.screenScale)
                        horizontalAlignment: Text.AlignRight
                    }
                    Text {
                        text: procRow.gpu > 0 ? (procRow.gpu + "%") : "-"
                        font.pixelSize: Math.round(12 / panelProcs.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: procRow.gpu > 0 ? panelProcs.levelColor(procRow.gpu) : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        Layout.preferredWidth: Math.round(46 / panelProcs.screenScale)
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }
}
