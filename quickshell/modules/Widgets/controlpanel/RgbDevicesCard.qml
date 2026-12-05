import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Multi-device OpenRGB hardware control card (syncs theme accent or toggles individual RGB devices).
Rectangle {
    id: rgbCard
    property real screenScale: 1.0

    property var devices: []
    property bool loading: false

    Layout.fillWidth: true
    implicitHeight: rgbCol.implicitHeight + Math.round(20 / screenScale)
    radius: root.sharpCorners ? 0 : Math.round(10 / screenScale)
    color: Qt.rgba(1, 1, 1, 0.045)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)

    function _accentHex() {
        const c = root.vibe ? root.vibe.accent : Qt.color("#8EA6FF");
        const toHex = (v) => Math.max(0, Math.min(255, Math.round(v * 255))).toString(16).padStart(2, "0");
        return (toHex(c.r) + toHex(c.g) + toHex(c.b)).toUpperCase();
    }

    function applyColor(deviceIdx, hexColor) {
        rgbSetProc.running = false;
        if (deviceIdx < 0) {
            rgbSetProc.command = ["openrgb", "--noautoconnect", "-m", "static", "-c", hexColor];
        } else {
            rgbSetProc.command = ["openrgb", "--noautoconnect", "-d", String(deviceIdx), "-m", "static", "-c", hexColor];
        }
        rgbSetProc.running = true;
    }

    Component.onCompleted: {
        loading = true;
        listProc.running = true;
    }

    Process {
        id: listProc
        command: [
            "python3", "-c",
            "import json, re, subprocess\n" +
            "out = []\n" +
            "try:\n" +
            "    txt = subprocess.check_output(['openrgb', '--list-devices'], text=True, stderr=subprocess.DEVNULL, timeout=4)\n" +
            "    for ln in txt.splitlines():\n" +
            "        m = re.match(r'^(\\d+):\\s+(.+)$', ln.strip())\n" +
            "        if m: out.append({'id': int(m.group(1)), 'name': m.group(2).strip()})\n" +
            "except Exception:\n" +
            "    pass\n" +
            "print(json.dumps(out))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                rgbCard.loading = false;
                try {
                    const arr = JSON.parse(text.trim());
                    if (Array.isArray(arr)) rgbCard.devices = arr;
                } catch (e) {}
            }
        }
    }

    Process { id: rgbSetProc; command: [] }

    ColumnLayout {
        id: rgbCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / rgbCard.screenScale) }
        spacing: Math.round(7 / rgbCard.screenScale)

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(6 / rgbCard.screenScale)

            Text {
                text: "MULTI-DEVICE RGB (" + rgbCard.devices.length + ")"
                font.pixelSize: Math.round(10 / rgbCard.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                Layout.fillWidth: true
            }

            Rectangle {
                visible: rgbCard.devices.length > 0
                Layout.preferredHeight: Math.round(22 / rgbCard.screenScale)
                implicitWidth: syncAllTxt.implicitWidth + Math.round(12 / rgbCard.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(6 / rgbCard.screenScale)
                color: syncAllHov.hovered
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.34) : Qt.rgba(0.55, 0.65, 1, 0.34))
                    : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.20) : Qt.rgba(0.55, 0.65, 1, 0.20))
                Text { id: syncAllTxt; anchors.centerIn: parent; text: "Sync Theme"; font.pixelSize: Math.round(9 / rgbCard.screenScale); font.bold: true; color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                HoverHandler { id: syncAllHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: rgbCard.applyColor(-1, rgbCard._accentHex()) }
            }

            Rectangle {
                visible: rgbCard.devices.length > 0
                Layout.preferredHeight: Math.round(22 / rgbCard.screenScale)
                implicitWidth: offAllTxt.implicitWidth + Math.round(12 / rgbCard.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(6 / rgbCard.screenScale)
                color: offAllHov.hovered ? Qt.rgba(1, 0.25, 0.30, 0.26) : Qt.rgba(1, 1, 1, 0.08)
                Text { id: offAllTxt; anchors.centerIn: parent; text: "All Off"; font.pixelSize: Math.round(9 / rgbCard.screenScale); color: offAllHov.hovered ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.text : "#F5F3F7") }
                HoverHandler { id: offAllHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: rgbCard.applyColor(-1, "000000") }
            }
        }

        Text {
            visible: rgbCard.devices.length === 0
            text: rgbCard.loading ? "Scanning OpenRGB devices…" : "No OpenRGB devices detected on this host"
            font.pixelSize: Math.round(10 / rgbCard.screenScale)
            font.family: root.vibe ? root.vibe.fontBody : "Inter"
            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
        }

        ColumnLayout {
            visible: rgbCard.devices.length > 0
            Layout.fillWidth: true
            spacing: Math.round(4 / rgbCard.screenScale)

            Repeater {
                model: rgbCard.devices
                delegate: Rectangle {
                    id: devRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(26 / rgbCard.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / rgbCard.screenScale)
                    color: Qt.rgba(0, 0, 0, 0.20)

                    RowLayout {
                        anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                        spacing: 6
                        Icon { icon: "lightbulb"; font.pixelSize: Math.round(12 / rgbCard.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "#" + devRow.modelData.id + "  " + devRow.modelData.name
                            font.pixelSize: Math.round(10 / rgbCard.screenScale)
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                        Rectangle {
                            Layout.preferredWidth: Math.round(42 / rgbCard.screenScale)
                            Layout.preferredHeight: Math.round(18 / rgbCard.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(5 / rgbCard.screenScale)
                            color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1, 0.22)
                            Text { anchors.centerIn: parent; text: "Sync"; font.pixelSize: Math.round(9 / rgbCard.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: rgbCard.applyColor(devRow.modelData.id, rgbCard._accentHex()) }
                        }
                        Rectangle {
                            Layout.preferredWidth: Math.round(32 / rgbCard.screenScale)
                            Layout.preferredHeight: Math.round(18 / rgbCard.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(5 / rgbCard.screenScale)
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Off"; font.pixelSize: Math.round(9 / rgbCard.screenScale); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: rgbCard.applyColor(devRow.modelData.id, "000000") }
                        }
                    }
                }
            }
        }
    }
}
