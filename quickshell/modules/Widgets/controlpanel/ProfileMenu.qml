import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Profile & System Information menu: nickname, profile icon picker, and hardware/OS details.
ColumnLayout {
    id: profileRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: profileRoot.visible && (profileRoot.panel ? profileRoot.panel.panelOpen : false)

    readonly property string curNickname: profileRoot.panel
        ? profileRoot.panel.draftNickname
        : (root.profile ? root.profile.nickname : "")
    readonly property string curAvatarPath: profileRoot.panel
        ? profileRoot.panel.draftAvatarPath
        : (root.profile ? root.profile.effectiveAvatarPath : "")
    readonly property string previewAvatarUrl: curAvatarPath !== ""
        ? ("file://" + encodeURI(curAvatarPath).replace(/#/g, "%23").replace(/\?/g, "%3F"))
        : ""

    property var quickAvatars: []
    property var sysInfo: ({
        os: "",
        host: "",
        kernel: "",
        uptime: "",
        wm: "",
        cpu: "",
        gpu: "",
        ram: "",
        displays: "",
        packages: "",
        shell: ""
    })

    onIsActiveMenuChanged: {
        if (isActiveMenu) {
            sysInfoProc.running = false; sysInfoProc.running = true;
            quickPicsProc.running = false; quickPicsProc.running = true;
        }
    }

    // Native file chooser via zenity for picking any custom profile image.
    Process {
        id: filePickerProc
        command: [
            "zenity", "--file-selection",
            "--title=Choose Profile Icon",
            "--filename=" + Quickshell.env("HOME") + "/Pictures/",
            "--file-filter=Images | *.png *.jpg *.jpeg *.webp *.PNG *.JPG *.JPEG *.WEBP"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chosen = text.trim();
                if (chosen !== "" && profileRoot.panel) {
                    profileRoot.panel.draftAvatarPath = chosen;
                }
            }
        }
    }

    // Discovers quick-pick images from default avatar + ~/Pictures.
    Process {
        id: quickPicsProc
        command: [
            "python3", "-c",
            "import json, os\n" +
            "home = os.path.expanduser('~')\n" +
            "out = []\n" +
            "def_av = os.path.join(home, '.config', 'quickshell', 'avatar.png')\n" +
            "if os.path.isfile(def_av): out.append(def_av)\n" +
            "pics = os.path.join(home, 'Pictures')\n" +
            "if os.path.isdir(pics):\n" +
            "    files = []\n" +
            "    for fn in os.listdir(pics):\n" +
            "        if fn.lower().endswith(('.png', '.jpg', '.jpeg', '.webp')):\n" +
            "            fp = os.path.join(pics, fn)\n" +
            "            if os.path.isfile(fp): files.append((os.path.getmtime(fp), fp))\n" +
            "    files.sort(reverse=True)\n" +
            "    for _, fp in files[:10]:\n" +
            "        if fp not in out: out.append(fp)\n" +
            "print(json.dumps(out))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    if (Array.isArray(arr)) profileRoot.quickAvatars = arr;
                } catch (e) {}
            }
        }
    }

    // Collects hardware & OS summary once when opened.
    Process {
        id: sysInfoProc
        command: [
            "python3", "-c",
            "import json, os, platform, re, subprocess\n" +
            "def sh(cmd):\n" +
            "    try: return subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL).strip()\n" +
            "    except Exception: return ''\n" +
            "os_name = 'Linux'\n" +
            "if os.path.isfile('/etc/os-release'):\n" +
            "    for line in open('/etc/os-release'):\n" +
            "        if line.startswith('PRETTY_NAME='):\n" +
            "            os_name = line.split('=', 1)[1].strip().strip('\"'); break\n" +
            "cpu_model = ''; cores = os.cpu_count() or 0\n" +
            "if os.path.isfile('/proc/cpuinfo'):\n" +
            "    for line in open('/proc/cpuinfo'):\n" +
            "        if line.startswith('model name'):\n" +
            "            cpu_model = line.split(':', 1)[1].strip()\n" +
            "            cpu_model = re.sub(r'\\s+\\d+-Core Processor$', '', cpu_model)\n" +
            "            break\n" +
            "cpu_str = f'{cpu_model} ({cores}T)' if cpu_model else f'{cores} threads'\n" +
            "gpus = []\n" +
            "for line in sh(['lspci']).splitlines():\n" +
            "    if 'VGA compatible controller' in line or '3D controller' in line:\n" +
            "        m = re.findall(r'\\[([^\\]]+)\\]', line)\n" +
            "        desc = m[-1] if m else line.split(':', 2)[-1].strip()\n" +
            "        gpus.append(desc)\n" +
            "ram_gb = 0\n" +
            "if os.path.isfile('/proc/meminfo'):\n" +
            "    for line in open('/proc/meminfo'):\n" +
            "        if line.startswith('MemTotal:'):\n" +
            "            ram_gb = round(int(line.split()[1]) / 1048576.0, 1); break\n" +
            "hypr_v = ''\n" +
            "hv = sh(['hyprctl', 'version'])\n" +
            "m = re.search(r'Hyprland\\s+([0-9.]+)', hv)\n" +
            "if m: hypr_v = 'Hyprland ' + m.group(1)\n" +
            "else: hypr_v = os.environ.get('XDG_CURRENT_DESKTOP', 'Wayland')\n" +
            "mons = []\n" +
            "try:\n" +
            "    for mo in json.loads(sh(['hyprctl', '-j', 'monitors']) or '[]'):\n" +
            "        if not str(mo.get('name', '')).startswith('HEADLESS'):\n" +
            "            mons.append(f\"{mo['name']} {mo['width']}x{mo['height']}@{int(round(mo.get('refreshRate', 60)))}Hz\")\n" +
            "except Exception: pass\n" +
            "pkgs = sh(['bash', '-c', 'pacman -Q 2>/dev/null | wc -l'])\n" +
            "up = sh(['uptime', '-p']).replace('up ', '')\n" +
            "info = {\n" +
            "    'os': os_name,\n" +
            "    'host': f\"{os.environ.get('USER', 'user')}@{platform.node()}\",\n" +
            "    'kernel': platform.release(),\n" +
            "    'uptime': up,\n" +
            "    'wm': hypr_v,\n" +
            "    'cpu': cpu_str,\n" +
            "    'gpu': ' / '.join(gpus[:2]) if gpus else 'Unknown',\n" +
            "    'ram': f'{ram_gb} GB',\n" +
            "    'displays': ', '.join(mons) if mons else 'Unknown',\n" +
            "    'packages': (pkgs + ' (pacman)') if pkgs else '',\n" +
            "    'shell': os.path.basename(os.environ.get('SHELL', 'bash'))\n" +
            "}\n" +
            "print(json.dumps(info))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text.trim());
                    if (parsed) profileRoot.sysInfo = parsed;
                } catch (e) {}
            }
        }
    }

    // ── Card 1: Profile Identity (Avatar & Nickname) ───────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: profCardCol.implicitHeight + Math.round(24 / profileRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / profileRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: profCardCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(12 / profileRoot.screenScale) }
            spacing: Math.round(10 / profileRoot.screenScale)

            Text {
                text: "PROFILE"
                font.pixelSize: Math.round(10 / profileRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(14 / profileRoot.screenScale)

                // Large circular avatar preview (click to browse)
                Rectangle {
                    id: avatarCircle
                    Layout.preferredWidth: Math.round(72 / profileRoot.screenScale)
                    Layout.preferredHeight: Math.round(72 / profileRoot.screenScale)
                    radius: width / 2
                    color: Qt.rgba(0, 0, 0, 0.28)
                    border.width: 2
                    border.color: root.vibe ? root.vibe.accent : "#8EA6FF"

                    Item {
                        id: previewMask
                        anchors.fill: parent
                        anchors.margins: 2
                        visible: false
                        layer.enabled: true
                        Rectangle { anchors.fill: parent; radius: width / 2; color: "white" }
                    }

                    Image {
                        id: previewImg
                        anchors.fill: parent
                        anchors.margins: 2
                        source: profileRoot.previewAvatarUrl
                        cache: false
                        sourceSize: Qt.size(Math.round(144 / profileRoot.screenScale), Math.round(144 / profileRoot.screenScale))
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        visible: status === Image.Ready
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: previewMask
                        }
                    }

                    Icon {
                        anchors.centerIn: parent
                        icon: "person"
                        font.pixelSize: Math.round(32 / profileRoot.screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        visible: previewImg.status !== Image.Ready
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: width / 2
                        color: Qt.rgba(0, 0, 0, 0.45)
                        opacity: avHov.hovered ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Icon {
                            anchors.centerIn: parent
                            icon: "photo_camera"
                            font.pixelSize: Math.round(20 / profileRoot.screenScale)
                            color: "#FFFFFF"
                        }
                    }

                    HoverHandler { id: avHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { filePickerProc.running = false; filePickerProc.running = true; } }
                }

                // Nickname input + actions
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / profileRoot.screenScale)

                    Text {
                        text: "Nickname"
                        font.pixelSize: Math.round(10 / profileRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(32 / profileRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / profileRoot.screenScale)
                        color: Qt.rgba(0, 0, 0, 0.25)
                        border.width: 1
                        border.color: nickInput.activeFocus
                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                            : Qt.rgba(1, 1, 1, 0.10)

                        Text {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 10 }
                            visible: nickInput.text === "" && !nickInput.activeFocus
                            text: Quickshell.env("USER") || "Enter nickname…"
                            font.pixelSize: Math.round(12 / profileRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                            color: Qt.rgba(1, 1, 1, 0.35)
                        }

                        TextInput {
                            id: nickInput
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            verticalAlignment: TextInput.AlignVCenter
                            text: profileRoot.curNickname
                            onTextEdited: if (profileRoot.panel) profileRoot.panel.draftNickname = text
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                            font.pixelSize: Math.round(12 / profileRoot.screenScale)
                            font.weight: Font.Medium
                            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                            clip: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(6 / profileRoot.screenScale)

                        Rectangle {
                            Layout.preferredHeight: Math.round(26 / profileRoot.screenScale)
                            implicitWidth: browseRow.implicitWidth + Math.round(16 / profileRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(7 / profileRoot.screenScale)
                            color: brHov.hovered
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.32) : Qt.rgba(0.55, 0.65, 1.0, 0.32))
                                : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.18) : Qt.rgba(0.55, 0.65, 1.0, 0.18))
                            border.width: 1
                            border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55)

                            RowLayout {
                                id: browseRow; anchors.centerIn: parent; spacing: Math.round(5 / profileRoot.screenScale)
                                Icon { icon: "upload"; font.pixelSize: Math.round(13 / profileRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                                Text { text: "Choose Icon…"; font.pixelSize: Math.round(10 / profileRoot.screenScale); font.bold: true; font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"; color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                            }
                            HoverHandler { id: brHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { filePickerProc.running = false; filePickerProc.running = true; } }
                        }

                        Rectangle {
                            Layout.preferredHeight: Math.round(26 / profileRoot.screenScale)
                            implicitWidth: resetTxt.implicitWidth + Math.round(16 / profileRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(7 / profileRoot.screenScale)
                            color: rstHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                            Text {
                                id: resetTxt; anchors.centerIn: parent; text: "Reset"
                                font.pixelSize: Math.round(10 / profileRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                            HoverHandler { id: rstHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    if (profileRoot.panel && root.profile) {
                                        profileRoot.panel.draftAvatarPath = root.profile.defaultAvatarPath;
                                    }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }
                }
            }

            // Quick-pick thumbnails strip from ~/Pictures
            ColumnLayout {
                visible: profileRoot.quickAvatars.length > 1
                Layout.fillWidth: true
                spacing: Math.round(5 / profileRoot.screenScale)

                Text {
                    text: "QUICK PICK FROM PICTURES"
                    font.pixelSize: Math.round(9 / profileRoot.screenScale); font.bold: true; font.letterSpacing: 1.2
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(44 / profileRoot.screenScale)
                    orientation: ListView.Horizontal
                    spacing: Math.round(7 / profileRoot.screenScale)
                    clip: true
                    model: profileRoot.quickAvatars
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: thumbItem
                        required property string modelData
                        readonly property bool sel: profileRoot.curAvatarPath === modelData
                        width: Math.round(42 / profileRoot.screenScale)
                        height: width
                        radius: width / 2
                        color: Qt.rgba(0, 0, 0, 0.25)
                        border.width: sel ? 2 : 1
                        border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.12)

                        Item {
                            id: tMask; anchors.fill: parent; anchors.margins: 2; visible: false; layer.enabled: true
                            Rectangle { anchors.fill: parent; radius: width / 2; color: "white" }
                        }
                        Image {
                            anchors.fill: parent; anchors.margins: 2
                            source: "file://" + encodeURI(thumbItem.modelData).replace(/#/g, "%23").replace(/\?/g, "%3F")
                            sourceSize: Qt.size(Math.round(84 / profileRoot.screenScale), Math.round(84 / profileRoot.screenScale))
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            layer.enabled: status === Image.Ready
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: tMask }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (profileRoot.panel) profileRoot.panel.draftAvatarPath = thumbItem.modelData }
                    }
                }
            }
        }
    }

    // ── Card 2: System Information ─────────────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: sysCardCol.implicitHeight + Math.round(24 / profileRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / profileRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: sysCardCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(12 / profileRoot.screenScale) }
            spacing: Math.round(8 / profileRoot.screenScale)

            Text {
                text: "SYSTEM INFORMATION"
                font.pixelSize: Math.round(10 / profileRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Repeater {
                model: [
                    { label: "OS",       value: profileRoot.sysInfo.os,       icon: "computer" },
                    { label: "Host",     value: profileRoot.sysInfo.host,     icon: "badge" },
                    { label: "Kernel",   value: profileRoot.sysInfo.kernel,   icon: "terminal" },
                    { label: "Desktop",  value: profileRoot.sysInfo.wm,       icon: "window" },
                    { label: "CPU",      value: profileRoot.sysInfo.cpu,      icon: "memory" },
                    { label: "GPU",      value: profileRoot.sysInfo.gpu,      icon: "videogame_asset" },
                    { label: "Memory",   value: profileRoot.sysInfo.ram,      icon: "storage" },
                    { label: "Displays", value: profileRoot.sysInfo.displays, icon: "monitor" },
                    { label: "Uptime",   value: profileRoot.sysInfo.uptime,   icon: "schedule" },
                    { label: "Packages", value: profileRoot.sysInfo.packages, icon: "inventory_2" }
                ]
                delegate: RowLayout {
                    id: specRow
                    required property var modelData
                    visible: !!(modelData.value && String(modelData.value).trim() !== "")
                    Layout.fillWidth: true
                    spacing: Math.round(8 / profileRoot.screenScale)

                    Icon {
                        icon: specRow.modelData.icon
                        font.pixelSize: Math.round(13 / profileRoot.screenScale)
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    Text {
                        Layout.preferredWidth: Math.round(72 / profileRoot.screenScale)
                        text: specRow.modelData.label
                        font.pixelSize: Math.round(10 / profileRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: specRow.modelData.value || ""
                        elide: Text.ElideRight
                        font.pixelSize: Math.round(11 / profileRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                }
            }
        }
    }
}
