import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../Widgets"

// Multi-device wireless peripheral battery pill combining OpenLinkHub (Corsair) and UPower (Logitech, BT, controllers).
Item {
    id: widgetRoot

    property real barScale: 1.0
    property bool vertical: false

    signal activated()

    readonly property string apiUrl: "http://127.0.0.1:27003/api/systray"

    property var _olhDevices: []
    property var _upowerDevices: []
    readonly property var allDevices: _olhDevices.concat(_upowerDevices)
    readonly property var primaryDevice: {
        if (allDevices.length === 0) return null;
        let best = allDevices[0];
        for (let i = 1; i < allDevices.length; i++) {
            if (allDevices[i].level < best.level) best = allDevices[i];
        }
        return best;
    }

    readonly property bool available: primaryDevice !== null
    readonly property string deviceName: primaryDevice ? primaryDevice.name : ""
    readonly property int level: primaryDevice ? primaryDevice.level : -1
    readonly property bool charging: primaryDevice ? primaryDevice.charging : false
    readonly property string deviceIcon: primaryDevice ? primaryDevice.icon : "headset"

    implicitWidth: available
        ? (vertical ? Math.round(32 * barScale) : contentRow.implicitWidth + Math.round(10 * barScale))
        : 0
    implicitHeight: available
        ? (vertical ? contentCol.implicitHeight + Math.round(10 * barScale) : Math.round(26 * barScale))
        : 0
    visible: available
    clip: true

    readonly property color levelColor: {
        if (!available) return root.vibe ? root.vibe.textMuted : Qt.rgba(1, 1, 1, 0.25);
        if (charging)   return root.vibe ? root.vibe.accent : "#8EA6FF";
        if (level <= 15) return root.vibe ? root.vibe.danger : "#f38ba8";
        if (level <= 30) return root.vibe ? root.vibe.warning : "#f9e2af";
        return root.vibe ? root.vibe.text : "#F5F3F7";
    }

    function _iconForName(name, devType) {
        const s = String(name || "").toLowerCase();
        if (devType === 2 || s.indexOf("headset") !== -1 || s.indexOf("hs80") !== -1 || s.indexOf("g733") !== -1 || s.indexOf("headphone") !== -1 || s.indexOf("audio") !== -1 || s.indexOf("buds") !== -1) return "headset";
        if (s.indexOf("mouse") !== -1 || s.indexOf("superlight") !== -1 || s.indexOf("viper") !== -1) return "mouse";
        if (s.indexOf("key") !== -1 || s.indexOf("kbd") !== -1) return "keyboard";
        if (s.indexOf("controller") !== -1 || s.indexOf("dualsense") !== -1 || s.indexOf("xbox") !== -1 || s.indexOf("gamepad") !== -1) return "sports_esports";
        return "battery_full";
    }

    function pollOpenLinkHub() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", widgetRoot.apiUrl);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) {
                widgetRoot._olhDevices = [];
                return;
            }
            try {
                const parsed = JSON.parse(xhr.responseText);
                const map = (parsed && parsed.data && parsed.data.battery) ? parsed.data.battery : null;
                const list = [];
                if (map && typeof map === "object") {
                    const keys = Object.keys(map);
                    for (let i = 0; i < keys.length; i++) {
                        const e = map[keys[i]];
                        if (!e || !e.Connected) continue;
                        const lvl = parseInt(e.Level, 10);
                        if (isNaN(lvl) || lvl < 0 || lvl > 100) continue;
                        const lbl = String(e.ChargingLabel || "");
                        const chg = e.Charging === 1 || e.Charging === true || lbl.toLowerCase().indexOf("charg") !== -1;
                        const nm = String(e.Device || "Wireless Device");
                        list.push({ name: nm, level: lvl, charging: chg, label: lbl, icon: widgetRoot._iconForName(nm, e.DeviceType) });
                    }
                }
                widgetRoot._olhDevices = list;
            } catch (e) {
                widgetRoot._olhDevices = [];
            }
        };
        xhr.send();
    }

    Process {
        id: upowerPoll
        command: [
            "python3", "-c",
            "import json, subprocess\n" +
            "out = []\n" +
            "try:\n" +
            "    devs = subprocess.check_output(['upower', '-e'], text=True, timeout=3).splitlines()\n" +
            "    for d in devs:\n" +
            "        if 'DisplayDevice' in d or 'line_power' in d: continue\n" +
            "        info = subprocess.check_output(['upower', '-i', d], text=True, timeout=3)\n" +
            "        model, pct, state = '', -1, ''\n" +
            "        for ln in info.splitlines():\n" +
            "            s = ln.strip()\n" +
            "            if s.startswith('model:'): model = s.split(':', 1)[1].strip()\n" +
            "            elif s.startswith('percentage:'):\n" +
            "                try: pct = int(float(s.split(':', 1)[1].strip().rstrip('%')))\n" +
            "                except Exception: pass\n" +
            "            elif s.startswith('state:'): state = s.split(':', 1)[1].strip()\n" +
            "        if pct >= 0:\n" +
            "            out.append({'name': model or d.rsplit('/', 1)[-1], 'level': pct, 'charging': state == 'charging', 'label': state})\n" +
            "except Exception:\n" +
            "    pass\n" +
            "print(json.dumps(out))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim());
                    if (Array.isArray(arr)) {
                        widgetRoot._upowerDevices = arr.map(d => ({
                            name: d.name,
                            level: d.level,
                            charging: !!d.charging,
                            label: d.label || "",
                            icon: widgetRoot._iconForName(d.name, 0)
                        }));
                    }
                } catch (e) {
                    widgetRoot._upowerDevices = [];
                }
            }
        }
    }

    function pollAll() {
        pollOpenLinkHub();
        if (!upowerPoll.running) upowerPoll.running = true;
    }

    Timer {
        interval: 15000
        running: !root.anyScreenFullscreen
        repeat: true
        triggeredOnStart: true
        onTriggered: widgetRoot.pollAll()
    }

    RowLayout {
        id: contentRow
        visible: !widgetRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(4 * widgetRoot.barScale)

        Icon {
            icon: widgetRoot.deviceIcon
            font.pixelSize: Math.round(13 * widgetRoot.barScale)
            color: widgetRoot.levelColor
        }
        Icon {
            visible: widgetRoot.charging
            icon: "bolt"
            font.pixelSize: Math.round(11 * widgetRoot.barScale)
            color: widgetRoot.levelColor
        }
        Text {
            text: widgetRoot.level + "%" + (widgetRoot.allDevices.length > 1 ? (" +" + (widgetRoot.allDevices.length - 1)) : "")
            font.pixelSize: Math.round(10 * widgetRoot.barScale)
            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
            color: widgetRoot.charging || widgetRoot.level <= 30
                ? widgetRoot.levelColor
                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
        }
    }

    ColumnLayout {
        id: contentCol
        visible: widgetRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(2 * widgetRoot.barScale)

        Icon {
            Layout.alignment: Qt.AlignHCenter
            icon: widgetRoot.charging ? "bolt" : widgetRoot.deviceIcon
            font.pixelSize: Math.round(13 * widgetRoot.barScale)
            color: widgetRoot.levelColor
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: widgetRoot.level + "%"
            font.pixelSize: Math.round(9 * widgetRoot.barScale)
            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
            color: widgetRoot.charging || widgetRoot.level <= 30
                ? widgetRoot.levelColor
                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openControlPanelSection(root.mainScreen, "power")
    }

    ToolTip.visible: hoverArea.containsMouse && widgetRoot.available
    ToolTip.delay: 400
    ToolTip.text: widgetRoot.allDevices.map(d => d.name + ": " + d.level + "%" + (d.charging ? " (Charging)" : "")).join("\n")
    ToolTip.toolTip.popupType: Popup.Window
}
