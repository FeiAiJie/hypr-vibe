import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// Native WlSessionLock screen with PAM auth, breach decoy mode, and audio.
WlSessionLock {
    id: sessionLock

    // Engages the compositor session lock and pauses active MPRIS players.
    function lock() {
        sessionLock.locked = true;
        pauseMediaProc.running = false;
        pauseMediaProc.running = true;
    }

    // Persists lockout state atomically at lock scope to survive unlock.
    function persistLockoutState(count, until, breached, round) {
        const json = JSON.stringify({
            failCount: count,
            lockedUntil: until,
            breached: breached,
            round: round
        });
        lockoutWriterFile.setText(json);
    }

    property Process pauseMediaProc: Process {
        id: pauseMediaProc
        command: ["playerctl", "-a", "pause"]
    }

    property FileView lockoutWriterFile: FileView {
        id: lockoutWriterFile
        path: Quickshell.env("HOME") + "/.cache/lockscreen_lockout.json"
        atomicWrites: true
        printErrors: true
    }

    surface: Component {
        WlSessionLockSurface {
            id: lockSurface
            color: "black"

            readonly property bool isMainMonitor: screen && screen.name === root.mainScreenName
            readonly property real screenScale: root.screenScaleFor(screen)
            readonly property real cardWidth: Math.round(480 / screenScale)
            readonly property real cardHeight: Math.round(220 / screenScale)
            readonly property real inputWidth: Math.round(320 / screenScale)
            readonly property real inputHeight: Math.round(48 / screenScale)

            // Formats integers 0-99 as Japanese kanji numerals.
            function toKanjiNum(n) {
                const d = ["〇","一","二","三","四","五","六","七","八","九"];
                if (n === 0) return "〇";
                if (n < 10) return d[n];
                if (n === 10) return "十";
                if (n < 20) return "十" + d[n - 10];
                const t = Math.floor(n / 10);
                const o = n % 10;
                return d[t] + "十" + (o > 0 ? d[o] : "");
            }

            // Formats a four-digit year using kanji digits.
            function toKanjiYear(y) {
                const d = ["〇","一","二","三","四","五","六","七","八","九"];
                const s = y.toString();
                let result = "";
                for (let i = 0; i < s.length; i++) result += d[parseInt(s[i], 10)];
                return result;
            }

            // Formats the current local date in Japanese kanji form.
            function kanjiDate() {
                const now = new Date();
                const wd = ["日","月","火","水","木","金","土"][now.getDay()];
                return toKanjiYear(now.getFullYear()) + "年" +
                       toKanjiNum(now.getMonth() + 1) + "月" +
                       toKanjiNum(now.getDate()) + "日" +
                       "（" + wd + "）";
            }

            // Formats the current local time consistently as HH:MM:ss (12h or 24h).
            function clockTime() {
                const now = new Date();
                if (root.timeSettings) return root.timeSettings.formatTime(now);
                return String(now.getHours()).padStart(2, "0") + ":" +
                       String(now.getMinutes()).padStart(2, "0") + ":" +
                       String(now.getSeconds()).padStart(2, "0");
            }

            property var _dateNow: new Date()
            property real _nowMs: Date.now()

            // Ticks clock and clears lockout after cooldown ends.
            Timer {
                interval: 1000
                running: true
                repeat: true
                onTriggered: {
                    const wasLockedOut = lockSurface.isLockedOut;
                    lockSurface._dateNow = new Date();
                    lockSurface._nowMs = Date.now();
                    if (lockSurface.isMainMonitor && wasLockedOut && !lockSurface.isLockedOut) {
                        lockSurface.clearLockout();
                    }
                }
            }

            // Watches vibe_state.json and Matugen state for main-monitor wallpaper.
            property string _vibeWallpaperPath: ""
            readonly property string wallpaperPath: {
                if (root.vibe && root.vibe.matugenActive) {
                    const wsMap = root.vibe.matugenWorkspaceWallpapers;
                    if (wsMap && wsMap["1"]) return String(wsMap["1"]);
                    if (root.vibe.matugenWallpaper) return String(root.vibe.matugenWallpaper);
                }
                return _vibeWallpaperPath;
            }
            FileView {
                id: stateFile
                path: Quickshell.env("HOME") + "/.cache/vibe_state.json"
                watchChanges: lockSurface.isMainMonitor
                preload: lockSurface.isMainMonitor
                blockLoading: false
                onFileChanged: if (lockSurface.isMainMonitor) reload()
                onLoaded: {
                    if (!lockSurface.isMainMonitor) return;
                    const raw = (stateFile.text() || "").trim();
                    if (!raw) return;
                    try {
                        const data = JSON.parse(raw);
                        const path = data.wallpapers ? data.wallpapers["1"] : undefined;
                        if (path) lockSurface._vibeWallpaperPath = path;
                    } catch (e) {}
                }
            }

            // Lockout state synced across surfaces via lockscreen_lockout.json.
            readonly property int maxFailAttempts: 3
            readonly property int lockoutCooldownMs: 60 * 1000
            property bool lockoutLoaded: false
            property int failCount: 0
            property real lockedUntil: 0
            property bool breached: false
            property int round: 0
            readonly property real tauntScale: 1 + 0.18 * Math.min(round, 6)
            readonly property bool isLockedOut: lockedUntil > _nowMs
            readonly property int secondsRemaining: Math.max(0, Math.ceil((lockedUntil - _nowMs) / 1000))

            FileView {
                id: lockoutFile
                path: Quickshell.env("HOME") + "/.cache/lockscreen_lockout.json"
                watchChanges: true
                preload: true
                blockLoading: false
                onFileChanged: reload()
                onLoaded: {
                    const raw = (lockoutFile.text() || "").trim();
                    if (raw) {
                        try {
                            const data = JSON.parse(raw);
                            lockSurface.failCount = data.failCount || 0;
                            lockSurface.lockedUntil = data.lockedUntil || 0;
                            lockSurface.breached = data.breached || false;
                            lockSurface.round = data.round || 0;
                        } catch (e) {}
                    }
                    lockSurface.lockoutLoaded = true;
                }
                onLoadFailed: lockSurface.lockoutLoaded = true
            }

            function writeLockoutState(count, until) {
                sessionLock.persistLockoutState(count, until, lockSurface.breached, lockSurface.round);
            }

            // User-selected ambient and breach tracks from ~/.config/quickshell/sounds/.
            readonly property string soundsDir: Quickshell.env("HOME") + "/.config/quickshell/sounds/"
            property string selectedAmbientTrack: ""
            property string selectedBreachTrack: ""
            readonly property string ambientTrackPath: selectedAmbientTrack !== "" ? (soundsDir + selectedAmbientTrack) : ""
            readonly property string breachTrackPath: selectedBreachTrack !== "" ? (soundsDir + selectedBreachTrack) : ""

            function _safeTrackName(val) {
                const s = String(val || "").replace(/[\/\\]/g, "").trim();
                return (s === "" || s === "." || s === "..") ? "" : s;
            }

            FileView {
                id: lockAudioConfigFile
                path: Quickshell.env("HOME") + "/.cache/lockscreen_audio.json"
                watchChanges: lockSurface.isMainMonitor
                preload: lockSurface.isMainMonitor
                blockLoading: false
                printErrors: false
                onFileChanged: if (lockSurface.isMainMonitor) reload()
                onLoaded: {
                    if (!lockSurface.isMainMonitor) return;
                    const raw = (lockAudioConfigFile.text() || "").trim();
                    if (!raw) return;
                    try {
                        const data = JSON.parse(raw);
                        lockSurface.selectedAmbientTrack = lockSurface._safeTrackName(data.ambientTrack);
                        lockSurface.selectedBreachTrack  = lockSurface._safeTrackName(data.breachTrack);
                    } catch (e) {}
                }
            }

            Process {
                id: lockMusicProc
                command: ["sh", "-c", "[ -f \"$1\" ] && exec ffplay -nodisp -loglevel quiet -loop 0 -volume 35 \"$1\"", "_",
                    lockSurface.ambientTrackPath]
                running: sessionLock.locked && lockSurface.isMainMonitor && lockSurface.lockoutLoaded && !lockSurface.breached && lockSurface.ambientTrackPath !== ""
            }
            Process {
                id: breachMusicProc
                command: ["sh", "-c", "[ -f \"$1\" ] && exec ffplay -nodisp -loglevel quiet -loop 0 -volume 35 \"$1\"", "_",
                    lockSurface.breachTrackPath]
                running: sessionLock.locked && lockSurface.isMainMonitor && lockSurface.lockoutLoaded && lockSurface.breached && lockSurface.breachTrackPath !== ""
            }

            // Latches breach mode and starts a cooldown lockout.
            function triggerLockout() {
                if (lockSurface.isLockedOut) return;
                const until = Date.now() + lockSurface.lockoutCooldownMs;
                lockSurface.breached = true;
                lockSurface.round += 1;
                lockSurface.failCount = lockSurface.maxFailAttempts;
                lockSurface.lockedUntil = until;
                writeLockoutState(lockSurface.maxFailAttempts, until);
            }

            // Clears cooldown counters while keeping breach mode active.
            function clearLockout() {
                lockSurface.failCount = 0;
                lockSurface.lockedUntil = 0;
                writeLockoutState(0, 0);
            }

            // Resets all lockout and breach state after valid PAM auth.
            function resetBreach() {
                lockSurface.breached = false;
                lockSurface.round = 0;
                lockSurface.failCount = 0;
                lockSurface.lockedUntil = 0;
                writeLockoutState(0, 0);
            }

            // Secondary-monitor taunt pool with optional local Ollama override.
            property string hackerLine: "🔒 SYSTEM COMPROMISED. I LIVE HERE NOW. 👾"
            property var tauntLines: [
                "🔒 SYSTEM COMPROMISED. I LIVE HERE NOW. 👾",
                "LAWL, you guessed wrong! 🤣",
                "ALL YOUR BASE ARE BELONG TO US!! 👾",
                "Not even close. 😏",
                "Come on, are you even trying? 🙄",
                "NICE TRY, N00B. ACCESS: DENIED. 💀",
                "GAME OVER, INSERT COIN TO CONTINUE 🕹️",
                "u wot m8? wrong password lol 👾",
                "Pathetic. Try harder, human. 🤖",
                "HACK THE PLANET. starting with this one. 💻",
                "404: ACCESS NOT FOUND 🚫",
                "This machine belongs to me now, gg. 👾🏆"
            ]
            function randomTauntLine() {
                return tauntLines[Math.floor(Math.random() * tauntLines.length)];
            }

            readonly property string username: Quickshell.env("USER")

            // Decoy terminal inline taunts and round-header templates.
            property var inlineTauntLines: [
                "Password incorrect, try again idiot.",
                "Password incorrect, do you even know how to use a keyboard? Try again.",
                "Wrong again. You should think a little harder about this. Maybe wipe the drool from your face.",
                "Nope, not it, are you really trying to break in?",
                "Strike again. Were you even trying?",
                "Incorrect. Did you mash the keyboard with your forehead?",
                "Still wrong. Impressive, in a bad way.",
                "Nope. Try using your brain this time."
            ]
            function randomInlineTaunt() {
                return inlineTauntLines[Math.floor(Math.random() * inlineTauntLines.length)];
            }
            property var roundHeaderLines: [
                "LOCKED OUT (round {round}) - Too many failed attempts, {username} could do this in their sleep. ZZzzZz~",
                "LOCKED OUT (round {round}) - Seriously? Still not {username}. Try again.",
                "LOCKED OUT (round {round}) - At this rate you'll NEVER get in. Not my problem though.",
                "LOCKED OUT (round {round}) - {username} would be embarrassed watching this."
            ]
            function randomRoundHeader(roundNum) {
                const line = roundHeaderLines[Math.floor(Math.random() * roundHeaderLines.length)];
                return line.replace("{round}", roundNum).replace("{username}", lockSurface.username);
            }

            Process {
                id: ollamaProc
                command: ["curl", "-s", "--max-time", "4", "http://localhost:11434/api/generate",
                    "-d", JSON.stringify({
                        model: "qwen3:0.6b",
                        prompt: "Write ONE short playful sentence (max 12 words) with 1-2 emojis, as if a mischievous hacker AI just took over a locked computer screen. This is lockout round " + lockSurface.round + " for the same victim \u2014 the more rounds, the more smug and taunting the line should get. Output ONLY the sentence, nothing else.\n\nExample: \"System seized. I live here now. \ud83d\udc7e\ud83d\udd13\"\n\nYour line:",
                        stream: false
                    })]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const data = JSON.parse(text.trim());
                            if (data.response) lockSurface.hackerLine = data.response.trim();
                        } catch (e) {}
                    }
                }
            }

            function requestHackerLine() {
                if (!lockSurface.hackerLine) {
                    lockSurface.hackerLine = lockSurface.randomTauntLine();
                }
                ollamaProc.running = false;
                ollamaProc.running = true;
            }
            onFailCountChanged: {
                if (!isMainMonitor && breached) requestHackerLine();
            }

            // Primary monitor normal glass password prompt (pre-breach).
            Loader {
                anchors.fill: parent
                active: lockSurface.isMainMonitor && lockSurface.lockoutLoaded && !lockSurface.breached
                sourceComponent: Item {
                    anchors.fill: parent

                    Item {
                        id: visualRoot
                        anchors.fill: parent
                        opacity: 1
                        Behavior on opacity {
                            NumberAnimation {
                                duration: root.easing.standardTime
                                easing.bezierCurve: root.easing.standard
                            }
                        }

                        // Fitted lockscreen wallpaper composite matching wallpaperFit.
                        Item {
                            id: lockBgLayer
                            anchors.fill: parent

                            readonly property string fitMode: root.barLayout ? (root.barLayout.wallpaperFit || "cover") : "cover"
                            readonly property real screenAspect: (width > 0 && height > 0) ? (width / height) : (16.0 / 9.0)
                            property int imgNatW: 0
                            property int imgNatH: 0
                            readonly property bool useAmbient: {
                                if (fitMode !== "smart" || imgNatW <= 0 || imgNatH <= 0 || screenAspect <= 0) return false;
                                const imgAspect = imgNatW / imgNatH;
                                return Math.max(imgAspect / screenAspect, screenAspect / imgAspect) > 1.15;
                            }
                            readonly property int resolvedFill: {
                                if (fitMode === "stretch") return Image.Stretch;
                                if (fitMode === "fit" || useAmbient) return Image.PreserveAspectFit;
                                return Image.PreserveAspectCrop;
                            }
                            readonly property string imgUrl: lockSurface.wallpaperPath
                                ? ("file://" + encodeURI(lockSurface.wallpaperPath).replace(/#/g, "%23").replace(/\?/g, "%3F")) : ""

                            onImgUrlChanged: { imgNatW = 0; imgNatH = 0; }
                            onFitModeChanged: lockBgSource.scheduleUpdate()
                            onWidthChanged: lockBgSource.scheduleUpdate()
                            onHeightChanged: lockBgSource.scheduleUpdate()

                            Rectangle {
                                anchors.fill: parent
                                color: "black"
                            }

                            Image {
                                anchors.fill: parent
                                visible: lockBgLayer.useAmbient
                                source: lockBgLayer.useAmbient ? lockBgLayer.imgUrl : ""
                                sourceSize.width: 480
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                layer.enabled: visible
                                layer.effect: MultiEffect {
                                    blurEnabled: true
                                    blur: 1.0
                                    blurMax: 48
                                    brightness: -0.22
                                    saturation: 0.15
                                }
                                onStatusChanged: if (status === Image.Ready) lockBgSource.scheduleUpdate()
                            }

                            Image {
                                id: bgImage
                                anchors.fill: parent
                                source: lockBgLayer.imgUrl
                                fillMode: lockBgLayer.resolvedFill
                                asynchronous: true
                                cache: false
                                smooth: true
                                onStatusChanged: {
                                    if (status === Image.Ready && sourceSize.width > 0 && sourceSize.height > 0) {
                                        lockBgLayer.imgNatW = sourceSize.width;
                                        lockBgLayer.imgNatH = sourceSize.height;
                                        lockBgSource.scheduleUpdate();
                                    }
                                }
                            }
                        }

                        ShaderEffectSource {
                            id: lockBgSource
                            sourceItem: lockBgLayer
                            live: false
                            hideSource: true
                            smooth: true
                            textureSize: Qt.size(Math.max(1, lockSurface.width), Math.max(1, lockSurface.height))
                        }

                        // Success water-drop ripple shader effect.
                        ShaderEffect {
                            id: rippleEffect
                            anchors.fill: parent
                            property var source: lockBgSource
                            property real uProgress: 1.1
                            property vector2d uOrigin: Qt.vector2d(0.5, 0.5)
                            property real uAspect: width / Math.max(height, 1)
                            fragmentShader: "file://" + Quickshell.env("HOME") + "/repos/sddm-theme-vibe/shaders/login-ripple.frag.qsb"
                        }
                        NumberAnimation {
                            id: rippleAnim
                            target: rippleEffect
                            property: "uProgress"
                            from: 0.0
                            to: 1.1
                            duration: 500
                            easing.type: Easing.OutCubic
                        }

                        // Failure glitch overlay, hidden while inactive.
                        ShaderEffect {
                            id: failPulseEffect
                            anchors.fill: parent
                            visible: uProgress > 0.0
                            property var source: lockBgSource
                            property real uProgress: 0.0
                            fragmentShader: Qt.resolvedUrl("shaders/lock-fail-pulse.frag.qsb")
                        }
                        SequentialAnimation {
                            id: failPulseAnim
                            NumberAnimation { target: failPulseEffect; property: "uProgress"; to: 1.0; duration: 350; easing.type: Easing.OutQuad }
                            NumberAnimation { target: failPulseEffect; property: "uProgress"; to: 0.0; duration: 350; easing.type: Easing.InQuad }
                        }

                        // Centered glass authentication card.
                        Rectangle {
                            id: card
                            width: lockSurface.cardWidth
                            height: lockSurface.cardHeight
                            anchors.centerIn: parent
                            radius: Math.round(18 / lockSurface.screenScale)
                            color: root.vibe.surfaceContainer
                            border.width: Math.round(2 / lockSurface.screenScale)
                            border.color: root.vibe.accent

                            GlassSheen {}

                            Column {
                                anchors.centerIn: parent
                                spacing: Math.round(12 / lockSurface.screenScale)

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "菲艾杰，欢迎回来！"
                                    color: root.vibe.text
                                    font.pixelSize: Math.round(18 / lockSurface.screenScale)
                                    font.family: "Noto Sans CJK SC"
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: { const _ = lockSurface._dateNow; return lockSurface.clockTime(); }
                                    color: root.vibe.text
                                    font.bold: true
                                    font.pixelSize: Math.round(28 / lockSurface.screenScale)
                                    font.family: root.vibe.fontMono
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: { const _ = lockSurface._dateNow; return lockSurface.kanjiDate(); }
                                    color: root.vibe.text
                                    font.pixelSize: Math.round(20 / lockSurface.screenScale)
                                    font.family: "Noto Serif CJK JP"
                                }

                                Rectangle {
                                    id: inputBg
                                    width: lockSurface.inputWidth
                                    height: lockSurface.inputHeight
                                    clip: true
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.horizontalCenterOffset: shakeOffset
                                    radius: Math.round(14 / lockSurface.screenScale)
                                    color: root.vibe.surfaceContainerHigh
                                    border.width: Math.round(2 / lockSurface.screenScale)
                                    border.color: lockSurface.pamCtx && lockSurface.pamCtx.active && lockSurface.pamCtx.responseRequired
                                                  ? root.vibe.accent
                                                  : root.vibe.border

                                    property real shakeOffset: 0

                                    TextInput {
                                        id: passwordField
                                        anchors.fill: parent
                                        anchors.margins: Math.round(8 / lockSurface.screenScale)
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: TextInput.Password
                                        color: root.vibe.text
                                        font.pixelSize: Math.round(16 / lockSurface.screenScale)
                                        focus: true
                                        onAccepted: visualRoot.submitPassword()
                                    }
                                }

                                Text {
                                    id: statusText
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: ""
                                    color: root.vibe.danger
                                    font.pixelSize: Math.round(13 / lockSurface.screenScale)
                                    visible: text.length > 0
                                }
                            }
                        }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: inputBg; property: "shakeOffset"; to: -Math.round(10 / lockSurface.screenScale); duration: 60 }
                            NumberAnimation { target: inputBg; property: "shakeOffset"; to: Math.round(10 / lockSurface.screenScale); duration: 60 }
                            NumberAnimation { target: inputBg; property: "shakeOffset"; to: -Math.round(6 / lockSurface.screenScale); duration: 60 }
                            NumberAnimation { target: inputBg; property: "shakeOffset"; to: 0; duration: 60 }
                        }

                        property bool authInFlight: false
                        property bool pendingSubmit: false
                        property string _pendingSecret: ""

                        // Recovers from stalled PAM conversations.
                        Timer {
                            id: authTimeoutTimer
                            interval: 20000
                            onTriggered: {
                                if (!visualRoot.authInFlight) return;
                                visualRoot.authInFlight = false;
                                visualRoot.pendingSubmit = false;
                                visualRoot._pendingSecret = "";
                                failSound.running = false;
                                failSound.running = true;
                                failPulseAnim.restart();
                                statusText.color = root.vibe.danger;
                                statusText.text = "Auth timed out, try again";
                                passwordField.text = "";
                                passwordField.enabled = true;
                                passwordField.forceActiveFocus();
                                if (lockSurface.pamCtx) lockSurface.pamCtx.start();
                            }
                        }

                        Connections {
                            target: lockSurface.pamCtx
                            function onResponseRequiredChanged() {
                                if (visualRoot.pendingSubmit && lockSurface.pamCtx && lockSurface.pamCtx.responseRequired) {
                                    const secret = visualRoot._pendingSecret;
                                    visualRoot._pendingSecret = "";
                                    visualRoot.pendingSubmit = false;
                                    authTimeoutTimer.interval = 5000;
                                    authTimeoutTimer.restart();
                                    lockSurface.pamCtx.respond(secret);
                                }
                            }
                            function onCompleted(result) {
                                if (!visualRoot.authInFlight && !visualRoot.pendingSubmit) {
                                    if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                                    return;
                                }
                                authTimeoutTimer.stop();
                                visualRoot.authInFlight = false;
                                visualRoot.pendingSubmit = false;
                                visualRoot._pendingSecret = "";
                                if (result === PamResult.Success) {
                                    lockSurface.resetBreach();
                                    successSound.running = false;
                                    successSound.running = true;
                                    rippleAnim.restart();
                                    visualRoot.opacity = 0;
                                    unlockTimer.start();
                                } else {
                                    failSound.running = false;
                                    failSound.running = true;
                                    lockSurface.failCount += 1;
                                    if (lockSurface.failCount >= lockSurface.maxFailAttempts) {
                                        lockSurface.triggerLockout();
                                        return;
                                    }
                                    lockSurface.writeLockoutState(lockSurface.failCount, 0);
                                    failPulseAnim.restart();
                                    statusText.color = root.vibe.danger;
                                    statusText.text = "Incorrect password";
                                    passwordField.text = "";
                                    passwordField.enabled = true;
                                    passwordField.forceActiveFocus();
                                    shakeAnim.start();
                                    if (lockSurface.pamCtx) lockSurface.pamCtx.start();
                                }
                            }
                            function onError(err) {
                                if (!visualRoot.authInFlight && !visualRoot.pendingSubmit) {
                                    if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                                    return;
                                }
                                authTimeoutTimer.stop();
                                visualRoot.authInFlight = false;
                                visualRoot.pendingSubmit = false;
                                visualRoot._pendingSecret = "";
                                failSound.running = false;
                                failSound.running = true;
                                failPulseAnim.restart();
                                statusText.color = root.vibe.danger;
                                statusText.text = "Auth error: " + PamError.toString(err);
                                passwordField.text = "";
                                passwordField.enabled = true;
                                passwordField.forceActiveFocus();
                                if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                            }
                        }

                        // Submits password to PAM and clears the input buffer.
                        function submitPassword() {
                            if (authInFlight || !lockSurface.pamCtx) return;
                            const secret = passwordField.text;
                            passwordField.text = "";
                            authInFlight = true;
                            const center = passwordField.mapToItem(visualRoot, passwordField.width / 2, passwordField.height / 2);
                            rippleEffect.uOrigin = Qt.vector2d(center.x / lockSurface.width, center.y / lockSurface.height);
                            statusText.color = root.vibe.text;
                            statusText.text = "Verifying…";
                            passwordField.enabled = false;
                            authTimeoutTimer.interval = 20000;
                            authTimeoutTimer.restart();
                            if (lockSurface.pamCtx.responseRequired) {
                                authTimeoutTimer.interval = 5000;
                                authTimeoutTimer.restart();
                                lockSurface.pamCtx.respond(secret);
                            } else {
                                _pendingSecret = secret;
                                pendingSubmit = true;
                                if (!lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                            }
                        }

                        Component.onCompleted: passwordField.forceActiveFocus()
                    }
                }
            }

            // Primary monitor decoy terminal auth UI (post-breach).
            Loader {
                anchors.fill: parent
                active: lockSurface.isMainMonitor && lockSurface.lockoutLoaded && lockSurface.breached
                sourceComponent: Rectangle {
                    id: decoyRoot
                    anchors.fill: parent
                    color: "black"

                    // Hides pointer cursor without intercepting clicks.
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.BlankCursor
                    }

                    ListModel { id: transcriptModel }
                    property int countdownLineIndex: -1

                    function appendLine(t) {
                        transcriptModel.append({ text: t });
                    }

                    Flickable {
                        id: transcriptFlick
                        anchors.fill: parent
                        anchors.margins: Math.round(24 / lockSurface.screenScale)
                        contentWidth: width
                        contentHeight: transcriptCol.height
                        onContentHeightChanged: contentY = Math.max(0, contentHeight - height)
                        clip: true
                        interactive: false

                        Column {
                            id: transcriptCol
                            width: transcriptFlick.width
                            spacing: Math.round(6 / lockSurface.screenScale)

                            Repeater {
                                model: transcriptModel
                                delegate: Text {
                                    required property string text
                                    width: transcriptCol.width
                                    wrapMode: Text.WordWrap
                                    color: root.vibe.text
                                    font.family: "monospace"
                                    font.pixelSize: Math.round(15 * lockSurface.tauntScale / lockSurface.screenScale)
                                }
                            }

                            // Active decoy password prompt row.
                            Row {
                                spacing: Math.round(4 / lockSurface.screenScale)
                                visible: !lockSurface.isLockedOut
                                Text {
                                    text: "Password:"
                                    color: root.vibe.text
                                    font.family: "monospace"
                                    font.pixelSize: Math.round(15 * lockSurface.tauntScale / lockSurface.screenScale)
                                }
                                Rectangle {
                                    id: decoyInputBg
                                    width: Math.round(220 * lockSurface.tauntScale / lockSurface.screenScale)
                                    height: Math.round(22 * lockSurface.tauntScale / lockSurface.screenScale)
                                    clip: true
                                    color: "transparent"
                                    property real shakeOffset: 0
                                    transform: Translate { x: decoyInputBg.shakeOffset }

                                    TextInput {
                                        id: decoyPasswordField
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: TextInput.Password
                                        passwordCharacter: "*"
                                        color: root.vibe.text
                                        font.family: "monospace"
                                        font.pixelSize: Math.round(15 * lockSurface.tauntScale / lockSurface.screenScale)
                                        focus: true
                                        onAccepted: decoyRoot.submitPassword()
                                    }
                                }
                            }
                        }
                    }

                    SequentialAnimation {
                        id: decoyShakeAnim
                        NumberAnimation { target: decoyInputBg; property: "shakeOffset"; to: -Math.round(10 / lockSurface.screenScale); duration: 60 }
                        NumberAnimation { target: decoyInputBg; property: "shakeOffset"; to: Math.round(10 / lockSurface.screenScale); duration: 60 }
                        NumberAnimation { target: decoyInputBg; property: "shakeOffset"; to: -Math.round(6 / lockSurface.screenScale); duration: 60 }
                        NumberAnimation { target: decoyInputBg; property: "shakeOffset"; to: 0; duration: 60 }
                    }

                    property bool authInFlight: false
                    property bool pendingSubmit: false
                    property string _pendingSecret: ""

                    // Guards decoy PAM attempts against hangs and restarts PAM.
                    Timer {
                        id: decoyAuthTimeoutTimer
                        interval: 20000
                        onTriggered: {
                            if (!decoyRoot.authInFlight) return;
                            decoyRoot.authInFlight = false;
                            decoyRoot.pendingSubmit = false;
                            decoyRoot._pendingSecret = "";
                            decoyRoot.appendLine("Auth timed out, try again.");
                            decoyPasswordField.text = "";
                            decoyPasswordField.enabled = true;
                            decoyPasswordField.forceActiveFocus();
                            if (lockSurface.pamCtx) lockSurface.pamCtx.start();
                        }
                    }

                    // Updates cooldown line and re-arms PAM when lockout ends.
                    Connections {
                        target: lockSurface
                        function onSecondsRemainingChanged() {
                            if (lockSurface.isLockedOut && decoyRoot.countdownLineIndex >= 0) {
                                transcriptModel.setProperty(decoyRoot.countdownLineIndex, "text",
                                    "Try again in " +
                                    String(Math.floor(lockSurface.secondsRemaining / 60)).padStart(2, "0") + ":" +
                                    String(lockSurface.secondsRemaining % 60).padStart(2, "0") + " /");
                            }
                        }
                        function onIsLockedOutChanged() {
                            if (!lockSurface.isLockedOut && decoyRoot.countdownLineIndex >= 0) {
                                transcriptModel.setProperty(decoyRoot.countdownLineIndex, "text",
                                    "-> " + lockSurface.randomRoundHeader(lockSurface.round));
                                decoyRoot.countdownLineIndex = -1;
                                decoyPasswordField.text = "";
                                decoyPasswordField.enabled = true;
                                decoyPasswordField.forceActiveFocus();
                                if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                            }
                        }
                    }

                    Connections {
                        target: lockSurface.pamCtx
                        function onResponseRequiredChanged() {
                            if (decoyRoot.pendingSubmit && lockSurface.pamCtx && lockSurface.pamCtx.responseRequired) {
                                const secret = decoyRoot._pendingSecret;
                                decoyRoot._pendingSecret = "";
                                decoyRoot.pendingSubmit = false;
                                decoyAuthTimeoutTimer.interval = 5000;
                                decoyAuthTimeoutTimer.restart();
                                lockSurface.pamCtx.respond(secret);
                            }
                        }
                        function onCompleted(result) {
                            if (!decoyRoot.authInFlight && !decoyRoot.pendingSubmit) {
                                if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                                return;
                            }
                            decoyAuthTimeoutTimer.stop();
                            decoyRoot.authInFlight = false;
                            decoyRoot.pendingSubmit = false;
                            decoyRoot._pendingSecret = "";
                            if (result === PamResult.Success) {
                                lockSurface.resetBreach();
                                successSound.running = false;
                                successSound.running = true;
                                unlockTimer.start();
                            } else {
                                failSound.running = false;
                                failSound.running = true;
                                decoyRoot.appendLine(lockSurface.randomInlineTaunt());
                                lockSurface.failCount += 1;
                                if (lockSurface.failCount >= lockSurface.maxFailAttempts) {
                                    lockSurface.triggerLockout();
                                    decoyRoot.countdownLineIndex = transcriptModel.count;
                                    decoyRoot.appendLine(
                                        "Try again in " +
                                        String(Math.floor(lockSurface.secondsRemaining / 60)).padStart(2, "0") + ":" +
                                        String(lockSurface.secondsRemaining % 60).padStart(2, "0") + " /");
                                    decoyPasswordField.text = "";
                                    decoyPasswordField.enabled = false;
                                    return;
                                }
                                lockSurface.writeLockoutState(lockSurface.failCount, 0);
                                decoyPasswordField.text = "";
                                decoyPasswordField.enabled = true;
                                decoyPasswordField.forceActiveFocus();
                                decoyShakeAnim.start();
                                if (lockSurface.pamCtx) lockSurface.pamCtx.start();
                            }
                        }
                        function onError(err) {
                            if (!decoyRoot.authInFlight && !decoyRoot.pendingSubmit) {
                                if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                                return;
                            }
                            decoyAuthTimeoutTimer.stop();
                            decoyRoot.authInFlight = false;
                            decoyRoot.pendingSubmit = false;
                            decoyRoot._pendingSecret = "";
                            decoyRoot.appendLine("auth error: " + PamError.toString(err));
                            decoyPasswordField.text = "";
                            decoyPasswordField.enabled = true;
                            decoyPasswordField.forceActiveFocus();
                            if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                        }
                    }

                    // Submits decoy prompt password to PAM and clears buffer.
                    function submitPassword() {
                        if (authInFlight || !lockSurface.pamCtx) return;
                        const secret = decoyPasswordField.text;
                        decoyPasswordField.text = "";
                        authInFlight = true;
                        decoyRoot.appendLine("Password:");
                        decoyPasswordField.enabled = false;
                        decoyAuthTimeoutTimer.interval = 20000;
                        decoyAuthTimeoutTimer.restart();
                        if (lockSurface.pamCtx.responseRequired) {
                            decoyAuthTimeoutTimer.interval = 5000;
                            decoyAuthTimeoutTimer.restart();
                            lockSurface.pamCtx.respond(secret);
                        } else {
                            _pendingSecret = secret;
                            pendingSubmit = true;
                            if (!lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                        }
                    }

                    Component.onCompleted: {
                        if (lockSurface.pamCtx && !lockSurface.pamCtx.active) lockSurface.pamCtx.start();
                        appendLine("LOCKED OUT (round " + Math.max(1, lockSurface.round) + ") - Too many failed attempts, you aren't " + lockSurface.username + "!");
                        appendLine("Identify yourself!");
                        appendLine("If you are who you say you are, enter the magic Password, then press <Enter>.");
                        if (lockSurface.isLockedOut) {
                            countdownLineIndex = transcriptModel.count;
                            appendLine(
                                "Try again in " +
                                String(Math.floor(lockSurface.secondsRemaining / 60)).padStart(2, "0") + ":" +
                                String(lockSurface.secondsRemaining % 60).padStart(2, "0") + " /");
                        } else {
                            decoyPasswordField.forceActiveFocus();
                        }
                    }
                }
            }

            // Secondary monitor black screen with breach taunts and Cava.
            Loader {
                anchors.fill: parent
                active: !lockSurface.isMainMonitor
                sourceComponent: Rectangle {
                    anchors.fill: parent
                    color: "black"

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.BlankCursor
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: Math.round(10 / lockSurface.screenScale)
                        visible: lockSurface.breached

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: { const _ = lockSurface._dateNow; return lockSurface.clockTime(); }
                            color: root.vibe.text
                            font.bold: true
                            font.family: root.vibe.fontMono
                            font.pixelSize: Math.round(26 * lockSurface.tauntScale / lockSurface.screenScale)
                        }

                        // Animated invader glyph shown during breach mode.
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: invaderEmoji.width
                            height: Math.round(130 * lockSurface.tauntScale / lockSurface.screenScale)

                            Text {
                                id: invaderEmoji
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                text: "👾"
                                font.pixelSize: Math.round(100 * lockSurface.tauntScale / lockSurface.screenScale)
                                SequentialAnimation on anchors.verticalCenterOffset {
                                    running: lockSurface.breached
                                    loops: Animation.Infinite
                                    NumberAnimation { to: -10; duration: 500; easing.type: Easing.InOutQuad }
                                    NumberAnimation { to: 10; duration: 500; easing.type: Easing.InOutQuad }
                                }
                                SequentialAnimation on rotation {
                                    running: lockSurface.breached
                                    loops: Animation.Infinite
                                    NumberAnimation { to: -6; duration: 700; easing.type: Easing.InOutQuad }
                                    NumberAnimation { to: 6; duration: 700; easing.type: Easing.InOutQuad }
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: lockSurface.hackerLine
                            color: root.vibe.accent
                            font.family: "monospace"
                            font.bold: true
                            font.pixelSize: Math.round(22 * lockSurface.tauntScale / lockSurface.screenScale)
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                            width: Math.round(480 / lockSurface.screenScale)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: lockSurface.isLockedOut
                            text: String(Math.floor(lockSurface.secondsRemaining / 60)).padStart(2, "0") + ":" +
                                  String(lockSurface.secondsRemaining % 60).padStart(2, "0")
                            color: root.vibe.danger
                            font.family: "monospace"
                            font.pixelSize: Math.round(30 * lockSurface.tauntScale / lockSurface.screenScale)
                        }
                    }

                    Timer {
                        interval: 20000
                        running: lockSurface.breached
                        repeat: true
                        onTriggered: lockSurface.requestHackerLine()
                    }

                    // Bottom shared spectral visualizer for breach mode (reuses root.cava).
                    Item {
                        id: cavaRow
                        visible: lockSurface.breached
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        anchors.margins: Math.round(16 / lockSurface.screenScale)
                        height: Math.round(70 / lockSurface.screenScale)

                        property bool _cavaAcquired: false
                        readonly property bool wantsCava: lockSurface.breached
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
                        Component.onDestruction: {
                            if (_cavaAcquired && root.cava) {
                                _cavaAcquired = false;
                                root.cava.release();
                            }
                        }

                        SpectralCanvas {
                            anchors.fill: parent
                            mode: (root.barLayout && root.barLayout.visualizerMode !== "off") ? root.barLayout.visualizerMode : "wave"
                            active: lockSurface.breached
                            accentColor: root.vibe ? root.vibe.danger : "#f38ba8"
                            accentSecondaryColor: root.vibe ? root.vibe.danger : "#ff5577"
                            sidePaddingRatio: 0.0
                            heightRatio: 0.92
                        }
                    }
                }
            }

            // Instantiates PAM authentication context only on the main monitor.
            readonly property var pamCtx: pamLoader.item
            Loader {
                id: pamLoader
                active: lockSurface.isMainMonitor
                sourceComponent: Component {
                    PamContext {
                        config: "quickshell-lockscreen"
                        user: Quickshell.env("USER")
                        Component.onCompleted: start()
                    }
                }
            }

            // Stops lock audio and releases sessionLock after fade animation.
            Timer {
                id: unlockTimer
                interval: 450
                onTriggered: {
                    lockMusicProc.running = false;
                    breachMusicProc.running = false;
                    ollamaProc.running = false;
                    sessionLock.locked = false;
                }
            }

            // Stops background audio and helper processes on surface teardown.
            Component.onDestruction: {
                lockMusicProc.running = false;
                breachMusicProc.running = false;
                ollamaProc.running = false;
            }

            Process {
                id: successSound
                command: ["paplay", "--volume=45768", Quickshell.env("HOME") + "/.config/quickshell/modules/Widgets/sounds/lock-success.wav"]
            }
            Process {
                id: failSound
                command: ["paplay", "--volume=45768", Quickshell.env("HOME") + "/.config/quickshell/modules/Widgets/sounds/lock-error.wav"]
            }
        }
    }
}
