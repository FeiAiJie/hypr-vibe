import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"

Item {
    id: panelVol
    // Physical-density content scale passed from the parent drawer.
    property real screenScale: 1.0
    implicitHeight: cardLayout.implicitHeight + 16

    // Reports whether any dropdown popup is currently visible.
    readonly property bool anyPopupOpen: outputPopup.visible || inputPopup.visible || eqPopup.visible
    // Force-closes all dropdown popups when the active tab changes.
    function closeAllPopups() {
        outputPopup.close(); inputPopup.close(); eqPopup.close();
    }

    // Output volume and mute state.
    property int  volume:  0
    property int  volL:    0
    property int  volR:    0
    property bool muted:   false
    property bool dragging:      false
    property int  pendingVolume: 0

    // Input volume and mute state.
    property int  srcVolume:  0
    property bool srcMuted:   false
    property bool srcDragging:      false
    property int  pendingSrcVolume: 0

    // Active and selectable audio device state.
    property string sinkRaw:    ""
    property string sourceRaw:  ""
    property var    sinkList:   []
    property var    sourceList: []
    property string pendingSink:   ""
    property string pendingSource: ""

    readonly property bool stereoSplit: Math.abs(volL - volR) > 1

    // EasyEffects preset and bypass state.
    property string eqActivePreset: ""
    property bool   eqBypassed: false
    ListModel { id: presetsModel }

    function eqIconFor(name) {
        const n = name.toLowerCase()
        if (n.indexOf("gam") !== -1) return "sports_esports"
        if (n.indexOf("movie") !== -1) return "movie"
        if (n.indexOf("chat") !== -1) return "chat"
        if (n.indexOf("flat") !== -1) return "equalizer"
        return "music_note"
    }

    readonly property string currentSinkLabel: {
        for (let i = 0; i < sinkList.length; i++)
            if (sinkList[i].name === sinkRaw) return sinkList[i].label
        return shortLabel(sinkRaw)
    }
    readonly property string currentSourceLabel: {
        for (let i = 0; i < sourceList.length; i++)
            if (sourceList[i].name === sourceRaw) return sourceList[i].label
        return shortLabel(sourceRaw)
    }

    function sinkIcon(name) {
        if (!name) return "speaker"
        if (name.includes("bluez")) return "headset"
        if (name.includes("hdmi"))  return "tv"
        if (name.includes("usb"))   return "speaker"
        return "speaker"
    }
    function sourceIcon(name) {
        if (!name) return "mic"
        if (name.includes("bluez")) return "bluetooth_audio"
        if (name.includes("usb"))   return "mic"
        return "mic"
    }
    function shortLabel(name) {
        if (!name) return ""
        return name.split(".").pop()
                   .replace(/-/g, " ")
                   .replace(/\b\w/g, function(c) { return c.toUpperCase() })
    }
    function parseDeviceList(text) {
        const lines = text.trim().split("\n")
        const result = []
        for (let i = 0; i < lines.length; i++) {
            const sep = lines[i].indexOf("|")
            if (sep > 0) result.push({ name: lines[i].slice(0, sep),
                                       label: lines[i].slice(sep + 1) })
        }
        return result
    }
    function parsePcts(text) {
        const pcts = []; const re = /\/\s*(\d+)%/g; let m
        while ((m = re.exec(text)) !== null) pcts.push(parseInt(m[1], 10))
        return pcts
    }

    // Subscribes to pactl-relay while visible and debounces burst events.
    property bool _pendingSinkListRefresh: false
    property bool _pendingSourceListRefresh: false
    Socket {
        id: pactlSub
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/pactl-relay.sock"
        connected: panelVol.visible
        onConnectedChanged: {
            if (!connected && panelVol.visible) pactlSubReconnect.restart()
        }
        parser: SplitParser {
            onRead: (line) => {
                if (line.includes(" sink ")) {
                    if (line.includes("'new'") || line.includes("'remove'")) {
                        panelVol._pendingSinkListRefresh = true
                    }
                    sinkEventDebounce.restart()
                }
                if (line.includes(" source ")) {
                    if (line.includes("'new'") || line.includes("'remove'")) {
                        panelVol._pendingSourceListRefresh = true
                    }
                    sourceEventDebounce.restart()
                }
            }
        }
    }
    Timer {
        id: sinkEventDebounce
        interval: 100
        onTriggered: {
            if (sinkRaw !== "") {
                volQuery.running  = false; volQuery.running  = true
                muteQuery.running = false; muteQuery.running = true
            }
            sinkQuery.running = false; sinkQuery.running = true
            if (panelVol._pendingSinkListRefresh) {
                panelVol._pendingSinkListRefresh = false
                sinkListQ.running = false; sinkListQ.running = true
            }
        }
    }
    Timer {
        id: sourceEventDebounce
        interval: 100
        onTriggered: {
            if (sourceRaw !== "") {
                srcVolQuery.running  = false; srcVolQuery.running  = true
                srcMuteQuery.running = false; srcMuteQuery.running = true
            }
            sourceQuery.running = false; sourceQuery.running = true
            if (panelVol._pendingSourceListRefresh) {
                panelVol._pendingSourceListRefresh = false
                sourceListQ.running = false; sourceListQ.running = true
            }
        }
    }
    Timer {
        id: pactlSubReconnect
        interval: 1000
        onTriggered: if (panelVol.visible) pactlSub.connected = true
    }

    // Queries and mutates output volume and mute on the resolved sink.
    Process {
        id: volQuery
        command: ["pactl", "get-sink-volume", sinkRaw]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (dragging) return
                const p = parsePcts(text)
                if (p.length >= 2) { volL = p[0]; volR = p[1] }
                if (p.length >= 1) volume = p[0]
            }
        }
    }
    Process {
        id: muteQuery
        command: ["pactl", "get-sink-mute", sinkRaw]
        running: false
        stdout: StdioCollector {
            onStreamFinished: { muted = text.includes("yes") }
        }
    }
    Timer {
        id: applyTimer; interval: 100; repeat: false
        onTriggered: {
            if (sinkRaw === "") return
            pendingVolume = volume
            setVol.running = false; setVol.running = true
        }
    }
    Process {
        id: setVol
        command: ["pactl", "set-sink-volume", sinkRaw, pendingVolume + "%"]
        running: false
    }
    Process {
        id: toggleMute
        command: ["pactl", "set-sink-mute", sinkRaw, "toggle"]
        running: false
        onRunningChanged: if (!running && sinkRaw !== "") { muteQuery.running = false; muteQuery.running = true }
    }

    // Queries and mutates input volume and mute on the resolved source.
    Process {
        id: srcVolQuery
        command: ["pactl", "get-source-volume", sourceRaw]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (srcDragging) return
                const p = parsePcts(text)
                if (p.length >= 1) srcVolume = p[0]
            }
        }
    }
    Process {
        id: srcMuteQuery
        command: ["pactl", "get-source-mute", sourceRaw]
        running: false
        stdout: StdioCollector {
            onStreamFinished: { srcMuted = text.includes("yes") }
        }
    }
    Timer {
        id: srcApplyTimer; interval: 100; repeat: false
        onTriggered: {
            if (sourceRaw === "") return
            pendingSrcVolume = srcVolume
            setSrcVol.running = false; setSrcVol.running = true
        }
    }
    Process {
        id: setSrcVol
        command: ["pactl", "set-source-volume", sourceRaw, pendingSrcVolume + "%"]
        running: false
    }
    Process {
        id: toggleSrcMute
        command: ["pactl", "set-source-mute", sourceRaw, "toggle"]
        running: false
        onRunningChanged: if (!running && sourceRaw !== "") { srcMuteQuery.running = false; srcMuteQuery.running = true }
    }

    // Lists selectable ALSA and Bluetooth hardware/virtual sinks and sources.
    Process {
        id: sinkListQ
        command: ["bash", "-c",
            "pactl list sinks | awk '/^\\tName:/{n=$2} /^\\tDescription:/{d=substr($0,index($0,$2)); print n\"|\"d}'" +
            " | grep -E '^(alsa_output\\.|bluez_output\\.)'"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: { sinkList = parseDeviceList(text) }
        }
    }
    Process {
        id: sourceListQ
        command: ["bash", "-c",
            "pactl list sources | awk '/^\\tName:/{n=$2; m=(n~/\\.monitor$/)} /^\\tDescription:/{if(!m)print n\"|\"substr($0,index($0,$2))}'" +
            " | grep -E '^(alsa|bluez)_input\\.'"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: { sourceList = parseDeviceList(text) }
        }
    }
    Process {
        id: sinkQuery
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "resolve-endpoint", "sink"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const next = text.trim()
                const changed = next !== sinkRaw
                sinkRaw = next
                if (changed && sinkRaw !== "") {
                    volQuery.running  = false; volQuery.running  = true
                    muteQuery.running = false; muteQuery.running = true
                }
            }
        }
    }
    Process {
        id: sourceQuery
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "resolve-endpoint", "source"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const next = text.trim()
                const changed = next !== sourceRaw
                sourceRaw = next
                if (changed && sourceRaw !== "") {
                    srcVolQuery.running  = false; srcVolQuery.running  = true
                    srcMuteQuery.running = false; srcMuteQuery.running = true
                }
            }
        }
    }
    Process {
        id: setSink
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "audio", "switch-output", pendingSink]
        running: false
        onRunningChanged: if (!running) {
            sinkQuery.running = false; sinkQuery.running = true
            if (sinkRaw !== "") {
                volQuery.running  = false; volQuery.running  = true
                muteQuery.running = false; muteQuery.running = true
            }
            root.refreshAudioEndpoints()
        }
    }
    Process {
        id: setSource
        command: ["pactl", "set-default-source", pendingSource]
        running: false
        onRunningChanged: if (!running) {
            sourceQuery.running = false; sourceQuery.running = true
            if (sourceRaw !== "") {
                srcVolQuery.running  = false; srcVolQuery.running  = true
                srcMuteQuery.running = false; srcMuteQuery.running = true
            }
        }
    }
    // Lists EasyEffects output preset JSON files directly without a shell.
    Process {
        id: listPresetsProc
        command: ["find", Quickshell.env("HOME") + "/.local/share/easyeffects/output",
                  "-maxdepth", "1", "-name", "*.json", "-printf", "%f\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                presetsModel.clear()
                const lines = text.trim().split("\n")
                    .map(s => s.trim().replace(/\.json$/, ""))
                    .filter(s => s !== "")
                lines.sort()
                for (let i = 0; i < lines.length; i++) {
                    presetsModel.append({ name: lines[i], icon: eqIconFor(lines[i]) })
                }
            }
        }
    }
    function refreshEqPresets() {
        listPresetsProc.running = false
        listPresetsProc.running = true
    }
    Component.onCompleted: refreshEqPresets()
    Socket {
        id: presetsWatcher
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/preset-watcher-relay.sock"
        connected: panelVol.visible
        onConnectedChanged: {
            if (!connected && panelVol.visible) presetsWatcherReconnect.restart()
        }
        parser: SplitParser {
            onRead: (line) => refreshEqPresets()
        }
    }
    Timer {
        id: presetsWatcherReconnect
        interval: 1000
        onTriggered: if (panelVol.visible) presetsWatcher.connected = true
    }
    Process {
        id: loadPresetProc
        property string preset: ""
        command: ["easyeffects", "--load-preset", loadPresetProc.preset]
        onExited: if (preset !== "") eqActivePreset = preset
    }
    Process {
        id: eqBypassProc
        property bool enable: false
        property string pendingPresetAfterUnbypass: ""
        command: ["easyeffects", "--bypass", eqBypassProc.enable ? "1" : "2"]
        onExited: {
            eqBypassed = eqBypassProc.enable
            if (!eqBypassProc.enable && pendingPresetAfterUnbypass !== "") {
                loadPresetProc.preset = pendingPresetAfterUnbypass
                pendingPresetAfterUnbypass = ""
                loadPresetProc.running = false
                loadPresetProc.running = true
            }
        }
    }
    Process {
        id: queryPresetProc
        command: ["easyeffects", "--last-loaded-preset", "output"]
        running: true
        stdout: SplitParser {
            onRead: (line) => { const l = line.trim(); if (l) eqActivePreset = l }
        }
    }
    Process {
        id: queryBypassProc
        command: ["easyeffects", "--bypass", "3"]
        running: true
        stdout: SplitParser {
            onRead: (line) => { eqBypassed = line.trim() === "1" }
        }
    }

    // Main volume and audio-device card container.
    Rectangle {
        anchors.fill: parent
        radius: Math.round(10 / screenScale)
        color: root.vibe ? root.vibe.surfaceVariant : "#181B24"
        border.width: 0

        HoverHandler { id: cardHover }

        // Adjusts output volume on scroll wheel input.
        WheelHandler {
            onWheel: (event) => {
                const d = event.angleDelta.y > 0 ? 2 : -2
                volume = Math.max(0, Math.min(100, volume + d))
                pendingVolume = volume; applyTimer.restart()
                event.accepted = true
            }
        }

        ColumnLayout {
            id: cardLayout
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(8 / screenScale) }
            spacing: Math.round(6 / screenScale)

            // Output mute toggle, volume slider, and percentage readout.
            RowLayout {
                Layout.fillWidth: true; spacing: Math.round(6 / screenScale)

                Rectangle {
                    Layout.preferredWidth: Math.round(32 / screenScale)
                    Layout.preferredHeight: Math.round(26 / screenScale)
                    radius: Math.round(13 / screenScale)
                    color: muteHov.hovered
                        ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                  root.vibe ? root.vibe.accent.g : 0.65,
                                  root.vibe ? root.vibe.accent.b : 1.0, 0.22)
                        : (muted ? Qt.rgba(0.95, 0.22, 0.28, 0.15) : Qt.rgba(1,1,1,0.06))
                    border.color: muted ? Qt.rgba(0.95, 0.22, 0.28, 0.55)
                                        : (root.vibe ? root.vibe.border : Qt.rgba(1,1,1,0.10))
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 130 } }
                    Icon {
                        anchors.centerIn: parent
                        icon: muted       ? "volume_off"
                            : volume === 0 ? "volume_mute"
                            : volume < 40  ? "volume_down"
                            :                "volume_up"
                        font.pixelSize: Math.round(16 / screenScale)
                        color: muted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.text : "#F5F3F7")
                        Behavior on color { ColorAnimation { duration: 130 } }
                    }
                    HoverHandler { id: muteHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { if (sinkRaw !== "") { toggleMute.running = false; toggleMute.running = true } } }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(30 / screenScale)
                    Rectangle {
                        id: volTrack
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: Math.round(5 / screenScale); radius: Math.round(2.5 / screenScale)
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            width: parent.width * Math.min(volume / 100.0, 1.0)
                            height: parent.height; radius: Math.round(2.5 / screenScale)
                            color: muted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                            Behavior on color { ColorAnimation { duration: 200 } }
                            Behavior on width  { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: Qt.SizeHorCursor
                        function setFromX(mx) {
                            if (volTrack.width <= 0) return
                            volume = Math.max(0, Math.min(100, Math.round(mx / volTrack.width * 100)))
                            pendingVolume = volume; applyTimer.restart()
                        }
                        onPressed: (m) => { dragging = true; setFromX(m.x) }
                        onPositionChanged: (m) => { if (pressed) setFromX(m.x) }
                        onReleased: dragging = false
                        onCanceled: dragging = false
                    }
                }

                Text {
                    text: volume + "%"
                    Layout.preferredWidth: Math.round(34 / screenScale); horizontalAlignment: Text.AlignRight
                    font.pixelSize: Math.round(10 / screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: muted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                    opacity: cardHover.hovered || dragging ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }

            // Per-channel L/R volume bars shown when stereo split.
            ColumnLayout {
                Layout.fillWidth: true; spacing: Math.round(5 / screenScale)
                visible: stereoSplit
                Repeater {
                    model: [{ ch: "L", vol: volL }, { ch: "R", vol: volR }]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true; spacing: Math.round(6 / screenScale)
                        Text {
                            text: modelData.ch; font.pixelSize: Math.round(9 / screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            Layout.preferredWidth: Math.round(8 / screenScale)
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(1, Math.round(3 / screenScale))
                            radius: Math.round(1.5 / screenScale)
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Rectangle {
                                width: parent.width * Math.min(modelData.vol / 100, 1)
                                height: parent.height; radius: Math.round(1.5 / screenScale)
                                color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.7)
                                                 : Qt.rgba(0.55, 0.65, 1.0, 0.7)
                                Behavior on width { NumberAnimation { duration: 80 } }
                            }
                        }
                        Text {
                            text: modelData.vol + "%"; font.pixelSize: Math.round(9 / screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            Layout.preferredWidth: Math.round(28 / screenScale); horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Math.max(1, Math.round(1 / screenScale)); color: Qt.rgba(1, 1, 1, 0.07) }

            // Input mute button, volume slider, and percentage readout.
            RowLayout {
                Layout.fillWidth: true; spacing: Math.round(6 / screenScale)

                Rectangle {
                    Layout.preferredWidth: Math.round(32 / screenScale)
                    Layout.preferredHeight: Math.round(26 / screenScale)
                    radius: Math.round(13 / screenScale)
                    color: srcMuteHov.hovered
                        ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                  root.vibe ? root.vibe.accent.g : 0.65,
                                  root.vibe ? root.vibe.accent.b : 1.0, 0.22)
                        : (srcMuted ? Qt.rgba(0.95, 0.22, 0.28, 0.15) : Qt.rgba(1,1,1,0.06))
                    border.color: srcMuted ? Qt.rgba(0.95, 0.22, 0.28, 0.55)
                                           : (root.vibe ? root.vibe.border : Qt.rgba(1,1,1,0.10))
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 130 } }
                    Icon {
                        anchors.centerIn: parent
                        icon: srcMuted ? "mic_off" : "mic"
                        font.pixelSize: Math.round(16 / screenScale)
                        color: srcMuted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.text : "#F5F3F7")
                        Behavior on color { ColorAnimation { duration: 130 } }
                    }
                    HoverHandler { id: srcMuteHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { if (sourceRaw !== "") { toggleSrcMute.running = false; toggleSrcMute.running = true } } }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(30 / screenScale)
                    Rectangle {
                        id: srcTrack
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: Math.round(5 / screenScale); radius: Math.round(2.5 / screenScale)
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            width: parent.width * Math.min(srcVolume / 100.0, 1.0)
                            height: parent.height; radius: Math.round(2.5 / screenScale)
                            color: srcMuted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                            Behavior on color { ColorAnimation { duration: 200 } }
                            Behavior on width  { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: Qt.SizeHorCursor
                        function setFromX(mx) {
                            if (srcTrack.width <= 0) return
                            srcVolume = Math.max(0, Math.min(100, Math.round(mx / srcTrack.width * 100)))
                            pendingSrcVolume = srcVolume; srcApplyTimer.restart()
                        }
                        onPressed: (m) => { srcDragging = true; setFromX(m.x) }
                        onPositionChanged: (m) => { if (pressed) setFromX(m.x) }
                        onReleased: srcDragging = false
                        onCanceled: srcDragging = false
                    }
                }

                Text {
                    text: srcVolume + "%"
                    Layout.preferredWidth: Math.round(34 / screenScale); horizontalAlignment: Text.AlignRight
                    font.pixelSize: Math.round(10 / screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: srcMuted ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                    opacity: cardHover.hovered || srcDragging ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: Math.max(1, Math.round(1 / screenScale)); color: Qt.rgba(1, 1, 1, 0.07) }

            // Output device selector dropdown.
            Rectangle {
                id: outputHdr
                // Elevates stacking order while the output popup is open.
                z: outputPopup.visible ? 1000 : 11
                Layout.fillWidth: true
                implicitHeight: Math.round(30 / screenScale); radius: Math.round(8 / screenScale)
                color: outputHdrHov.hovered ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.05)
                border.width: 0
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors { fill: parent; leftMargin: Math.round(12 / screenScale); rightMargin: Math.round(12 / screenScale) }
                    spacing: Math.round(5 / screenScale)
                    Icon {
                        icon: sinkIcon(sinkRaw); font.pixelSize: Math.round(14 / screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        text: currentSinkLabel || "Output"
                        font.pixelSize: Math.round(10 / screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    }
                    Icon {
                        icon: "expand_more"; font.pixelSize: Math.round(14 / screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        rotation: outputPopup.visible ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                }

                HoverHandler {
                    id: outputHdrHov
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (!hovered && outputPopup.visible) outputCloseTimer.restart()
                }
                TapHandler {
                    onTapped: {
                        if (outputPopup.visible) { outputPopup.close(); return }
                        inputPopup.close(); eqPopup.close()
                        outputPopup.open()
                    }
                }

                // Delays closing the output popup after pointer exit.
                Timer {
                    id: outputCloseTimer
                    interval: 180
                    onTriggered: if (!outputHdrHov.hovered && !outputPopupHov.hovered) outputPopup.close()
                }

                // Output device selector popup window.
                Popup {
                    popupType: Popup.Window
                    id: outputPopup
                    y: parent.height + 4
                    z: 1000
                    width: parent.width
                    padding: 4
                    modal: true
                    dim: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    // Sizes the popup up to a scrollable viewport cap.
                    implicitHeight: Math.min(outputCol.implicitHeight, Math.round(240 / screenScale)) + topPadding + bottomPadding

                    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 110 } }

                    background: Rectangle {
                        radius: Math.round(8 / screenScale)
                        // Opaque popup surface for foreground legibility.
                        color: root.vibe ? root.vibe.surfaceOpaque : "#181B24"
                        border.width: 0
                    }

                    contentItem: Flickable {
                        clip: true
                        contentWidth: width
                        contentHeight: outputCol.implicitHeight
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: outputCol
                            width: parent.width
                            spacing: Math.round(2 / screenScale)
                            // Tracks pointer hover over popup rows.
                            HoverHandler {
                                id: outputPopupHov
                                onHoveredChanged: if (!hovered) outputCloseTimer.restart()
                            }
                            Repeater {
                                model: sinkList
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool isCurrent: modelData.name === sinkRaw
                                    width: outputPopup.availableWidth; height: Math.round(30 / screenScale); radius: Math.round(6 / screenScale)
                                    color: isCurrent
                                        ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                                  root.vibe ? root.vibe.accent.g : 0.65,
                                                  root.vibe ? root.vibe.accent.b : 1.0, 0.20)
                                        : (popItemHov.hovered ? Qt.rgba(1,1,1,0.08) : "transparent")
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: Math.round(8 / screenScale); rightMargin: Math.round(8 / screenScale) }
                                        spacing: Math.round(5 / screenScale)
                                        Icon {
                                            icon: isCurrent ? "check" : ""; font.pixelSize: Math.round(10 / screenScale)
                                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                            Layout.preferredWidth: Math.round(14 / screenScale)
                                        }
                                        Text {
                                            text: modelData.label; font.pixelSize: Math.round(10 / screenScale)
                                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                            color: isCurrent ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                                             : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                            Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                                        }
                                    }
                                    HoverHandler { id: popItemHov; cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            outputPopup.close()
                                            if (!isCurrent) {
                                                pendingSink = modelData.name
                                                setSink.running = false; setSink.running = true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Input device selector dropdown.
            Rectangle {
                id: inputHdr
                // Elevates stacking order while the input popup is open.
                z: inputPopup.visible ? 1000 : 10
                Layout.fillWidth: true
                implicitHeight: Math.round(30 / screenScale); radius: Math.round(8 / screenScale)
                color: inputHdrHov.hovered ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.05)
                border.width: 0
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors { fill: parent; leftMargin: Math.round(12 / screenScale); rightMargin: Math.round(12 / screenScale) }
                    spacing: Math.round(5 / screenScale)
                    Icon {
                        icon: sourceIcon(sourceRaw); font.pixelSize: Math.round(14 / screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        text: currentSourceLabel || "Input"
                        font.pixelSize: Math.round(10 / screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    }
                    Icon {
                        icon: "expand_more"; font.pixelSize: Math.round(14 / screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        rotation: inputPopup.visible ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                }

                HoverHandler {
                    id: inputHdrHov
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (!hovered && inputPopup.visible) inputCloseTimer.restart()
                }
                TapHandler {
                    onTapped: {
                        if (inputPopup.visible) { inputPopup.close(); return }
                        outputPopup.close(); eqPopup.close()
                        inputPopup.open()
                    }
                }

                Timer {
                    id: inputCloseTimer
                    interval: 180
                    onTriggered: if (!inputHdrHov.hovered && !inputPopupHov.hovered) inputPopup.close()
                }

                Popup {
                    popupType: Popup.Window
                    id: inputPopup
                    y: parent.height + 4
                    z: 1000
                    width: parent.width
                    padding: 4
                    modal: true
                    dim: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    // Sizes the popup up to a scrollable viewport cap.
                    implicitHeight: Math.min(inputCol.implicitHeight, Math.round(240 / screenScale)) + topPadding + bottomPadding

                    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 110 } }

                    background: Rectangle {
                        radius: Math.round(8 / screenScale)
                        // Opaque popup surface for foreground legibility.
                        color: root.vibe ? root.vibe.surfaceOpaque : "#181B24"
                        border.width: 0
                    }

                    contentItem: Flickable {
                        clip: true
                        contentWidth: width
                        contentHeight: inputCol.implicitHeight
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: inputCol
                            width: parent.width
                            spacing: Math.round(2 / screenScale)
                            // Tracks pointer hover over popup rows.
                            HoverHandler {
                                id: inputPopupHov
                                onHoveredChanged: if (!hovered) inputCloseTimer.restart()
                            }
                            Repeater {
                                model: sourceList
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool isCurrent: modelData.name === sourceRaw
                                    width: inputPopup.availableWidth; height: Math.round(30 / screenScale); radius: Math.round(6 / screenScale)
                                    color: isCurrent
                                        ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                                  root.vibe ? root.vibe.accent.g : 0.65,
                                                  root.vibe ? root.vibe.accent.b : 1.0, 0.20)
                                        : (srcPopItemHov.hovered ? Qt.rgba(1,1,1,0.08) : "transparent")
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: Math.round(8 / screenScale); rightMargin: Math.round(8 / screenScale) }
                                        spacing: Math.round(5 / screenScale)
                                        Icon {
                                            icon: isCurrent ? "check" : ""; font.pixelSize: Math.round(10 / screenScale)
                                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                            Layout.preferredWidth: Math.round(14 / screenScale)
                                        }
                                        Text {
                                            text: modelData.label; font.pixelSize: Math.round(10 / screenScale)
                                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                            color: isCurrent ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                                             : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                            Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                                        }
                                    }
                                    HoverHandler { id: srcPopItemHov; cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            inputPopup.close()
                                            if (!isCurrent) {
                                                pendingSource = modelData.name
                                                setSource.running = false; setSource.running = true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // EQ preset dropdown and advanced mixer launch row.
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / screenScale)

            Rectangle {
                id: eqHdr
                z: eqPopup.visible ? 1000 : 9
                Layout.fillWidth: true
                implicitHeight: Math.round(28 / screenScale); radius: Math.round(8 / screenScale)
                color: eqHdrHov.hovered ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.05)
                border.width: 0
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors { fill: parent; leftMargin: Math.round(12 / screenScale); rightMargin: Math.round(12 / screenScale) }
                    spacing: Math.round(5 / screenScale)
                    Icon {
                        icon: eqBypassed ? "block" : "equalizer"; font.pixelSize: Math.round(14 / screenScale)
                        color: eqBypassed ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }
                    Text {
                        text: eqBypassed ? "EQ Off" : (eqActivePreset || "EQ Preset")
                        font.pixelSize: Math.round(10 / screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    }
                    Icon {
                        icon: "expand_more"; font.pixelSize: Math.round(14 / screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        rotation: eqPopup.visible ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                }

                HoverHandler {
                    id: eqHdrHov
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (!hovered && eqPopup.visible) eqCloseTimer.restart()
                }
                TapHandler {
                    onTapped: {
                        if (eqPopup.visible) { eqPopup.close(); return }
                        outputPopup.close(); inputPopup.close()
                        eqPopup.open()
                    }
                }

                Timer {
                    id: eqCloseTimer
                    interval: 180
                    onTriggered: if (!eqHdrHov.hovered && !eqPopupHov.hovered) eqPopup.close()
                }

                Popup {
                    popupType: Popup.Window
                    id: eqPopup
                    y: parent.height + 4
                    z: 1000
                    width: parent.width
                    padding: 4
                    modal: true
                    dim: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    // Sizes the popup up to a scrollable viewport cap.
                    implicitHeight: Math.min(eqCol.implicitHeight, Math.round(240 / screenScale)) + topPadding + bottomPadding

                    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 110 } }

                    background: Rectangle {
                        radius: Math.round(8 / screenScale)
                        // Opaque popup surface for foreground legibility.
                        color: root.vibe ? root.vibe.surfaceOpaque : "#181B24"
                        border.width: 0
                    }

                    contentItem: Flickable {
                        clip: true
                        contentWidth: width
                        contentHeight: eqCol.implicitHeight
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: eqCol
                            width: parent.width
                            spacing: Math.round(2 / screenScale)
                            // Tracks pointer hover over popup rows.
                            HoverHandler {
                                id: eqPopupHov
                                onHoveredChanged: if (!hovered) eqCloseTimer.restart()
                            }

                            Rectangle {
                                width: eqPopup.availableWidth; height: Math.round(26 / screenScale); radius: Math.round(6 / screenScale)
                                color: eqBypassed ? Qt.rgba(0.95, 0.22, 0.28, 0.15) : (bypassToggleHov.hovered ? Qt.rgba(1,1,1,0.08) : "transparent")
                                RowLayout {
                                    anchors { fill: parent; leftMargin: Math.round(8 / screenScale); rightMargin: Math.round(8 / screenScale) }
                                    spacing: Math.round(5 / screenScale)
                                    Icon { icon: "block"; font.pixelSize: Math.round(10 / screenScale); color: eqBypassed ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3") }
                                    Text {
                                        text: eqBypassed ? "Bypassed (click to re-enable)" : "Bypass EQ"
                                        font.pixelSize: Math.round(10 / screenScale)
                                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                        color: eqBypassed ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                                    }
                                }
                                HoverHandler { id: bypassToggleHov; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: {
                                        eqPopup.close()
                                        eqBypassProc.pendingPresetAfterUnbypass = ""
                                        eqBypassProc.enable = !eqBypassed
                                        eqBypassProc.running = false
                                        eqBypassProc.running = true
                                    }
                                }
                            }

                            Repeater {
                                model: presetsModel
                                delegate: Rectangle {
                                    id: presetDelegate
                                    required property string name
                                    required property string icon
                                    readonly property bool isCurrent: name === eqActivePreset && !eqBypassed
                                    width: eqPopup.availableWidth; height: Math.round(30 / screenScale); radius: Math.round(6 / screenScale)
                                    color: isCurrent
                                        ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                                  root.vibe ? root.vibe.accent.g : 0.65,
                                                  root.vibe ? root.vibe.accent.b : 1.0, 0.20)
                                        : (eqPopItemHov.hovered ? Qt.rgba(1,1,1,0.08) : "transparent")
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: Math.round(8 / screenScale); rightMargin: Math.round(8 / screenScale) }
                                        spacing: Math.round(5 / screenScale)
                                        Icon {
                                            icon: presetDelegate.icon; font.pixelSize: Math.round(12 / screenScale)
                                            color: isCurrent ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                            Layout.preferredWidth: Math.round(16 / screenScale)
                                        }
                                        Text {
                                            text: name; font.pixelSize: Math.round(10 / screenScale)
                                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                            color: isCurrent ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                                             : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                            Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                                        }
                                    }
                                    HoverHandler { id: eqPopItemHov; cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            eqPopup.close()
                                            if (eqBypassed) {
                                                eqBypassProc.pendingPresetAfterUnbypass = name
                                                eqBypassProc.enable = false
                                                eqBypassProc.running = false
                                                eqBypassProc.running = true
                                            } else {
                                                loadPresetProc.preset  = name
                                                loadPresetProc.running = false
                                                loadPresetProc.running = true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Icon button launching the external pavucontrol mixer detached.
            Rectangle {
                Layout.preferredWidth: Math.round(28 / screenScale)
                Layout.preferredHeight: Math.round(28 / screenScale)
                radius: Math.round(8 / screenScale)
                color: mixerHov.hovered ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.04)
                Behavior on color { ColorAnimation { duration: 100 } }
                Icon {
                    anchors.centerIn: parent
                    icon: "tune"
                    font.pixelSize: Math.round(13 / screenScale)
                    color: mixerHov.hovered
                        ? (root.vibe ? root.vibe.text : "#F5F3F7")
                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                HoverHandler { id: mixerHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Quickshell.execDetached(["pavucontrol-qt"]) }
                ToolTip.visible: mixerHov.hovered
                ToolTip.text: "Advanced Mixer"
                ToolTip.delay: 400
            }
            }

        }
    }
}
