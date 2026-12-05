import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Spaces menu: per-monitor workspace overview cards.
ColumnLayout {
    id: spacesRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: spacesRoot.visible && (spacesRoot.panel ? spacesRoot.panel.panelOpen : false)

    property var monitorsData: []

    function refreshSpaces() {
        if (!spacesPoller.running) spacesPoller.running = true;
    }

    function focusWorkspace(wsId) {
        const id = parseInt(wsId, 10);
        if (!isFinite(id) || id < 1) return;
        dispatchProc.running = false;
        dispatchProc.command = [
            "bash", "-c",
            "hyprctl dispatch 'hl.dsp.focus({workspace = " + id + "})' 2>/dev/null | grep -qx ok || hyprctl dispatch workspace " + id
        ];
        dispatchProc.running = true;
    }

    function moveActiveToWorkspace(wsId) {
        const id = parseInt(wsId, 10);
        if (!isFinite(id) || id < 1) return;
        dispatchProc.running = false;
        dispatchProc.command = [
            "bash", "-c",
            "hyprctl dispatch 'hl.dsp.window.move({workspace = " + id + ", follow = false})' 2>/dev/null | grep -qx ok || hyprctl dispatch movetoworkspacesilent " + id
        ];
        dispatchProc.running = true;
    }

    onIsActiveMenuChanged: {
        if (isActiveMenu) refreshSpaces();
    }

    // Live updates on Hyprland workspace/window events while Spaces is visible.
    Connections {
        target: root
        function onHyprEvent(line) {
            if (!spacesRoot.isActiveMenu) return;
            if (line.startsWith("workspace>>") || line.startsWith("focusedmon>>") ||
                line.startsWith("openwindow>>") || line.startsWith("closewindow>>") ||
                line.startsWith("movewindow>>")) {
                debounceRefresh.restart();
            }
        }
    }

    Timer {
        id: debounceRefresh
        interval: 90
        onTriggered: spacesRoot.refreshSpaces()
    }

    Timer {
        interval: 3000
        running: spacesRoot.isActiveMenu
        repeat: true
        onTriggered: spacesRoot.refreshSpaces()
    }

    Process {
        id: dispatchProc
        command: []
        onExited: debounceRefresh.restart()
    }

    Process {
        id: spacesPoller
        command: [
            "python3", "-c",
            "import json, subprocess\n" +
            "kanji = ['一','二','三','四','五','六','七','八','九','十']\n" +
            "def jcmd(args):\n" +
            "    try: return json.loads(subprocess.check_output(['hyprctl', '-j'] + args, text=True, stderr=subprocess.DEVNULL))\n" +
            "    except Exception: return []\n" +
            "mons = [m for m in jcmd(['monitors']) if not str(m.get('name', '')).startswith('HEADLESS')]\n" +
            "mons.sort(key=lambda m: (m.get('x', 0), m.get('y', 0)))\n" +
            "wss = jcmd(['workspaces'])\n" +
            "clients = jcmd(['clients'])\n" +
            "ws_map = {}\n" +
            "for w in wss:\n" +
            "    wid = int(w.get('id', 0))\n" +
            "    if wid > 0: ws_map[wid] = w\n" +
            "apps_by_ws = {}\n" +
            "for c in clients:\n" +
            "    wid = int((c.get('workspace') or {}).get('id', 0))\n" +
            "    if wid <= 0: continue\n" +
            "    cls = str(c.get('class') or c.get('initialClass') or c.get('title') or '').strip()\n" +
            "    if not cls: continue\n" +
            "    short = cls.split('.')[-1]\n" +
            "    if short.startswith('steam_app_'): short = str(c.get('title') or short)[:16]\n" +
            "    apps_by_ws.setdefault(wid, []).append(short)\n" +
            "out = []\n" +
            "n_mons = len(mons)\n" +
            "for idx, m in enumerate(mons):\n" +
            "    name = str(m.get('name', ''))\n" +
            "    role = 'Primary' if idx == 0 else ('Secondary' if idx == 1 else f'Display {idx+1}')\n" +
            "    active_id = int((m.get('activeWorkspace') or {}).get('id', 0))\n" +
            "    hz = int(round(float(m.get('refreshRate', 60))))\n" +
            "    res = f\"{m.get('width', 0)}×{m.get('height', 0)}@{hz}Hz\"\n" +
            "    if n_mons == 2:\n" +
            "        ids = [1, 3, 5, 7, 9] if idx == 0 else [2, 4, 6, 8, 10]\n" +
            "    elif n_mons == 1:\n" +
            "        ids = list(range(1, 11))\n" +
            "    else:\n" +
            "        owned = sorted([wid for wid, w in ws_map.items() if w.get('monitor') == name and wid <= 10])\n" +
            "        ids = owned if owned else ([active_id] if active_id > 0 else [idx + 1])\n" +
            "    if active_id > 0 and active_id <= 10 and active_id not in ids:\n" +
            "        ids = sorted(ids + [active_id])\n" +
            "    ws_tiles = []\n" +
            "    for wid in ids:\n" +
            "        raw_apps = apps_by_ws.get(wid, [])\n" +
            "        uniq = []\n" +
            "        for a in raw_apps:\n" +
            "            if a not in uniq: uniq.append(a)\n" +
            "        wcount = int((ws_map.get(wid) or {}).get('windows', len(raw_apps)))\n" +
            "        ws_tiles.append({\n" +
            "            'id': wid,\n" +
            "            'kanji': kanji[wid - 1] if 1 <= wid <= 10 else str(wid),\n" +
            "            'active': wid == active_id,\n" +
            "            'occupied': wcount > 0,\n" +
            "            'windows': wcount,\n" +
            "            'apps': uniq[:2],\n" +
            "        })\n" +
            "    out.append({\n" +
            "        'name': name,\n" +
            "        'role': role,\n" +
            "        'focused': bool(m.get('focused', False)),\n" +
            "        'res': res,\n" +
            "        'workspaces': ws_tiles,\n" +
            "    })\n" +
            "print(json.dumps(out))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text.trim() || "[]");
                    if (Array.isArray(parsed)) spacesRoot.monitorsData = parsed;
                } catch (e) {}
            }
        }
    }

    // Per-monitor Spaces cards
    Repeater {
        model: spacesRoot.monitorsData
        delegate: Rectangle {
            id: monCard
            required property var modelData

            Layout.fillWidth: true
            implicitHeight: monCol.implicitHeight + Math.round(24 / spacesRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(13 / spacesRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: modelData.focused
                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55))
                : Qt.rgba(1, 1, 1, 0.08)

            ColumnLayout {
                id: monCol
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    margins: Math.round(12 / spacesRoot.screenScale)
                }
                spacing: Math.round(10 / spacesRoot.screenScale)

                // Monitor header row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8 / spacesRoot.screenScale)

                    Icon {
                        icon: "monitor"
                        font.pixelSize: Math.round(15 / spacesRoot.screenScale)
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }

                    Text {
                        text: (monCard.modelData.role || "").toUpperCase() + " · " + (monCard.modelData.name || "")
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        font.pixelSize: Math.round(11 / spacesRoot.screenScale)
                        font.bold: true
                        font.letterSpacing: 1.2
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }

                    Rectangle {
                        visible: !!monCard.modelData.focused
                        height: Math.round(18 / spacesRoot.screenScale)
                        width: focTxt.implicitWidth + Math.round(12 / spacesRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(9 / spacesRoot.screenScale)
                        color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24)
                        border.width: 1
                        border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.65) : Qt.rgba(0.55, 0.65, 1.0, 0.65)
                        Text {
                            id: focTxt
                            anchors.centerIn: parent
                            text: "FOCUSED"
                            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                            font.pixelSize: Math.round(8 / spacesRoot.screenScale)
                            font.bold: true
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: monCard.modelData.res || ""
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: Math.round(10 / spacesRoot.screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }

                // Workspace tiles grid (5 columns per row)
                GridLayout {
                    Layout.fillWidth: true
                    columns: 5
                    uniformCellWidths: true
                    rowSpacing: Math.round(8 / spacesRoot.screenScale)
                    columnSpacing: Math.round(8 / spacesRoot.screenScale)

                    Repeater {
                        model: monCard.modelData.workspaces || []
                        delegate: Rectangle {
                            id: wsTile
                            required property var modelData
                            readonly property bool isActive: !!modelData.active
                            readonly property bool isOccupied: !!modelData.occupied

                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(112 / spacesRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(12 / spacesRoot.screenScale)
                            color: isActive
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                                : (wsHov.hovered
                                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.16) : Qt.rgba(0.55, 0.65, 1.0, 0.16))
                                    : (isOccupied ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.035)))
                            border.width: isActive ? 2 : 1
                            border.color: isActive
                                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                : (wsHov.hovered
                                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.50) : Qt.rgba(0.55, 0.65, 1.0, 0.50))
                                    : (isOccupied ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.07)))
                            scale: wsTap.pressed ? 0.95 : 1.0
                            Behavior on scale { NumberAnimation { duration: 80 } }
                            Behavior on color { ColorAnimation { duration: 120 } }

                            // Top-left workspace number
                            Text {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.margins: Math.round(7 / spacesRoot.screenScale)
                                text: String(wsTile.modelData.id)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: Math.round(10 / spacesRoot.screenScale)
                                font.bold: true
                                color: wsTile.isActive
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }

                            // Top-right window count pill
                            Rectangle {
                                visible: (wsTile.modelData.windows || 0) > 0
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: Math.round(6 / spacesRoot.screenScale)
                                height: Math.round(17 / spacesRoot.screenScale)
                                width: Math.max(height, winCntTxt.implicitWidth + Math.round(8 / spacesRoot.screenScale))
                                radius: height / 2
                                color: wsTile.isActive
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : Qt.rgba(1, 1, 1, 0.16)
                                Text {
                                    id: winCntTxt
                                    anchors.centerIn: parent
                                    text: String(wsTile.modelData.windows || 0)
                                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                    font.pixelSize: Math.round(9 / spacesRoot.screenScale)
                                    font.bold: true
                                    color: wsTile.isActive
                                        ? (root.vibe ? root.vibe.background : "#0B1020")
                                        : (root.vibe ? root.vibe.text : "#F5F3F7")
                                }
                            }

                            // Center Kanji glyph
                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: Math.round(-7 / spacesRoot.screenScale)
                                text: wsTile.modelData.kanji || String(wsTile.modelData.id)
                                font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                font.pixelSize: Math.round(28 / spacesRoot.screenScale)
                                font.bold: true
                                color: wsTile.isActive
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (wsTile.isOccupied
                                        ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3"))
                                opacity: wsTile.isActive || wsTile.isOccupied ? 1.0 : 0.45
                            }

                            // Bottom app preview label
                            Text {
                                anchors {
                                    left: parent.left; right: parent.right; bottom: parent.bottom
                                    leftMargin: Math.round(5 / spacesRoot.screenScale)
                                    rightMargin: Math.round(5 / spacesRoot.screenScale)
                                    bottomMargin: Math.round(7 / spacesRoot.screenScale)
                                }
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: {
                                    const apps = wsTile.modelData.apps || [];
                                    if (apps.length === 0) return wsTile.isActive ? "Active" : "Empty";
                                    return apps.join(" · ");
                                }
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                font.pixelSize: Math.round(9 / spacesRoot.screenScale)
                                color: wsTile.isOccupied || wsTile.isActive
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                opacity: wsTile.isOccupied || wsTile.isActive ? 0.82 : 0.45
                            }

                            HoverHandler { id: wsHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                id: wsTap
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onTapped: (pt, button) => {
                                    if (button === Qt.RightButton) {
                                        spacesRoot.moveActiveToWorkspace(wsTile.modelData.id);
                                    } else {
                                        spacesRoot.focusWorkspace(wsTile.modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: spacesRoot.monitorsData.length > 0
        Layout.fillWidth: true
        text: "Left-click a space to switch · Right-click to move the active window there"
        font.pixelSize: Math.round(10 / spacesRoot.screenScale)
        font.family: root.vibe ? root.vibe.fontBody : "Inter"
        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    }
}
