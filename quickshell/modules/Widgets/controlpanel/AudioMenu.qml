import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Audio menu: Output/Input sliders, device routing, and EasyEffects presets.
ColumnLayout {
    id: audioRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: audioRoot.visible && (audioRoot.panel ? audioRoot.panel.panelOpen : false)

    property int    volume: 0
    property bool   muted: false
    property bool   dragging: false
    property int    pendingVolume: 0

    property int    srcVolume: 0
    property bool   srcMuted: false
    property bool   srcDragging: false
    property int    pendingSrcVolume: 0

    property string sinkRaw: ""
    property string sourceRaw: ""
    property var    sinkList: []
    property var    sourceList: []
    property string pendingSink: ""
    property string pendingSource: ""

    property string eqActivePreset: ""
    property bool   eqBypassed: false
    property var    eqPresets: []

    readonly property string lockSoundsDir: Quickshell.env("HOME") + "/.config/quickshell/sounds"
    readonly property string lockAudioConfigPath: Quickshell.env("HOME") + "/.cache/lockscreen_audio.json"
    property var    lockSoundFiles: []
    property string lockAmbientTrack: ""
    property string lockBreachTrack: ""
    property string _lastWrittenLockAudio: ""

    function formatTrackName(filename) {
        if (!filename) return "None";
        return String(filename).replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ");
    }

    function saveLockAudio(ambient, breach) {
        const cleanAmb = String(ambient || "").replace(/[\/\\]/g, "").trim();
        const cleanBr  = String(breach  || "").replace(/[\/\\]/g, "").trim();
        audioRoot.lockAmbientTrack = cleanAmb;
        audioRoot.lockBreachTrack  = cleanBr;
        const json = JSON.stringify({
            ambientTrack: cleanAmb,
            breachTrack: cleanBr
        }, null, 4) + "\n";
        audioRoot._lastWrittenLockAudio = json.trim();
        lockAudioConfigFile.setText(json);
    }

    function eqIconFor(name) {
        const n = String(name || "").toLowerCase();
        if (n.indexOf("gam") !== -1) return "sports_esports";
        if (n.indexOf("movie") !== -1) return "movie";
        if (n.indexOf("chat") !== -1) return "chat";
        if (n.indexOf("flat") !== -1) return "equalizer";
        return "music_note";
    }
    function sinkIcon(name) {
        if (!name) return "speaker";
        if (name.includes("bluez")) return "headset";
        if (name.includes("hdmi")) return "tv";
        return "speaker";
    }
    function parseDeviceList(text) {
        const lines = text.trim().split("\n");
        const out = [];
        for (let i = 0; i < lines.length; i++) {
            const sep = lines[i].indexOf("|");
            if (sep > 0) out.push({ name: lines[i].slice(0, sep), label: lines[i].slice(sep + 1) });
        }
        return out;
    }
    function parsePcts(text) {
        const pcts = []; const re = /\/\s*(\d+)%/g; let m;
        while ((m = re.exec(text)) !== null) pcts.push(parseInt(m[1], 10));
        return pcts;
    }
    function refreshAll() {
        sinkQuery.running = false; sinkQuery.running = true;
        sourceQuery.running = false; sourceQuery.running = true;
        sinkListQ.running = false; sinkListQ.running = true;
        sourceListQ.running = false; sourceListQ.running = true;
        listPresetsProc.running = false; listPresetsProc.running = true;
        queryPresetProc.running = false; queryPresetProc.running = true;
        queryBypassProc.running = false; queryBypassProc.running = true;
        lockSoundsScanProc.running = false; lockSoundsScanProc.running = true;
    }

    onIsActiveMenuChanged: {
        if (isActiveMenu) refreshAll();
    }

    Socket {
        id: pactlSub
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/pactl-relay.sock"
        connected: audioRoot.isActiveMenu
        parser: SplitParser {
            onRead: (line) => {
                if (line.includes(" sink ")) sinkDebounce.restart();
                if (line.includes(" source ")) srcDebounce.restart();
            }
        }
    }
    Timer {
        id: sinkDebounce; interval: 120
        onTriggered: {
            sinkQuery.running = false; sinkQuery.running = true;
            sinkListQ.running = false; sinkListQ.running = true;
            if (audioRoot.sinkRaw !== "") {
                volQuery.running = false; volQuery.running = true;
                muteQuery.running = false; muteQuery.running = true;
            }
        }
    }
    Timer {
        id: srcDebounce; interval: 120
        onTriggered: {
            sourceQuery.running = false; sourceQuery.running = true;
            sourceListQ.running = false; sourceListQ.running = true;
            if (audioRoot.sourceRaw !== "") {
                srcVolQuery.running = false; srcVolQuery.running = true;
                srcMuteQuery.running = false; srcMuteQuery.running = true;
            }
        }
    }

    Process {
        id: lockSoundsScanProc
        command: [
            "python3", "-c",
            "import json, os\n" +
            "d = os.path.expanduser('~/.config/quickshell/sounds')\n" +
            "exts = ('.mp3', '.ogg', '.opus', '.flac', '.wav', '.m4a')\n" +
            "out = []\n" +
            "if os.path.isdir(d):\n" +
            "    for fn in sorted(os.listdir(d), key=lambda s: s.lower()):\n" +
            "        fp = os.path.join(d, fn)\n" +
            "        if os.path.isfile(fp) and fn.lower().endswith(exts):\n" +
            "            out.append(fn)\n" +
            "print(json.dumps(out))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    if (Array.isArray(arr)) audioRoot.lockSoundFiles = arr;
                } catch (e) {}
            }
        }
    }

    FileView {
        id: lockAudioConfigFile
        path: audioRoot.lockAudioConfigPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (lockAudioConfigFile.text() || "").trim();
            if (!raw || raw === audioRoot._lastWrittenLockAudio) return;
            try {
                const parsed = JSON.parse(raw);
                if (typeof parsed.ambientTrack === "string") audioRoot.lockAmbientTrack = parsed.ambientTrack;
                if (typeof parsed.breachTrack === "string") audioRoot.lockBreachTrack = parsed.breachTrack;
            } catch (e) {}
        }
    }

    Process {
        id: volQuery
        command: ["pactl", "get-sink-volume", audioRoot.sinkRaw]
        stdout: StdioCollector {
            onStreamFinished: {
                if (audioRoot.dragging) return;
                const p = audioRoot.parsePcts(text);
                if (p.length >= 1) audioRoot.volume = p[0];
            }
        }
    }
    Process {
        id: muteQuery
        command: ["pactl", "get-sink-mute", audioRoot.sinkRaw]
        stdout: StdioCollector { onStreamFinished: audioRoot.muted = text.includes("yes") }
    }
    Timer {
        id: applyVolTimer; interval: 80
        onTriggered: {
            if (audioRoot.sinkRaw === "") return;
            audioRoot.pendingVolume = audioRoot.volume;
            setVolProc.running = false; setVolProc.running = true;
        }
    }
    Process { id: setVolProc; command: ["pactl", "set-sink-volume", audioRoot.sinkRaw, audioRoot.pendingVolume + "%"] }
    Process {
        id: toggleMuteProc
        command: ["pactl", "set-sink-mute", audioRoot.sinkRaw, "toggle"]
        onExited: if (audioRoot.sinkRaw !== "") { muteQuery.running = false; muteQuery.running = true; }
    }

    Process {
        id: srcVolQuery
        command: ["pactl", "get-source-volume", audioRoot.sourceRaw]
        stdout: StdioCollector {
            onStreamFinished: {
                if (audioRoot.srcDragging) return;
                const p = audioRoot.parsePcts(text);
                if (p.length >= 1) audioRoot.srcVolume = p[0];
            }
        }
    }
    Process {
        id: srcMuteQuery
        command: ["pactl", "get-source-mute", audioRoot.sourceRaw]
        stdout: StdioCollector { onStreamFinished: audioRoot.srcMuted = text.includes("yes") }
    }
    Timer {
        id: applySrcVolTimer; interval: 80
        onTriggered: {
            if (audioRoot.sourceRaw === "") return;
            audioRoot.pendingSrcVolume = audioRoot.srcVolume;
            setSrcVolProc.running = false; setSrcVolProc.running = true;
        }
    }
    Process { id: setSrcVolProc; command: ["pactl", "set-source-volume", audioRoot.sourceRaw, audioRoot.pendingSrcVolume + "%"] }
    Process {
        id: toggleSrcMuteProc
        command: ["pactl", "set-source-mute", audioRoot.sourceRaw, "toggle"]
        onExited: if (audioRoot.sourceRaw !== "") { srcMuteQuery.running = false; srcMuteQuery.running = true; }
    }

    Process {
        id: sinkListQ
        command: ["bash", "-c",
            "pactl list sinks | awk '/^\\tName:/{n=$2} /^\\tDescription:/{d=substr($0,index($0,$2)); print n\"|\"d}'" +
            " | grep -E '^(alsa_output\\.|bluez_output\\.)'"]
        stdout: StdioCollector { onStreamFinished: audioRoot.sinkList = audioRoot.parseDeviceList(text) }
    }
    Process {
        id: sourceListQ
        command: ["bash", "-c",
            "pactl list sources | awk '/^\\tName:/{n=$2; m=(n~/\\.monitor$/)} /^\\tDescription:/{if(!m)print n\"|\"substr($0,index($0,$2))}'" +
            " | grep -E '^(alsa|bluez)_input\\.'"]
        stdout: StdioCollector { onStreamFinished: audioRoot.sourceList = audioRoot.parseDeviceList(text) }
    }
    Process {
        id: sinkQuery
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "resolve-endpoint", "sink"]
        stdout: StdioCollector {
            onStreamFinished: {
                audioRoot.sinkRaw = text.trim();
                if (audioRoot.sinkRaw !== "") {
                    volQuery.running = false; volQuery.running = true;
                    muteQuery.running = false; muteQuery.running = true;
                }
            }
        }
    }
    Process {
        id: sourceQuery
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "resolve-endpoint", "source"]
        stdout: StdioCollector {
            onStreamFinished: {
                audioRoot.sourceRaw = text.trim();
                if (audioRoot.sourceRaw !== "") {
                    srcVolQuery.running = false; srcVolQuery.running = true;
                    srcMuteQuery.running = false; srcMuteQuery.running = true;
                }
            }
        }
    }
    Process {
        id: setSinkProc
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "switch-output", audioRoot.pendingSink]
        onExited: {
            sinkQuery.running = false; sinkQuery.running = true;
            root.refreshAudioEndpoints();
        }
    }
    Process {
        id: setSourceProc
        command: ["pactl", "set-default-source", audioRoot.pendingSource]
        onExited: {
            sourceQuery.running = false; sourceQuery.running = true;
            root.refreshAudioEndpoints();
        }
    }

    Process {
        id: listPresetsProc
        command: ["find", Quickshell.env("HOME") + "/.local/share/easyeffects/output",
                  "-maxdepth", "1", "-name", "*.json", "-printf", "%f\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                    .map(s => s.trim().replace(/\.json$/, ""))
                    .filter(s => s !== "");
                lines.sort();
                audioRoot.eqPresets = lines.map(n => ({ name: n, icon: audioRoot.eqIconFor(n) }));
            }
        }
    }
    Process {
        id: queryPresetProc
        command: ["easyeffects", "--last-loaded-preset", "output"]
        stdout: SplitParser { onRead: (line) => { const l = line.trim(); if (l) audioRoot.eqActivePreset = l; } }
    }
    Process {
        id: queryBypassProc
        command: ["easyeffects", "--bypass", "3"]
        stdout: SplitParser { onRead: (line) => { audioRoot.eqBypassed = line.trim() === "1"; } }
    }
    Process {
        id: loadPresetProc
        property string preset: ""
        command: ["easyeffects", "--load-preset", loadPresetProc.preset]
        onExited: if (preset !== "") audioRoot.eqActivePreset = preset
    }
    Process {
        id: eqBypassProc
        property bool enable: false
        property string pendingPreset: ""
        command: ["easyeffects", "--bypass", eqBypassProc.enable ? "1" : "2"]
        onExited: {
            audioRoot.eqBypassed = eqBypassProc.enable;
            if (!eqBypassProc.enable && pendingPreset !== "") {
                loadPresetProc.preset = pendingPreset;
                pendingPreset = "";
                loadPresetProc.running = false;
                loadPresetProc.running = true;
            }
        }
    }

    // Card 1: Output & Input Sliders
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: slidersCol.implicitHeight + Math.round(22 / audioRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / audioRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: slidersCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / audioRoot.screenScale) }
            spacing: Math.round(8 / audioRoot.screenScale)

            Text {
                text: "LEVELS"
                font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            // Output volume row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / audioRoot.screenScale)

                Rectangle {
                    Layout.preferredWidth: Math.round(32 / audioRoot.screenScale)
                    Layout.preferredHeight: Math.round(28 / audioRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / audioRoot.screenScale)
                    color: audioRoot.muted ? Qt.rgba(0.95, 0.25, 0.30, 0.20) : (mHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                    border.width: 1
                    border.color: audioRoot.muted ? Qt.rgba(0.95, 0.25, 0.30, 0.55) : Qt.rgba(1, 1, 1, 0.08)
                    Icon {
                        anchors.centerIn: parent
                        icon: audioRoot.muted ? "volume_off" : (audioRoot.volume === 0 ? "volume_mute" : (audioRoot.volume < 45 ? "volume_down" : "volume_up"))
                        font.pixelSize: Math.round(16 / audioRoot.screenScale)
                        color: audioRoot.muted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.text : "#F5F3F7")
                    }
                    HoverHandler { id: mHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (audioRoot.sinkRaw !== "") { toggleMuteProc.running = false; toggleMuteProc.running = true; } }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(28 / audioRoot.screenScale)
                    Rectangle {
                        id: outTrack
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: Math.round(6 / audioRoot.screenScale); radius: Math.round(3 / audioRoot.screenScale)
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            width: parent.width * Math.min(1, audioRoot.volume / 100.0)
                            height: parent.height; radius: parent.radius
                            color: audioRoot.muted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                            Behavior on width { NumberAnimation { duration: 60 } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; preventStealing: true; cursorShape: Qt.SizeHorCursor
                        function setFromX(mx) {
                            if (outTrack.width <= 0) return;
                            audioRoot.volume = Math.max(0, Math.min(100, Math.round(mx / outTrack.width * 100)));
                            applyVolTimer.restart();
                        }
                        onPressed: (m) => { audioRoot.dragging = true; setFromX(m.x); }
                        onPositionChanged: (m) => { if (pressed) setFromX(m.x); }
                        onReleased: audioRoot.dragging = false
                        onCanceled: audioRoot.dragging = false
                    }
                }

                Text {
                    Layout.preferredWidth: Math.round(36 / audioRoot.screenScale)
                    horizontalAlignment: Text.AlignRight
                    text: audioRoot.volume + "%"
                    font.pixelSize: Math.round(11 / audioRoot.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: audioRoot.muted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                }
            }

            // Input volume row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / audioRoot.screenScale)

                Rectangle {
                    Layout.preferredWidth: Math.round(32 / audioRoot.screenScale)
                    Layout.preferredHeight: Math.round(28 / audioRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / audioRoot.screenScale)
                    color: audioRoot.srcMuted ? Qt.rgba(0.95, 0.25, 0.30, 0.20) : (smHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                    border.width: 1
                    border.color: audioRoot.srcMuted ? Qt.rgba(0.95, 0.25, 0.30, 0.55) : Qt.rgba(1, 1, 1, 0.08)
                    Icon {
                        anchors.centerIn: parent
                        icon: audioRoot.srcMuted ? "mic_off" : "mic"
                        font.pixelSize: Math.round(16 / audioRoot.screenScale)
                        color: audioRoot.srcMuted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.text : "#F5F3F7")
                    }
                    HoverHandler { id: smHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (audioRoot.sourceRaw !== "") { toggleSrcMuteProc.running = false; toggleSrcMuteProc.running = true; } }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(28 / audioRoot.screenScale)
                    Rectangle {
                        id: inTrack
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: Math.round(6 / audioRoot.screenScale); radius: Math.round(3 / audioRoot.screenScale)
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            width: parent.width * Math.min(1, audioRoot.srcVolume / 100.0)
                            height: parent.height; radius: parent.radius
                            color: audioRoot.srcMuted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                            Behavior on width { NumberAnimation { duration: 60 } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; preventStealing: true; cursorShape: Qt.SizeHorCursor
                        function setFromX(mx) {
                            if (inTrack.width <= 0) return;
                            audioRoot.srcVolume = Math.max(0, Math.min(100, Math.round(mx / inTrack.width * 100)));
                            applySrcVolTimer.restart();
                        }
                        onPressed: (m) => { audioRoot.srcDragging = true; setFromX(m.x); }
                        onPositionChanged: (m) => { if (pressed) setFromX(m.x); }
                        onReleased: audioRoot.srcDragging = false
                        onCanceled: audioRoot.srcDragging = false
                    }
                }

                Text {
                    Layout.preferredWidth: Math.round(36 / audioRoot.screenScale)
                    horizontalAlignment: Text.AlignRight
                    text: audioRoot.srcVolume + "%"
                    font.pixelSize: Math.round(11 / audioRoot.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: audioRoot.srcMuted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                }
            }
        }
    }

    // Card 2: Output & Input Devices
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: devCol.implicitHeight + Math.round(22 / audioRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / audioRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: devCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / audioRoot.screenScale) }
            spacing: Math.round(6 / audioRoot.screenScale)

            Text {
                text: "OUTPUT DEVICE"
                font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Repeater {
                model: audioRoot.sinkList
                delegate: Rectangle {
                    id: sinkRow
                    required property var modelData
                    readonly property bool sel: modelData.name === audioRoot.sinkRaw
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(30 / audioRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / audioRoot.screenScale)
                    color: sel
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                        : (sHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.03))
                    border.width: sel ? 1 : 0
                    border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55)

                    RowLayout {
                        anchors { fill: parent; leftMargin: Math.round(9 / audioRoot.screenScale); rightMargin: Math.round(9 / audioRoot.screenScale) }
                        spacing: Math.round(8 / audioRoot.screenScale)
                        Icon {
                            icon: audioRoot.sinkIcon(sinkRow.modelData.name)
                            font.pixelSize: Math.round(14 / audioRoot.screenScale)
                            color: sinkRow.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: sinkRow.modelData.label
                            elide: Text.ElideRight
                            font.pixelSize: Math.round(11 / audioRoot.screenScale)
                            font.weight: sinkRow.sel ? Font.DemiBold : Font.Normal
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: sinkRow.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Icon {
                            visible: sinkRow.sel
                            icon: "check"
                            font.pixelSize: Math.round(13 / audioRoot.screenScale)
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                    }
                    HoverHandler { id: sHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (!sinkRow.sel) {
                                audioRoot.pendingSink = sinkRow.modelData.name;
                                setSinkProc.running = false;
                                setSinkProc.running = true;
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: audioRoot.sourceList.length > 0
                Layout.fillWidth: true; Layout.preferredHeight: 1; Layout.topMargin: Math.round(2 / audioRoot.screenScale)
                color: Qt.rgba(1, 1, 1, 0.07)
            }

            Text {
                visible: audioRoot.sourceList.length > 0
                text: "INPUT DEVICE"
                font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Repeater {
                model: audioRoot.sourceList
                delegate: Rectangle {
                    id: srcRow
                    required property var modelData
                    readonly property bool sel: modelData.name === audioRoot.sourceRaw
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(28 / audioRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / audioRoot.screenScale)
                    color: sel
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                        : (inHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.03))
                    border.width: sel ? 1 : 0
                    border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55)

                    RowLayout {
                        anchors { fill: parent; leftMargin: Math.round(9 / audioRoot.screenScale); rightMargin: Math.round(9 / audioRoot.screenScale) }
                        spacing: Math.round(8 / audioRoot.screenScale)
                        Icon {
                            icon: "mic"
                            font.pixelSize: Math.round(14 / audioRoot.screenScale)
                            color: srcRow.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: srcRow.modelData.label
                            elide: Text.ElideRight
                            font.pixelSize: Math.round(11 / audioRoot.screenScale)
                            font.weight: srcRow.sel ? Font.DemiBold : Font.Normal
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: srcRow.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Icon {
                            visible: srcRow.sel
                            icon: "check"
                            font.pixelSize: Math.round(13 / audioRoot.screenScale)
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                    }
                    HoverHandler { id: inHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (!srcRow.sel) {
                                audioRoot.pendingSource = srcRow.modelData.name;
                                setSourceProc.running = false;
                                setSourceProc.running = true;
                            }
                        }
                    }
                }
            }
        }
    }

    // Card 3: EasyEffects Presets
    Rectangle {
        visible: audioRoot.eqPresets.length > 0
        Layout.fillWidth: true
        implicitHeight: eqCol.implicitHeight + Math.round(22 / audioRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / audioRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: eqCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / audioRoot.screenScale) }
            spacing: Math.round(8 / audioRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "EASYEFFECTS PRESETS"
                    font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }
                Rectangle {
                    Layout.preferredHeight: Math.round(22 / audioRoot.screenScale)
                    implicitWidth: bypTxt.implicitWidth + Math.round(16 / audioRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / audioRoot.screenScale)
                    color: audioRoot.eqBypassed ? Qt.rgba(0.95, 0.25, 0.30, 0.22) : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: audioRoot.eqBypassed ? Qt.rgba(0.95, 0.25, 0.30, 0.60) : Qt.rgba(1, 1, 1, 0.10)
                    Text {
                        id: bypTxt
                        anchors.centerIn: parent
                        text: audioRoot.eqBypassed ? "Bypassed" : "Active"
                        font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: audioRoot.eqBypassed ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.success : "#a6e3a1")
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            eqBypassProc.running = false;
                            eqBypassProc.enable = !audioRoot.eqBypassed;
                            eqBypassProc.pendingPreset = "";
                            eqBypassProc.running = true;
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: Math.round(6 / audioRoot.screenScale)
                columnSpacing: Math.round(6 / audioRoot.screenScale)

                Repeater {
                    model: audioRoot.eqPresets
                    delegate: Rectangle {
                        id: eqTile
                        required property var modelData
                        readonly property bool sel: !audioRoot.eqBypassed && audioRoot.eqActivePreset === modelData.name
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(30 / audioRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / audioRoot.screenScale)
                        color: sel
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                            : (eqHov.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.04))
                        border.width: sel ? 1 : 0
                        border.color: root.vibe ? root.vibe.accent : "#8EA6FF"

                        RowLayout {
                            anchors { fill: parent; leftMargin: Math.round(8 / audioRoot.screenScale); rightMargin: Math.round(8 / audioRoot.screenScale) }
                            spacing: Math.round(6 / audioRoot.screenScale)
                            Icon {
                                icon: eqTile.modelData.icon
                                font.pixelSize: Math.round(13 / audioRoot.screenScale)
                                color: eqTile.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            Text {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: eqTile.modelData.name
                                elide: Text.ElideRight
                                font.pixelSize: Math.round(11 / audioRoot.screenScale)
                                font.weight: eqTile.sel ? Font.DemiBold : Font.Normal
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: eqTile.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                        }
                        HoverHandler { id: eqHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (audioRoot.eqBypassed) {
                                    eqBypassProc.running = false;
                                    eqBypassProc.enable = false;
                                    eqBypassProc.pendingPreset = eqTile.modelData.name;
                                    eqBypassProc.running = true;
                                } else {
                                    loadPresetProc.preset = eqTile.modelData.name;
                                    loadPresetProc.running = false;
                                    loadPresetProc.running = true;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Card 4: Lockscreen Audio (scans ~/.config/quickshell/sounds/ dynamically)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: lockAudioCol.implicitHeight + Math.round(22 / audioRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / audioRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: lockAudioCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / audioRoot.screenScale) }
            spacing: Math.round(8 / audioRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / audioRoot.screenScale)

                Text {
                    text: "LOCKSCREEN AUDIO"
                    font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }

                Text {
                    text: audioRoot.lockSoundFiles.length + (audioRoot.lockSoundFiles.length === 1 ? " track" : " tracks")
                    font.pixelSize: Math.round(9 / audioRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }

                Rectangle {
                    Layout.preferredWidth: Math.round(24 / audioRoot.screenScale)
                    Layout.preferredHeight: Math.round(24 / audioRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / audioRoot.screenScale)
                    color: scanRefHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                    Icon {
                        anchors.centerIn: parent
                        icon: "refresh"
                        font.pixelSize: Math.round(13 / audioRoot.screenScale)
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    HoverHandler { id: scanRefHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { lockSoundsScanProc.running = false; lockSoundsScanProc.running = true; } }
                }
            }

            Text {
                visible: audioRoot.lockSoundFiles.length === 0
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Drop audio files (.mp3, .ogg, .opus, .flac, .wav, .m4a) into ~/.config/quickshell/sounds/ to add selectable tracks."
                font.pixelSize: Math.round(10 / audioRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }

            // Ambient track selector
            ColumnLayout {
                visible: audioRoot.lockSoundFiles.length > 0
                Layout.fillWidth: true
                spacing: Math.round(5 / audioRoot.screenScale)

                Text {
                    text: "Ambient Track"
                    font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / audioRoot.screenScale)

                    Repeater {
                        model: [""].concat(audioRoot.lockSoundFiles)
                        delegate: Rectangle {
                            id: ambTile
                            required property string modelData
                            readonly property bool sel: audioRoot.lockAmbientTrack === modelData
                            height: Math.round(26 / audioRoot.screenScale)
                            width: Math.min(lockAudioCol.width, ambRow.implicitWidth + Math.round(16 / audioRoot.screenScale))
                            radius: root.sharpCorners ? 0 : Math.round(7 / audioRoot.screenScale)
                            color: sel
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                                : (ambHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05))
                            border.width: 1
                            border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)

                            RowLayout {
                                id: ambRow
                                anchors { verticalCenter: parent.verticalCenter; left: parent.left; right: parent.right; leftMargin: Math.round(8 / audioRoot.screenScale); rightMargin: Math.round(8 / audioRoot.screenScale) }
                                spacing: Math.round(4 / audioRoot.screenScale)
                                Icon {
                                    icon: ambTile.modelData === "" ? "volume_off" : "music_note"
                                    font.pixelSize: Math.round(12 / audioRoot.screenScale)
                                    color: ambTile.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                                Text {
                                    Layout.fillWidth: true; Layout.minimumWidth: 0
                                    text: ambTile.modelData === "" ? "None" : audioRoot.formatTrackName(ambTile.modelData)
                                    elide: Text.ElideRight
                                    font.pixelSize: Math.round(10 / audioRoot.screenScale)
                                    font.weight: ambTile.sel ? Font.DemiBold : Font.Normal
                                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                    color: ambTile.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                            }
                            HoverHandler { id: ambHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: audioRoot.saveLockAudio(ambTile.modelData, audioRoot.lockBreachTrack) }
                        }
                    }
                }
            }

            // Breach / lockout track selector
            ColumnLayout {
                visible: audioRoot.lockSoundFiles.length > 0
                Layout.fillWidth: true
                spacing: Math.round(5 / audioRoot.screenScale)

                Text {
                    text: "Lockout / Breach Track"
                    font.pixelSize: Math.round(10 / audioRoot.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / audioRoot.screenScale)

                    Repeater {
                        model: [""].concat(audioRoot.lockSoundFiles)
                        delegate: Rectangle {
                            id: brTile
                            required property string modelData
                            readonly property bool sel: audioRoot.lockBreachTrack === modelData
                            height: Math.round(26 / audioRoot.screenScale)
                            width: Math.min(lockAudioCol.width, brRow.implicitWidth + Math.round(16 / audioRoot.screenScale))
                            radius: root.sharpCorners ? 0 : Math.round(7 / audioRoot.screenScale)
                            color: sel
                                ? (root.vibe ? Qt.rgba(root.vibe.danger.r, root.vibe.danger.g, root.vibe.danger.b, 0.24) : Qt.rgba(0.95, 0.55, 0.66, 0.24))
                                : (brHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05))
                            border.width: 1
                            border.color: sel ? (root.vibe ? root.vibe.danger : "#f38ba8") : Qt.rgba(1, 1, 1, 0.08)

                            RowLayout {
                                id: brRow
                                anchors { verticalCenter: parent.verticalCenter; left: parent.left; right: parent.right; leftMargin: Math.round(8 / audioRoot.screenScale); rightMargin: Math.round(8 / audioRoot.screenScale) }
                                spacing: Math.round(4 / audioRoot.screenScale)
                                Icon {
                                    icon: brTile.modelData === "" ? "volume_off" : "warning"
                                    font.pixelSize: Math.round(12 / audioRoot.screenScale)
                                    color: brTile.sel ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                                Text {
                                    Layout.fillWidth: true; Layout.minimumWidth: 0
                                    text: brTile.modelData === "" ? "None" : audioRoot.formatTrackName(brTile.modelData)
                                    elide: Text.ElideRight
                                    font.pixelSize: Math.round(10 / audioRoot.screenScale)
                                    font.weight: brTile.sel ? Font.DemiBold : Font.Normal
                                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                    color: brTile.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                            }
                            HoverHandler { id: brHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: audioRoot.saveLockAudio(audioRoot.lockAmbientTrack, brTile.modelData) }
                        }
                    }
                }
            }
        }
    }
}
