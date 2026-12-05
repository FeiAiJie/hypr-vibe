import QtQuick
import Quickshell
import Quickshell.Io
import "base"

// Desktop Now Playing widget with MPRIS controls, stream volume, and Cava.
WidgetBase {
    id: widgetRoot

    widgetId: "now-playing"
    showBorder: true
    interactive: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int rowSpacing: widgetRoot.s(14)
    readonly property int artSize: widgetRoot.s(260)
    readonly property int rightColWidth: widgetRoot.s(230)
    readonly property int cardWidth: contentMargin * 2 + artSize + rowSpacing + rightColWidth

    implicitWidth: cardWidth
    implicitHeight: contentRow.implicitHeight + contentMargin * 2

    property bool _destroying: false

    Component.onDestruction: {
        widgetRoot._destroying = true;
        if (cavaCard._cavaAcquired && root.cava) {
            cavaCard._cavaAcquired = false;
            root.cava.release();
        }
        playerctlRetryTimer.stop();
        playerNameRetryTimer.stop();
        playerctlWatcher.running = false;
        playerNameWatcher.running = false;
    }

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    property string playbackStatus: "Stopped"
    property string trackTitle: ""
    property string trackArtist: ""
    property string artUrl: ""
    property double trackLength: 0
    property string playerName: ""
    readonly property bool isPlaying: playbackStatus === "Playing"
    readonly property bool hasMedia: trackTitle !== "" && playbackStatus !== "Stopped"

    // Per-stream PipeWire volume state for the active player.
    property int  appVolume: 0
    property bool appDragging: false
    property int  pendingAppVolume: 0
    property int  appSinkInputIndex: -1

    // Formats seconds as M:SS for playback progress labels.
    function formatTime(secs) {
        const s = Math.max(0, Math.floor(secs));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // Backoff timer for restarting playerctlWatcher after unexpected exits.
    Timer {
        id: playerctlRetryTimer
        property int backoffMs: 1000
        interval: backoffMs
        repeat: false
        onTriggered: {
            backoffMs = Math.min(backoffMs * 2, 30000);
            playerctlWatcher.running = true;
        }
    }

    // Streams active player metadata using ASCII unit separators.
    Process {
        id: playerctlWatcher
        command: ["playerctl", "--player=playerctld", "--follow", "metadata", "-f",
                  "{{status}}\x1f{{title}}\x1f{{artist}}\x1f{{mpris:artUrl}}\x1f{{mpris:length}}\x1f{{position}}"]
        running: true
        onRunningChanged: {
            if (!running && !playerctlRetryTimer.running) playerctlRetryTimer.start();
        }
        stdout: SplitParser {
            onRead: (line) => {
                playerctlRetryTimer.backoffMs = 1000;
                const l = line.trim();
                if (l === "" || l.startsWith("No players")) {
                    widgetRoot.playbackStatus = "Stopped";
                    widgetRoot.trackTitle = "";
                    widgetRoot.trackArtist = "";
                    widgetRoot.artUrl = "";
                    widgetRoot.trackLength = 0;
                    progressBar.displayPos = 0;
                    return;
                }
                const p = l.split("\x1f");
                if (p.length < 6) return;
                widgetRoot.playbackStatus = p[0].trim() || "Stopped";
                widgetRoot.trackTitle   = p[1].trim();
                widgetRoot.trackArtist  = p[2].trim();
                const art = p[3].trim();
                widgetRoot.artUrl = /^(file|https?|data):/.test(art) ? art : "";
                const len = parseInt(p[4], 10);
                widgetRoot.trackLength = isNaN(len) ? 0 : len / 1000000;
                const pos = parseInt(p[5], 10);
                progressBar.displayPos = isNaN(pos) ? 0 : pos / 1000000;
            }
        }
    }

    // Advances the progress bar locally each second while playing.
    Timer {
        interval: 1000
        running: widgetRoot.isPlaying
        repeat: true
        onTriggered: progressBar.displayPos = Math.min(progressBar.displayPos + 1, widgetRoot.trackLength)
    }

    // Backoff timer for restarting playerNameWatcher after exits.
    Timer {
        id: playerNameRetryTimer
        property int backoffMs: 1000
        interval: backoffMs
        repeat: false
        onTriggered: {
            backoffMs = Math.min(backoffMs * 2, 30000);
            playerNameWatcher.running = true;
        }
    }

    // Tracks the underlying MPRIS player name for PipeWire volume matching.
    Process {
        id: playerNameWatcher
        command: ["playerctl", "--follow", "metadata", "-f", "{{playerName}}"]
        running: true
        onRunningChanged: {
            if (!running && !playerNameRetryTimer.running) playerNameRetryTimer.start();
        }
        stdout: SplitParser {
            onRead: (line) => {
                playerNameRetryTimer.backoffMs = 1000;
                widgetRoot.playerName = line.trim();
            }
        }
    }

    // Polls PipeWire sink-inputs to match the active player's stream volume.
    Timer {
        interval: 2000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: if (!widgetRoot.appDragging && !sinkInputQuery.running) sinkInputQuery.running = true
    }
    Process {
        id: sinkInputQuery
        command: ["pactl", "list", "sink-inputs"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!widgetRoot.playerName) { widgetRoot.appSinkInputIndex = -1; return }
                const appKey = widgetRoot.playerName.split(".")[0].toLowerCase()
                const blocks = text.split(/\n(?=Sink Input #)/)
                for (let i = 0; i < blocks.length; i++) {
                    const b = blocks[i]
                    const fields = b.match(/application\.(?:name|process\.binary|icon_name) = "([^"]*)"/gi) || []
                    const combined = fields.join(" ").toLowerCase()
                    if (combined.indexOf(appKey) === -1) continue
                    const idxMatch = /Sink Input #(\d+)/.exec(b)
                    const volMatch = /Volume:.*?(\d+)%/.exec(b)
                    if (idxMatch) widgetRoot.appSinkInputIndex = parseInt(idxMatch[1], 10)
                    if (volMatch) widgetRoot.appVolume = parseInt(volMatch[1], 10)
                    return
                }
                widgetRoot.appSinkInputIndex = -1
            }
        }
    }

    // Applies debounced per-stream volume updates via pactl.
    Timer {
        id: appApplyTimer; interval: 100; repeat: false
        onTriggered: {
            if (widgetRoot.appSinkInputIndex < 0) return;
            widgetRoot.pendingAppVolume = widgetRoot.appVolume;
            setAppVol.running = false;
            setAppVol.command = [
                "pactl", "set-sink-input-volume",
                String(widgetRoot.appSinkInputIndex),
                String(widgetRoot.pendingAppVolume) + "%"
            ];
            setAppVol.running = true;
        }
    }
    Process { id: setAppVol; command: []; running: false }

    Process { id: ctrlPrev; command: ["playerctl", "--player=playerctld", "previous"]   }
    Process { id: ctrlPlay; command: ["playerctl", "--player=playerctld", "play-pause"] }
    Process { id: ctrlNext; command: ["playerctl", "--player=playerctld", "next"]       }

    Row {
        id: contentRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.rowSpacing

        // Square album artwork container with fallback glyph.
        Rectangle {
            id: artFrame
            width: widgetRoot.artSize
            height: widgetRoot.artSize
            radius: root.sharpCorners ? 0 : widgetRoot.s(10)
            color: Qt.rgba(1, 1, 1, 0.05)
            clip: true

            Image {
                id: artImage
                anchors.fill: parent
                source: widgetRoot.artUrl
                fillMode: Image.PreserveAspectCrop
                smooth: true
                visible: status === Image.Ready
            }
            Text {
                anchors.centerIn: parent
                visible: !artImage.visible
                text: "♪"
                font.pixelSize: widgetRoot.s(80)
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                opacity: widgetRoot.hasMedia ? 0.4 : 0.2
            }
        }

        // Right column holding track metadata, controls, volume, and Cava.
        Item {
            id: contentCol
            width: widgetRoot.rightColWidth
            height: widgetRoot.artSize

            Column {
                id: topStack
                anchors.top: parent.top
                width: parent.width
                spacing: widgetRoot.s(10)

                Text {
                    width: parent.width
                    text: widgetRoot.trackTitle || (widgetRoot.hasMedia ? "Unknown" : "No media playing")
                    font.pixelSize: widgetRoot.s(15)
                    font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: widgetRoot.trackArtist
                    font.pixelSize: widgetRoot.s(11)
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    elide: Text.ElideRight
                }

                // Playback progress track and animated fill bar.
                Rectangle {
                    id: progressBar
                    width: parent.width
                    height: widgetRoot.s(4)
                    radius: root.sharpCorners ? 0 : widgetRoot.s(2)
                    color: Qt.rgba(1, 1, 1, 0.10)

                    property double displayPos: 0
                    readonly property double totalLen: widgetRoot.trackLength

                    Rectangle {
                        width: progressBar.totalLen > 0
                            ? progressBar.width * Math.min(progressBar.displayPos / progressBar.totalLen, 1.0)
                            : 0
                        height: parent.height
                        radius: root.sharpCorners ? 0 : widgetRoot.s(2)
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        Behavior on width { NumberAnimation { duration: 800; easing.type: Easing.Linear } }
                    }
                }

                Item {
                    width: parent.width
                    height: timeStart.implicitHeight
                    Text {
                        id: timeStart
                        anchors.left: parent.left
                        text: widgetRoot.formatTime(progressBar.displayPos)
                        font.pixelSize: widgetRoot.s(11)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    Text {
                        anchors.right: parent.right
                        visible: progressBar.totalLen > 0
                        text: widgetRoot.formatTime(progressBar.totalLen)
                        font.pixelSize: widgetRoot.s(11)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }

                // Centered previous, play/pause, and next transport buttons.
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: widgetRoot.s(14)

                    Rectangle {
                        width: widgetRoot.s(36); height: widgetRoot.s(36); radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: prevHov.hovered ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.18) : Qt.rgba(1,1,1,0.10)) : "transparent"
                        opacity: widgetRoot.hasMedia ? 1.0 : 0.35
                        Icon { anchors.centerIn: parent; icon: "skip_previous"; font.pixelSize: widgetRoot.s(18); color: root.vibe ? root.vibe.text : "#F5F3F7" }
                        HoverHandler { id: prevHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (widgetRoot.hasMedia) ctrlPrev.running = true }
                    }
                    Rectangle {
                        width: widgetRoot.s(52); height: widgetRoot.s(52); radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        opacity: widgetRoot.hasMedia ? 1.0 : 0.35
                        Icon {
                            anchors.centerIn: parent
                            icon: widgetRoot.isPlaying ? "pause" : "play_arrow"
                            font.pixelSize: widgetRoot.s(26)
                            color: root.vibe ? root.vibe.background : "#0B1020"
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (widgetRoot.hasMedia) ctrlPlay.running = true }
                    }
                    Rectangle {
                        width: widgetRoot.s(36); height: widgetRoot.s(36); radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: nextHov.hovered ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.18) : Qt.rgba(1,1,1,0.10)) : "transparent"
                        opacity: widgetRoot.hasMedia ? 1.0 : 0.35
                        Icon { anchors.centerIn: parent; icon: "skip_next"; font.pixelSize: widgetRoot.s(18); color: root.vibe ? root.vibe.text : "#F5F3F7" }
                        HoverHandler { id: nextHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (widgetRoot.hasMedia) ctrlNext.running = true }
                    }
                }

                // Per-application stream volume slider.
                Row {
                    width: parent.width
                    visible: widgetRoot.appSinkInputIndex >= 0
                    spacing: widgetRoot.s(8)

                    Icon {
                        id: volIcon
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "volume_up"
                        font.pixelSize: widgetRoot.s(14)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }

                    Item {
                        width: Math.max(widgetRoot.s(20), parent.width - volIcon.implicitWidth - 2 * parent.spacing - volPctText.implicitWidth)
                        height: widgetRoot.s(20)
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            id: appVolTrack
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            height: widgetRoot.s(5)
                            radius: root.sharpCorners ? 0 : widgetRoot.s(2)
                            color: Qt.rgba(1, 1, 1, 0.10)
                            Rectangle {
                                width: parent.width * Math.min(widgetRoot.appVolume / 100.0, 1.0)
                                height: parent.height
                                radius: root.sharpCorners ? 0 : widgetRoot.s(2)
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                Behavior on width { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            preventStealing: true
                            cursorShape: Qt.SizeHorCursor
                            onPressed: (m) => {
                                widgetRoot.appDragging = true
                                widgetRoot.appVolume = Math.max(0, Math.min(100, Math.round(m.x / appVolTrack.width * 100)))
                                widgetRoot.pendingAppVolume = widgetRoot.appVolume; appApplyTimer.restart()
                            }
                            onPositionChanged: (m) => {
                                if (!pressed) return
                                widgetRoot.appVolume = Math.max(0, Math.min(100, Math.round(m.x / appVolTrack.width * 100)))
                                widgetRoot.pendingAppVolume = widgetRoot.appVolume; appApplyTimer.restart()
                            }
                            onReleased: widgetRoot.appDragging = false
                        }
                    }

                    Text {
                        id: volPctText
                        anchors.verticalCenter: parent.verticalCenter
                        text: widgetRoot.appVolume + "%"
                        font.pixelSize: widgetRoot.s(11)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }
            }

            // Shared spectral audio visualizer (reuses single root.cava process, zero extra cava spawns).
            Rectangle {
                id: cavaCard
                anchors.top: topStack.bottom
                anchors.topMargin: widgetRoot.s(10)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                radius: root.sharpCorners ? 0 : widgetRoot.s(10)
                clip: true
                color: root.vibe ? root.vibe.surfaceVariant : "#181B24"

                property bool _cavaAcquired: false
                readonly property bool wantsCava: widgetRoot.isPlaying && !widgetRoot._destroying
                onWantsCavaChanged: {
                    if (!root.cava) return;
                    if (wantsCava && !_cavaAcquired) {
                        _cavaAcquired = true;
                        root.cava.acquire();
                    } else if (!wantsCava && _cavaAcquired) {
                        _cavaAcquired = false;
                        root.cava.release();
                    }
                }
                Component.onCompleted: {
                    if (wantsCava && !_cavaAcquired && root.cava) {
                        _cavaAcquired = true;
                        root.cava.acquire();
                    }
                }

                SpectralCanvas {
                    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; margins: widgetRoot.s(6) }
                    mode: (root.barLayout && root.barLayout.visualizerMode !== "off") ? root.barLayout.visualizerMode : "wave"
                    active: cavaCard.wantsCava
                    sidePaddingRatio: 0.0
                    heightRatio: 0.90
                }
            }
        }
    }
}
