import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Live Hyprland keybind cheatsheet parsed from `hyprctl binds -j` + Lua/conf comments.
ColumnLayout {
    id: kbRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: kbRoot.visible && (kbRoot.panel ? kbRoot.panel.panelOpen : false)

    property var allBinds: []
    property string searchQuery: ""
    property string activeCategory: "All"
    property bool loading: false

    readonly property var categories: {
        const order = ["All", "Shell & Apps", "Windows", "Workspaces", "Media", "Mouse", "Other"];
        const present = { "All": true };
        for (let i = 0; i < allBinds.length; i++) {
            const c = allBinds[i].category || "Other";
            present[c] = true;
        }
        return order.filter(c => !!present[c]);
    }

    readonly property var filteredBinds: {
        const q = searchQuery.trim().toLowerCase();
        const cat = activeCategory;
        const out = [];
        for (let i = 0; i < allBinds.length; i++) {
            const b = allBinds[i];
            if (cat !== "All" && b.category !== cat) continue;
            if (q !== "") {
                const hay = (b.combo + " " + b.desc + " " + b.detail + " " + b.category).toLowerCase();
                if (hay.indexOf(q) === -1) continue;
            }
            out.push(b);
        }
        return out;
    }

    function refreshBinds() {
        loading = true;
        bindsQuery.running = false;
        bindsQuery.running = true;
    }

    onIsActiveMenuChanged: {
        if (isActiveMenu) refreshBinds();
    }

    // Queries `hyprctl binds -j` and enriches opaque Lua closures from ~/.config/hypr/.
    Process {
        id: bindsQuery
        command: [
            "python3", "-c",
            "import glob, json, os, re, subprocess\n" +
            "\n" +
            "MOD_BITS = [(64, 'SUPER'), (4, 'CTRL'), (8, 'ALT'), (1, 'SHIFT')]\n" +
            "KEY_LABELS = {\n" +
            "    'return': 'Return', 'kp_enter': 'Enter', 'space': 'Space', 'escape': 'Esc',\n" +
            "    'grave': '`', 'slash': '/', 'backslash': '\\\\', 'minus': '-', 'equal': '=',\n" +
            "    'print': 'Print', 'up': '↑', 'down': '↓', 'left': '←', 'right': '→',\n" +
            "    'mouse_down': 'Scroll ↓', 'mouse_up': 'Scroll ↑',\n" +
            "    'mouse:272': 'LMB', 'mouse:273': 'RMB', 'mouse:274': 'MMB',\n" +
            "    'xf86audioraisevolume': 'Vol +', 'xf86audiolowervolume': 'Vol -',\n" +
            "    'xf86audiomute': 'Mute', 'xf86audioplay': 'Play/Pause',\n" +
            "    'xf86audionext': 'Next', 'xf86audioprev': 'Prev',\n" +
            "    'xf86monbrightnessup': 'Bright +', 'xf86monbrightnessdown': 'Bright -',\n" +
            "}\n" +
            "DIR_LABELS = {'l': 'left', 'r': 'right', 'u': 'up', 'd': 'down', 'left': 'left', 'right': 'right', 'up': 'up', 'down': 'down'}\n" +
            "\n" +
            "def mods_from_mask(mask):\n" +
            "    return [name for bit, name in MOD_BITS if mask & bit]\n" +
            "\n" +
            "def pretty_key(k):\n" +
            "    lk = str(k or '').strip()\n" +
            "    if lk.lower() in KEY_LABELS: return KEY_LABELS[lk.lower()]\n" +
            "    return lk.upper() if len(lk) == 1 else lk\n" +
            "\n" +
            "def parse_lua_hints():\n" +
            "    hints = {}\n" +
            "    vars_map = {}\n" +
            "    files = sorted(glob.glob(os.path.expanduser('~/.config/hypr/conf.d/*.lua')))\n" +
            "    main_lua = os.path.expanduser('~/.config/hypr/hyprland.lua')\n" +
            "    if os.path.isfile(main_lua): files.append(main_lua)\n" +
            "    for path in files:\n" +
            "        try: lines = open(path, encoding='utf-8').read().splitlines()\n" +
            "        except Exception: continue\n" +
            "        for ln in lines:\n" +
            "            vm = re.match(r'^\\s*local\\s+(\\w+)\\s*=\\s*[\"\\x27]([A-Za-z_]+)[\"\\x27]', ln)\n" +
            "            if vm: vars_map[vm.group(1)] = vm.group(2).upper()\n" +
            "        last_comment = ''\n" +
            "        for idx, ln in enumerate(lines):\n" +
            "            s = ln.strip()\n" +
            "            if s.startswith('--'):\n" +
            "                c = s.lstrip('-').strip().rstrip('.')\n" +
            "                if c: last_comment = c\n" +
            "                continue\n" +
            "            if not s:\n" +
            "                last_comment = ''\n" +
            "                continue\n" +
            "            if 'hl.bind(' not in s: continue\n" +
            "            chunk = [s]\n" +
            "            for nxt in lines[idx+1:min(len(lines), idx+6)]:\n" +
            "                ns = nxt.strip()\n" +
            "                if not ns or ns.startswith('--') or 'hl.bind(' in ns: break\n" +
            "                chunk.append(ns)\n" +
            "            snippet = ' '.join(chunk)\n" +
            "            m = re.search(r'hl\\.bind\\(([^,]+),\\s*(.+)', snippet)\n" +
            "            if not m: continue\n" +
            "            lhs, rhs = m.group(1).strip(), m.group(2).strip()\n" +
            "            for vn, vv in vars_map.items():\n" +
            "                lhs = re.sub(r'\\b' + re.escape(vn) + r'\\b', f'\"{vv}\"', lhs)\n" +
            "            parts = re.findall(r'[\"\\x27]([^\"\\x27]+)[\"\\x27]', lhs)\n" +
            "            tokens = [t.strip() for p in parts for t in p.split('+') if t.strip()]\n" +
            "            if not tokens: continue\n" +
            "            mask = 0; key_tok = ''\n" +
            "            for tok in tokens:\n" +
            "                ut = tok.upper()\n" +
            "                if ut in ('SUPER', 'MOD4', 'WIN', 'LOGO'): mask |= 64\n" +
            "                elif ut in ('CTRL', 'CONTROL'): mask |= 4\n" +
            "                elif ut in ('ALT', 'MOD1'): mask |= 8\n" +
            "                elif ut == 'SHIFT': mask |= 1\n" +
            "                else: key_tok = tok.lower()\n" +
            "            if not key_tok: continue\n" +
            "            cmd_m = re.search(r'exec_cmd\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"', rhs) or re.search(r'exec_cmd\\(\\s*\\x27([^\\x27]*)\\x27', rhs)\n" +
            "            dir_m = re.search(r'direction\\s*=\\s*[\"\\x27]([^\"\\x27]+)[\"\\x27]', rhs)\n" +
            "            vert_m = re.search(r'vertMove\\([\"\\x27]([^\"\\x27]+)[\"\\x27]\\)', rhs)\n" +
            "            action = ''\n" +
            "            if 'window.close' in rhs: action = 'Close active window'\n" +
            "            elif 'window.float' in rhs: action = 'Toggle floating window'\n" +
            "            elif 'window.drag' in rhs: action = 'Drag / move window'\n" +
            "            elif 'window.resize' in rhs: action = 'Resize window'\n" +
            "            elif 'window.swap' in rhs and dir_m: action = 'Swap window ' + DIR_LABELS.get(dir_m.group(1).lower(), dir_m.group(1))\n" +
            "            elif vert_m: action = 'Smart move / split ' + DIR_LABELS.get(vert_m.group(1).lower(), vert_m.group(1))\n" +
            "            elif 'dsp.focus' in rhs and dir_m: action = 'Focus window ' + DIR_LABELS.get(dir_m.group(1).lower(), dir_m.group(1))\n" +
            "            elif cmd_m: action = cmd_m.group(1)\n" +
            "            hints[(mask, key_tok)] = {'comment': last_comment, 'action': action}\n" +
            "    return hints\n" +
            "\n" +
            "def humanize_cmd(cmd, comment):\n" +
            "    c = (cmd or '').strip()\n" +
            "    lc = c.lower()\n" +
            "    if 'lock.sh' in lc or 'lockscreen' in lc: return 'Lock session', 'Shell & Apps'\n" +
            "    if 'controlpanel openSection keybinds'.lower() in lc: return 'Open Keybinds Cheatsheet', 'Shell & Apps'\n" +
            "    if 'controlpanel toggle' in lc: return 'Toggle Control Panel', 'Shell & Apps'\n" +
            "    if 'launcher_toggle' in lc: return 'Toggle App Launcher', 'Shell & Apps'\n" +
            "    if 'screenshot_toggle' in lc: return 'Open Screenshot Dialog', 'Shell & Apps'\n" +
            "    if 'omarchy.power' in lc: return 'Toggle Power Menu', 'Shell & Apps'\n" +
            "    if 'workspacewheel' in lc: return 'Step Workspace Selector Wheel', 'Workspaces'\n" +
            "    if 'toggledragon' in lc: return 'Toggle Desktop Widget Edit Mode', 'Shell & Apps'\n" +
            "    if 'smart-move-silent' in lc: return 'Silently move window to workspace', 'Workspaces'\n" +
            "    if 'set-sink-volume' in lc and '+' in lc: return 'Volume up (+2%)', 'Media'\n" +
            "    if 'set-sink-volume' in lc and '-' in lc: return 'Volume down (-2%)', 'Media'\n" +
            "    if 'set-sink-mute' in lc: return 'Toggle audio mute', 'Media'\n" +
            "    if 'playerctl play-pause' in lc: return 'Play / Pause media', 'Media'\n" +
            "    if 'playerctl next' in lc: return 'Next media track', 'Media'\n" +
            "    if 'playerctl previous' in lc: return 'Previous media track', 'Media'\n" +
            "    if 'floating terminal' in lc: return 'Open floating terminal', 'Shell & Apps'\n" +
            "    if lc == 'kitty': return 'Open terminal (Kitty)', 'Shell & Apps'\n" +
            "    if lc == 'qutebrowser': return 'Open browser (Qutebrowser)', 'Shell & Apps'\n" +
            "    if comment: return comment, 'Shell & Apps'\n" +
            "    return (c[:52] + ('…' if len(c) > 52 else '')), 'Shell & Apps'\n" +
            "\n" +
            "try:\n" +
            "    raw = json.loads(subprocess.check_output(['hyprctl', 'binds', '-j'], text=True, timeout=3))\n" +
            "except Exception:\n" +
            "    raw = []\n" +
            "\n" +
            "hints = parse_lua_hints()\n" +
            "entries = []\n" +
            "ws_groups = {}\n" +
            "for b in raw:\n" +
            "    mask = int(b.get('modmask') or 0)\n" +
            "    key = str(b.get('key') or '')\n" +
            "    if not key: continue\n" +
            "    disp = str(b.get('dispatcher') or '')\n" +
            "    arg = str(b.get('arg') or '')\n" +
            "    desc = str(b.get('description') or '').strip()\n" +
            "    is_mouse = bool(b.get('mouse')) or key.startswith('mouse')\n" +
            "    locked = bool(b.get('locked'))\n" +
            "    repeat = bool(b.get('repeat'))\n" +
            "    submap = str(b.get('submap') or '')\n" +
            "    hint = hints.get((mask, key.lower()), {})\n" +
            "    detail = ''\n" +
            "    cat = 'Other'\n" +
            "\n" +
            "    # Group numbered workspace 1..9/0 binds into compact single rows.\n" +
            "    if key in ('0','1','2','3','4','5','6','7','8','9') and mask in (64, 65, 68):\n" +
            "        if disp in ('HL.Dispatcher(focus)', 'workspace'):\n" +
            "            gk = (mask, 'ws_focus')\n" +
            "            ws_groups.setdefault(gk, []).append(key)\n" +
            "            continue\n" +
            "        if disp in ('HL.Dispatcher(move)', 'movetoworkspace'):\n" +
            "            gk = (mask, 'ws_move')\n" +
            "            ws_groups.setdefault(gk, []).append(key)\n" +
            "            continue\n" +
            "        if disp == 'movetoworkspacesilent' or (disp == 'HL.Dispatcher(exec_cmd)' and mask == 68):\n" +
            "            gk = (mask, 'ws_silent')\n" +
            "            ws_groups.setdefault(gk, []).append(key)\n" +
            "            continue\n" +
            "\n" +
            "    is_opaque_lua = disp.startswith('HL.Dispatcher(') or disp.startswith('function:')\n" +
            "    if desc:\n" +
            "        final_desc = desc\n" +
            "        if not is_opaque_lua and arg: detail = f'{disp} {arg}'.strip()\n" +
            "        elif hint.get('action'): detail = hint['action']\n" +
            "        cat = 'Mouse' if is_mouse else ('Media' if key.startswith('XF86') else 'Shell & Apps')\n" +
            "    elif is_opaque_lua:\n" +
            "        act = hint.get('action', '')\n" +
            "        cmt = hint.get('comment', '')\n" +
            "        if disp == 'HL.Dispatcher(close)': final_desc, cat = 'Close active window', 'Windows'\n" +
            "        elif disp == 'HL.Dispatcher(float)': final_desc, cat = 'Toggle floating window', 'Windows'\n" +
            "        elif disp == 'HL.Dispatcher(drag)': final_desc, cat = 'Drag / move window', 'Mouse'\n" +
            "        elif disp == 'HL.Dispatcher(resize)': final_desc, cat = 'Resize window', 'Mouse'\n" +
            "        elif disp == 'HL.Dispatcher(focus)': final_desc, cat = (act or 'Focus window'), 'Windows'\n" +
            "        elif disp == 'HL.Dispatcher(swap)': final_desc, cat = (act or 'Swap window'), 'Windows'\n" +
            "        elif act:\n" +
            "            if act.startswith(('Smart move', 'Swap window', 'Focus window', 'Close ', 'Toggle floating')):\n" +
            "                final_desc, cat = act, 'Windows'\n" +
            "            else:\n" +
            "                final_desc, cat = humanize_cmd(act, cmt)\n" +
            "                if not any(x in act for x in ('sh -c', '&&')) and act.lower() != final_desc.lower():\n" +
            "                    detail = act\n" +
            "        elif cmt:\n" +
            "            final_desc = cmt\n" +
            "            cat = 'Windows' if 'window' in cmt.lower() or 'split' in cmt.lower() else 'Shell & Apps'\n" +
            "        else:\n" +
            "            final_desc = disp.replace('HL.Dispatcher(', '').rstrip(')') if disp.startswith('HL.Dispatcher(') else 'Lua action'\n" +
            "            cat = 'Mouse' if is_mouse else 'Other'\n" +
            "    else:\n" +
            "        if disp == 'exec':\n" +
            "            final_desc, cat = humanize_cmd(arg, '')\n" +
            "            detail = arg\n" +
            "        elif disp in ('killactive', 'togglefloating', 'movefocus', 'swapwindow', 'fullscreen', 'togglesplit'):\n" +
            "            final_desc = f'{disp} {arg}'.strip()\n" +
            "            cat = 'Windows'\n" +
            "        elif disp in ('workspace', 'movetoworkspace', 'movetoworkspacesilent', 'togglespecialworkspace'):\n" +
            "            final_desc = f'{disp} {arg}'.strip()\n" +
            "            cat = 'Workspaces'\n" +
            "        elif disp in ('movewindow', 'resizewindow'):\n" +
            "            final_desc = 'Drag / move window' if disp == 'movewindow' else 'Resize window'\n" +
            "            cat = 'Mouse'\n" +
            "        else:\n" +
            "            final_desc = f'{disp} {arg}'.strip() or 'Custom action'\n" +
            "            cat = 'Mouse' if is_mouse else ('Media' if key.startswith('XF86') else 'Other')\n" +
            "\n" +
            "    if is_mouse and cat == 'Shell & Apps' and 'workspace' not in final_desc.lower():\n" +
            "        cat = 'Mouse'\n" +
            "    if key.startswith('XF86'):\n" +
            "        cat = 'Media'\n" +
            "\n" +
            "    mods = mods_from_mask(mask)\n" +
            "    key_lbl = pretty_key(key)\n" +
            "    caps = mods + [key_lbl]\n" +
            "    entries.append({\n" +
            "        'caps': caps,\n" +
            "        'combo': ' + '.join(caps),\n" +
            "        'desc': final_desc,\n" +
            "        'detail': detail,\n" +
            "        'category': cat,\n" +
            "        'locked': locked,\n" +
            "        'repeat': repeat,\n" +
            "        'submap': submap,\n" +
            "    })\n" +
            "\n" +
            "WS_META = {\n" +
            "    'ws_focus': 'Switch to workspace 1–10',\n" +
            "    'ws_move': 'Move active window to workspace 1–10',\n" +
            "    'ws_silent': 'Silently move window to workspace 1–10',\n" +
            "}\n" +
            "for (mask, kind), keys in sorted(ws_groups.items()):\n" +
            "    mods = mods_from_mask(mask)\n" +
            "    rng = '1..0' if len(keys) >= 9 else ','.join(sorted(keys))\n" +
            "    caps = mods + [rng]\n" +
            "    entries.append({\n" +
            "        'caps': caps,\n" +
            "        'combo': ' + '.join(caps),\n" +
            "        'desc': WS_META[kind],\n" +
            "        'detail': '',\n" +
            "        'category': 'Workspaces',\n" +
            "        'locked': False,\n" +
            "        'repeat': False,\n" +
            "        'submap': '',\n" +
            "    })\n" +
            "\n" +
            "cat_rank = {'Shell & Apps': 0, 'Windows': 1, 'Workspaces': 2, 'Media': 3, 'Mouse': 4, 'Other': 5}\n" +
            "entries.sort(key=lambda e: (cat_rank.get(e['category'], 9), e['combo']))\n" +
            "print(json.dumps(entries))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                kbRoot.loading = false;
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    if (Array.isArray(arr)) kbRoot.allBinds = arr;
                } catch (e) {
                    kbRoot.allBinds = [];
                }
            }
        }
        onExited: kbRoot.loading = false
    }

    // Search + Refresh bar
    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(6 / kbRoot.screenScale)

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(32 / kbRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(8 / kbRoot.screenScale)
            color: Qt.rgba(0, 0, 0, 0.25)
            border.width: 1
            border.color: searchField.activeFocus
                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                : Qt.rgba(1, 1, 1, 0.10)

            RowLayout {
                anchors { fill: parent; leftMargin: Math.round(10 / kbRoot.screenScale); rightMargin: Math.round(8 / kbRoot.screenScale) }
                spacing: Math.round(6 / kbRoot.screenScale)

                Icon {
                    icon: "search"
                    font.pixelSize: Math.round(14 / kbRoot.screenScale)
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: searchField.text === "" && !searchField.activeFocus
                        text: "Filter keybinds (e.g. lock, workspace, super, kitty)…"
                        font.pixelSize: Math.round(11 / kbRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: Qt.rgba(1, 1, 1, 0.35)
                    }

                    TextInput {
                        id: searchField
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        font.pixelSize: Math.round(11 / kbRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        clip: true
                        onTextChanged: kbRoot.searchQuery = text
                    }
                }

                Rectangle {
                    visible: searchField.text !== ""
                    Layout.preferredWidth: Math.round(18 / kbRoot.screenScale)
                    Layout.preferredHeight: Math.round(18 / kbRoot.screenScale)
                    radius: width / 2
                    color: Qt.rgba(1, 1, 1, 0.12)
                    Icon { anchors.centerIn: parent; icon: "close"; font.pixelSize: Math.round(11 / kbRoot.screenScale); color: root.vibe ? root.vibe.text : "#F5F3F7" }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: searchField.text = "" }
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: Math.round(32 / kbRoot.screenScale)
            Layout.preferredHeight: Math.round(32 / kbRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(8 / kbRoot.screenScale)
            color: refHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
            Icon {
                anchors.centerIn: parent
                icon: "refresh"
                font.pixelSize: Math.round(14 / kbRoot.screenScale)
                color: kbRoot.loading
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : (root.vibe ? root.vibe.text : "#F5F3F7")
            }
            HoverHandler { id: refHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: kbRoot.refreshBinds() }
        }
    }

    // Category filter chips
    Flow {
        Layout.fillWidth: true
        spacing: Math.round(6 / kbRoot.screenScale)

        Repeater {
            model: kbRoot.categories
            delegate: Rectangle {
                id: catChip
                required property string modelData
                readonly property bool sel: kbRoot.activeCategory === modelData
                height: Math.round(24 / kbRoot.screenScale)
                width: catTxt.implicitWidth + Math.round(16 / kbRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(7 / kbRoot.screenScale)
                color: sel
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                    : (catHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05))
                border.width: 1
                border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)

                Text {
                    id: catTxt
                    anchors.centerIn: parent
                    text: catChip.modelData
                    font.pixelSize: Math.round(10 / kbRoot.screenScale)
                    font.bold: catChip.sel
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: catChip.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                HoverHandler { id: catHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: kbRoot.activeCategory = catChip.modelData }
            }
        }
    }

    // Keybinds list card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: listCol.implicitHeight + Math.round(20 / kbRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / kbRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: listCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / kbRoot.screenScale) }
            spacing: Math.round(6 / kbRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "ACTIVE HYPRLAND KEYBINDS"
                    font.pixelSize: Math.round(10 / kbRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }
                Text {
                    text: kbRoot.filteredBinds.length + " shown"
                    font.pixelSize: Math.round(9 / kbRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            Text {
                visible: kbRoot.filteredBinds.length === 0
                Layout.fillWidth: true
                text: kbRoot.loading ? "Reading active keybinds from Hyprland…" : "No matching keybinds."
                font.pixelSize: Math.round(11 / kbRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }

            Repeater {
                model: kbRoot.filteredBinds
                delegate: Rectangle {
                    id: rowRect
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: rowLayout.implicitHeight + Math.round(12 / kbRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / kbRoot.screenScale)
                    color: rowHov.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.18)

                    HoverHandler { id: rowHov }

                    RowLayout {
                        id: rowLayout
                        anchors {
                            left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                            leftMargin: Math.round(9 / kbRoot.screenScale); rightMargin: Math.round(9 / kbRoot.screenScale)
                        }
                        spacing: Math.round(10 / kbRoot.screenScale)

                        // Styled keycap pills
                        Flow {
                            Layout.preferredWidth: Math.round(185 / kbRoot.screenScale)
                            spacing: Math.round(4 / kbRoot.screenScale)

                            Repeater {
                                model: rowRect.modelData.caps || []
                                delegate: Rectangle {
                                    id: capPill
                                    required property string modelData
                                    readonly property bool isMod: modelData === "SUPER" || modelData === "SHIFT" || modelData === "CTRL" || modelData === "ALT"
                                    height: Math.round(20 / kbRoot.screenScale)
                                    width: capTxt.implicitWidth + Math.round(10 / kbRoot.screenScale)
                                    radius: root.sharpCorners ? 0 : Math.round(5 / kbRoot.screenScale)
                                    color: isMod
                                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                                        : Qt.rgba(1, 1, 1, 0.10)
                                    border.width: 1
                                    border.color: isMod
                                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55))
                                        : Qt.rgba(1, 1, 1, 0.16)

                                    Text {
                                        id: capTxt
                                        anchors.centerIn: parent
                                        text: capPill.modelData
                                        font.pixelSize: Math.round(9 / kbRoot.screenScale)
                                        font.bold: true
                                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                        color: capPill.isMod
                                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                            : (root.vibe ? root.vibe.text : "#F5F3F7")
                                    }
                                }
                            }
                        }

                        // Action description + optional command detail
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: Math.round(2 / kbRoot.screenScale)

                            Text {
                                Layout.fillWidth: true
                                text: rowRect.modelData.desc || ""
                                elide: Text.ElideRight
                                font.pixelSize: Math.round(11 / kbRoot.screenScale)
                                font.weight: Font.Medium
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }

                            Text {
                                visible: !!(rowRect.modelData.detail && rowRect.modelData.detail !== "")
                                Layout.fillWidth: true
                                text: rowRect.modelData.detail || ""
                                elide: Text.ElideRight
                                font.pixelSize: Math.round(9 / kbRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }

                        // Category tag
                        Rectangle {
                            visible: kbRoot.activeCategory === "All"
                            Layout.preferredHeight: Math.round(18 / kbRoot.screenScale)
                            implicitWidth: rowCatTxt.implicitWidth + Math.round(10 / kbRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(5 / kbRoot.screenScale)
                            color: Qt.rgba(1, 1, 1, 0.06)

                            Text {
                                id: rowCatTxt
                                anchors.centerIn: parent
                                text: rowRect.modelData.category || ""
                                font.pixelSize: Math.round(9 / kbRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }
                    }
                }
            }
        }
    }
}
