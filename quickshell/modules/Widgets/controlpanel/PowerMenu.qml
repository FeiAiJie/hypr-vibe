import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Power & Session menu: Power Profile, Session actions (via PowerConfirm), and Display/Hyprland controls.
ColumnLayout {
    id: powerRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: powerRoot.visible && (powerRoot.panel ? powerRoot.panel.panelOpen : false)

    property string powerProfile: "performance"
    property string uptimeStr: ""
    property string kernelStr: ""
    property var deviceBatteries: []

    readonly property var profiles: [
        { id: "power-saver", label: "Power Saver", icon: "eco" },
        { id: "balanced",    label: "Balanced",    icon: "balance" },
        { id: "performance", label: "Performance", icon: "bolt" }
    ]

    readonly property var actions: [
        { icon: "lock",               label: "Lock",      danger: false, cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/lock.sh\""] },
        { icon: "bedtime",            label: "Suspend",   danger: false, cmd: ["bash", "-c", "systemctl suspend || systemctl suspend -i"] },
        { icon: "snooze",             label: "Hibernate", danger: false, cmd: ["bash", "-c", "systemctl hibernate || systemctl hibernate -i"] },
        { icon: "logout",             label: "Log Out",   danger: false, cmd: ["bash", "-c", "uwsm check is-active >/dev/null 2>&1 && uwsm stop || hyprctl dispatch 'hl.dsp.exit()'"] },
        { icon: "restart_alt",        label: "Reboot",    danger: true,  cmd: ["bash", "-c", "systemctl reboot || systemctl reboot -i"] },
        { icon: "power_settings_new", label: "Shutdown",  danger: true,  cmd: ["bash", "-c", "systemctl poweroff || systemctl poweroff -i"] }
    ]

    onIsActiveMenuChanged: {
        if (isActiveMenu) {
            profileQuery.running = false; profileQuery.running = true;
            sysInfoQuery.running = false; sysInfoQuery.running = true;
            devBatQuery.running = false; devBatQuery.running = true;
        }
    }
    Component.onCompleted: {
        profileQuery.running = true;
        sysInfoQuery.running = true;
        devBatQuery.running = true;
    }

    Process {
        id: profileQuery
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v) powerRoot.powerProfile = v;
            }
        }
    }
    Process {
        id: profileSetProc
        property string target: "balanced"
        command: ["powerprofilesctl", "set", profileSetProc.target]
        onExited: { profileQuery.running = false; profileQuery.running = true; }
    }
    Process {
        id: sysInfoQuery
        command: ["bash", "-c", "printf '%s|%s\\n' \"$(uptime -p | sed 's/^up //')\" \"$(uname -r)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|");
                if (p.length >= 2) {
                    powerRoot.uptimeStr = p[0];
                    powerRoot.kernelStr = p[1];
                }
            }
        }
    }
    Process {
        id: quickCmdProc
        command: []
    }

    // Queries all wireless / peripheral batteries from both OpenLinkHub and UPower.
    Process {
        id: devBatQuery
        command: [
            "python3", "-c",
            "import json, subprocess, urllib.request\n" +
            "out = []\n" +
            "try:\n" +
            "    with urllib.request.urlopen('http://127.0.0.1:27003/api/systray', timeout=1.5) as r:\n" +
            "        d = json.loads(r.read().decode())\n" +
            "    for e in (d.get('data', {}).get('battery') or {}).values():\n" +
            "        if e.get('Connected') and isinstance(e.get('Level'), (int, float)):\n" +
            "            lbl = str(e.get('ChargingLabel') or '')\n" +
            "            chg = (e.get('Charging') == 1) or ('charg' in lbl.lower())\n" +
            "            out.append({'name': str(e.get('Device') or 'Device'), 'level': int(e['Level']), 'charging': chg, 'source': 'OpenLinkHub'})\n" +
            "except Exception:\n" +
            "    pass\n" +
            "try:\n" +
            "    devs = subprocess.check_output(['upower', '-e'], text=True, timeout=3).splitlines()\n" +
            "    for dev in devs:\n" +
            "        if 'DisplayDevice' in dev or 'line_power' in dev: continue\n" +
            "        info = subprocess.check_output(['upower', '-i', dev], text=True, timeout=3)\n" +
            "        model, pct, state = '', -1, ''\n" +
            "        for ln in info.splitlines():\n" +
            "            s = ln.strip()\n" +
            "            if s.startswith('model:'): model = s.split(':', 1)[1].strip()\n" +
            "            elif s.startswith('percentage:'):\n" +
            "                try: pct = int(float(s.split(':', 1)[1].strip().rstrip('%')))\n" +
            "                except Exception: pass\n" +
            "            elif s.startswith('state:'): state = s.split(':', 1)[1].strip()\n" +
            "        if pct >= 0:\n" +
            "            out.append({'name': model or dev.rsplit('/', 1)[-1], 'level': pct, 'charging': state == 'charging', 'source': 'UPower'})\n" +
            "except Exception:\n" +
            "    pass\n" +
            "print(json.dumps(out))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim());
                    if (Array.isArray(arr)) powerRoot.deviceBatteries = arr;
                } catch (e) {}
            }
        }
    }

    // Card 1: Power Profile (amd_pstate)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: profCol.implicitHeight + Math.round(22 / powerRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / powerRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: profCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / powerRoot.screenScale) }
            spacing: Math.round(8 / powerRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "POWER PROFILE"
                    font.pixelSize: Math.round(10 / powerRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }
                Text {
                    visible: powerRoot.uptimeStr !== ""
                    text: "Up " + powerRoot.uptimeStr
                    font.pixelSize: Math.round(10 / powerRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / powerRoot.screenScale)

                Repeater {
                    model: powerRoot.profiles
                    delegate: Rectangle {
                        id: profBtn
                        required property var modelData
                        readonly property bool sel: powerRoot.powerProfile === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(36 / powerRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(9 / powerRoot.screenScale)
                        color: sel
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.25) : Qt.rgba(0.55, 0.65, 1.0, 0.25))
                            : (pHov.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.04))
                        border.width: 1
                        border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: Math.round(5 / powerRoot.screenScale)
                            Icon {
                                icon: profBtn.modelData.icon
                                font.pixelSize: Math.round(15 / powerRoot.screenScale)
                                color: profBtn.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            Text {
                                text: profBtn.modelData.label
                                font.pixelSize: Math.round(11 / powerRoot.screenScale)
                                font.weight: profBtn.sel ? Font.DemiBold : Font.Normal
                                font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                color: profBtn.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                        }
                        HoverHandler { id: pHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                powerRoot.powerProfile = profBtn.modelData.id;
                                profileSetProc.target = profBtn.modelData.id;
                                profileSetProc.running = false;
                                profileSetProc.running = true;
                            }
                        }
                    }
                }
            }
        }
    }

    // Card 2: Session & Power Actions Grid (confirmed via PowerConfirm)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: actCol.implicitHeight + Math.round(22 / powerRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / powerRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: actCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / powerRoot.screenScale) }
            spacing: Math.round(8 / powerRoot.screenScale)

            Text {
                text: "POWER & SESSION"
                font.pixelSize: Math.round(10 / powerRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                uniformCellWidths: true
                rowSpacing: Math.round(8 / powerRoot.screenScale)
                columnSpacing: Math.round(8 / powerRoot.screenScale)

                Repeater {
                    model: powerRoot.actions
                    delegate: Rectangle {
                        id: actTile
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(74 / powerRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(10 / powerRoot.screenScale)
                        color: actHov.hovered
                            ? (actTile.modelData.danger
                                ? Qt.rgba(0.95, 0.25, 0.30, 0.22)
                                : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.20) : Qt.rgba(0.55, 0.65, 1.0, 0.20)))
                            : Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: actHov.hovered
                            ? (actTile.modelData.danger ? Qt.rgba(0.95, 0.25, 0.30, 0.55) : (root.vibe ? root.vibe.accent : "#8EA6FF"))
                            : Qt.rgba(1, 1, 1, 0.07)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: Math.round(6 / powerRoot.screenScale)
                            Icon {
                                Layout.alignment: Qt.AlignHCenter
                                icon: actTile.modelData.icon
                                font.pixelSize: Math.round(22 / powerRoot.screenScale)
                                color: actHov.hovered
                                    ? (actTile.modelData.danger ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF"))
                                    : (root.vibe ? root.vibe.text : "#F5F3F7")
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: actTile.modelData.label
                                font.pixelSize: Math.round(11 / powerRoot.screenScale)
                                font.weight: Font.Medium
                                font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                color: actHov.hovered ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                        }

                        HoverHandler { id: actHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                root.powerConfirmPending = {
                                    icon: actTile.modelData.icon,
                                    label: actTile.modelData.label,
                                    cmd: actTile.modelData.cmd
                                };
                                root.powerConfirmOpen = true;
                            }
                        }
                    }
                }
            }
        }
    }

    // Card 3: Quick Utilities (Displays Off / Reload Hyprland)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: utilCol.implicitHeight + Math.round(22 / powerRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / powerRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: utilCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / powerRoot.screenScale) }
            spacing: Math.round(8 / powerRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "QUICK ACTIONS"
                    font.pixelSize: Math.round(10 / powerRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }
                Text {
                    visible: powerRoot.kernelStr !== ""
                    text: powerRoot.kernelStr
                    font.pixelSize: Math.round(9 / powerRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / powerRoot.screenScale)

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(34 / powerRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / powerRoot.screenScale)
                    color: dpmsHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        anchors.centerIn: parent; spacing: Math.round(6 / powerRoot.screenScale)
                        Icon { icon: "desktop_access_disabled"; font.pixelSize: Math.round(14 / powerRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                        Text { text: "Displays Off"; font.pixelSize: Math.round(11 / powerRoot.screenScale); font.family: root.vibe ? root.vibe.fontHeading : "Manrope"; color: root.vibe ? root.vibe.text : "#F5F3F7" }
                    }
                    HoverHandler { id: dpmsHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            quickCmdProc.running = false;
                            quickCmdProc.command = ["bash", "-c", "sleep 0.6 && hyprctl dispatch 'hl.dsp.dpms(\"off\")'"];
                            quickCmdProc.running = true;
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: Math.round(34 / powerRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / powerRoot.screenScale)
                    color: relHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        anchors.centerIn: parent; spacing: Math.round(6 / powerRoot.screenScale)
                        Icon { icon: "refresh"; font.pixelSize: Math.round(14 / powerRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                        Text { text: "Reload Hyprland"; font.pixelSize: Math.round(11 / powerRoot.screenScale); font.family: root.vibe ? root.vibe.fontHeading : "Manrope"; color: root.vibe ? root.vibe.text : "#F5F3F7" }
                    }
                    HoverHandler { id: relHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            quickCmdProc.running = false;
                            quickCmdProc.command = ["hyprctl", "reload"];
                            quickCmdProc.running = true;
                        }
                    }
                }
            }
        }
    }

    // Card 4: Multi-Device Batteries (OpenLinkHub + UPower peripherals)
    Rectangle {
        visible: powerRoot.deviceBatteries.length > 0
        Layout.fillWidth: true
        implicitHeight: batCol.implicitHeight + Math.round(22 / powerRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / powerRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: batCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / powerRoot.screenScale) }
            spacing: Math.round(7 / powerRoot.screenScale)

            Text {
                text: "CONNECTED DEVICE BATTERIES"
                font.pixelSize: Math.round(10 / powerRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Repeater {
                model: powerRoot.deviceBatteries
                delegate: RowLayout {
                    id: batRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Math.round(8 / powerRoot.screenScale)

                    Icon {
                        icon: batRow.modelData.charging ? "battery_charging_full" : "headset"
                        font.pixelSize: Math.round(15 / powerRoot.screenScale)
                        color: batRow.modelData.level <= 20
                            ? (root.vibe ? root.vibe.danger : "#f38ba8")
                            : (root.vibe ? root.vibe.accent : "#8EA6FF")
                    }
                    Text {
                        Layout.preferredWidth: Math.round(150 / powerRoot.screenScale)
                        elide: Text.ElideRight
                        text: batRow.modelData.name
                        font.pixelSize: Math.round(11 / powerRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(6 / powerRoot.screenScale)
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.12)
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width: parent.width * Math.max(0, Math.min(1, batRow.modelData.level / 100.0))
                            radius: height / 2
                            color: batRow.modelData.level <= 20
                                ? (root.vibe ? root.vibe.danger : "#f38ba8")
                                : (root.vibe ? root.vibe.accent : "#8EA6FF")
                        }
                    }
                    Text {
                        text: batRow.modelData.level + "%" + (batRow.modelData.charging ? " ⚡" : "")
                        font.pixelSize: Math.round(10 / powerRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                }
            }
        }
    }
}
