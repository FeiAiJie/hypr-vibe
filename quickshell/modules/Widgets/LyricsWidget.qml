import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "base"

// Desktop synced lyrics widget inspired by end4-pC (fetches .lrc from LRCLIB with local cache).
WidgetBase {
    id: widgetRoot

    widgetId: "lyrics"
    showBorder: true
    interactive: false

    readonly property int contentMargin: widgetRoot.s(14)
    readonly property int cardWidth: widgetRoot.s(460)
    implicitWidth: cardWidth
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    property string trackTitle: ""
    property string trackArtist: ""
    property string playbackStatus: "Stopped"
    property double trackPos: 0.0
    property var lyricsLines: []
    property string lyricsState: "idle" // "idle", "loading", "synced", "plain", "none"
    property string _lastTrackKey: ""
    property int currentLineIdx: -1

    readonly property bool isPlaying: playbackStatus === "Playing"

    function _updateCurrentLine() {
        if (lyricsState !== "synced" || lyricsLines.length === 0) {
            currentLineIdx = -1;
            return;
        }
        let idx = -1;
        for (let i = 0; i < lyricsLines.length; i++) {
            if (lyricsLines[i].t <= trackPos + 0.25) idx = i;
            else break;
        }
        currentLineIdx = idx;
    }

    function _fetchLyrics(title, artist) {
        if (!title) {
            lyricsLines = [];
            lyricsState = "idle";
            currentLineIdx = -1;
            return;
        }
        const key = (artist + "||" + title).toLowerCase();
        if (key === _lastTrackKey) return;
        _lastTrackKey = key;
        lyricsLines = [];
        lyricsState = "loading";
        currentLineIdx = -1;

        lyricsFetcher.running = false;
        lyricsFetcher.command = [
            "python3", "-c",
            "import hashlib, json, os, re, sys, urllib.parse, urllib.request\n" +
            "title, artist = sys.argv[1].strip(), sys.argv[2].strip()\n" +
            "cache_dir = os.path.expanduser('~/.cache/lyrics')\n" +
            "os.makedirs(cache_dir, exist_ok=True)\n" +
            "key = hashlib.sha1((artist.lower() + '|' + title.lower()).encode()).hexdigest()\n" +
            "cf = os.path.join(cache_dir, key + '.json')\n" +
            "if os.path.isfile(cf):\n" +
            "    print(open(cf, encoding='utf-8').read())\n" +
            "    sys.exit(0)\n" +
            "q = urllib.parse.urlencode({'track_name': title, 'artist_name': artist})\n" +
            "url = 'https://lrclib.net/api/get?' + q\n" +
            "req = urllib.request.Request(url, headers={'User-Agent': 'Quickshell-Rice/1.0'})\n" +
            "out = {'state': 'none', 'lines': []}\n" +
            "try:\n" +
            "    with urllib.request.urlopen(req, timeout=6) as r:\n" +
            "        d = json.loads(r.read().decode('utf-8'))\n" +
            "    synced = (d.get('syncedLyrics') or '').strip()\n" +
            "    plain = (d.get('plainLyrics') or '').strip()\n" +
            "    if synced:\n" +
            "        lines = []\n" +
            "        for ln in synced.splitlines():\n" +
            "            m = re.match(r'^\\[(\\d+):(\\d+(?:\\.\\d+)?)\\]\\s*(.*)$', ln.strip())\n" +
            "            if m:\n" +
            "                t = int(m.group(1)) * 60.0 + float(m.group(2))\n" +
            "                txt = m.group(3).strip() or '♪'\n" +
            "                lines.append({'t': t, 'text': txt})\n" +
            "        if lines:\n" +
            "            out = {'state': 'synced', 'lines': lines}\n" +
            "    elif plain:\n" +
            "        lines = [{'t': 0, 'text': ln.strip()} for ln in plain.splitlines() if ln.strip()][:60]\n" +
            "        if lines:\n" +
            "            out = {'state': 'plain', 'lines': lines}\n" +
            "except Exception:\n" +
            "    pass\n" +
            "open(cf, 'w', encoding='utf-8').write(json.dumps(out))\n" +
            "print(json.dumps(out))\n",
            title, artist
        ];
        lyricsFetcher.running = true;
    }

    Process {
        id: lyricsFetcher
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
                    widgetRoot.lyricsState = d.state || "none";
                    widgetRoot.lyricsLines = Array.isArray(d.lines) ? d.lines : [];
                    widgetRoot._updateCurrentLine();
                } catch (e) {
                    widgetRoot.lyricsState = "none";
                    widgetRoot.lyricsLines = [];
                }
            }
        }
    }

    // Polls active MPRIS track metadata & playback position cleanly (pauses on fullscreen gaming).
    Process {
        id: metaPoll
        command: ["playerctl", "metadata", "--format", "{{status}}\t{{position}}\t{{artist}}\t{{title}}"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    widgetRoot.playbackStatus = "Stopped";
                    return;
                }
                const p = raw.split("\t");
                if (p.length >= 4) {
                    widgetRoot.playbackStatus = p[0] || "Stopped";
                    const posUs = parseFloat(p[1]);
                    if (Number.isFinite(posUs)) widgetRoot.trackPos = posUs / 1000000.0;
                    const artist = p[2] || "";
                    const title = p[3] || "";
                    if (title !== widgetRoot.trackTitle || artist !== widgetRoot.trackArtist) {
                        widgetRoot.trackArtist = artist;
                        widgetRoot.trackTitle = title;
                        widgetRoot._fetchLyrics(title, artist);
                    }
                    widgetRoot._updateCurrentLine();
                }
            }
        }
    }

    Timer {
        interval: widgetRoot.isPlaying ? 1000 : 4000
        running: !root.anyScreenFullscreen
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!metaPoll.running) metaPoll.running = true;
        }
    }

    // Smooth 250ms local interpolation between playerctl polls while playing.
    Timer {
        interval: 250
        running: widgetRoot.isPlaying && widgetRoot.lyricsState === "synced" && !root.anyScreenFullscreen
        repeat: true
        onTriggered: {
            widgetRoot.trackPos += 0.25;
            widgetRoot._updateCurrentLine();
        }
    }

    readonly property string prevLine: (lyricsState === "synced" && currentLineIdx > 0)
        ? lyricsLines[currentLineIdx - 1].text : ""
    readonly property string activeLine: {
        if (lyricsState === "synced") {
            if (currentLineIdx >= 0 && currentLineIdx < lyricsLines.length) return lyricsLines[currentLineIdx].text;
            return lyricsLines.length > 0 ? "♪  " + lyricsLines[0].text : "♪";
        }
        if (lyricsState === "plain" && lyricsLines.length > 0) return lyricsLines[0].text;
        if (lyricsState === "loading") return "Fetching synced lyrics…";
        if (trackTitle !== "" && playbackStatus !== "Stopped") return "No synced lyrics found for this track";
        return "Play music to see live synced lyrics";
    }
    readonly property string nextLine: {
        if (lyricsState === "synced" && currentLineIdx + 1 >= 0 && currentLineIdx + 1 < lyricsLines.length) {
            return lyricsLines[currentLineIdx + 1].text;
        }
        if (lyricsState === "plain" && lyricsLines.length > 1) return lyricsLines[1].text;
        return "";
    }

    ColumnLayout {
        id: contentCol
        anchors {
            left: parent.left; right: parent.right; top: parent.top
            margins: widgetRoot.contentMargin
        }
        spacing: widgetRoot.s(5)

        RowLayout {
            Layout.fillWidth: true
            spacing: widgetRoot.s(6)
            Icon {
                icon: "lyrics"
                font.pixelSize: widgetRoot.s(13)
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
            Text {
                text: widgetRoot.trackTitle !== ""
                    ? (widgetRoot.trackTitle + (widgetRoot.trackArtist ? (" · " + widgetRoot.trackArtist) : ""))
                    : "SYNCED LYRICS"
                font.pixelSize: widgetRoot.s(10)
                font.bold: true
                font.letterSpacing: widgetRoot.trackTitle === "" ? 1.4 : 0.3
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        Text {
            visible: widgetRoot.prevLine !== ""
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: widgetRoot.prevLine
            font.pixelSize: widgetRoot.s(11)
            font.family: root.vibe ? root.vibe.fontBody : "Inter"
            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            opacity: 0.55
            elide: Text.ElideRight
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: widgetRoot.activeLine
            font.pixelSize: widgetRoot.s(15)
            font.bold: true
            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
            color: root.vibe ? root.vibe.text : "#F5F3F7"
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Text {
            visible: widgetRoot.nextLine !== ""
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: widgetRoot.nextLine
            font.pixelSize: widgetRoot.s(11)
            font.family: root.vibe ? root.vibe.fontBody : "Inter"
            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            opacity: 0.65
            elide: Text.ElideRight
        }
    }
}
