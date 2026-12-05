import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel theme picker supporting both Vibe Engine and Matugen (Material 3) with Vibe suppression.
ColumnLayout {
    id: themeRoot
    property var panel: null
    property real screenScale: 1.0
    property real availableHeight: 0
    spacing: Math.round(10 / screenScale)

    readonly property bool isMatugen: themeRoot.panel
        ? themeRoot.panel.draftMatugenEnabled
        : (root.vibe ? root.vibe.matugenActive : false)

    readonly property var weatherOptions: ["clear", "fog", "overcast", "rain", "snow", "storm"]
    readonly property var timeOptions: ["dawn", "morning", "afternoon", "evening", "dusk", "night"]
    readonly property var allVibes: {
        const list = [];
        for (let w = 0; w < weatherOptions.length; w++)
            for (let t = 0; t < timeOptions.length; t++)
                list.push(weatherOptions[w] + "-" + timeOptions[t]);
        return list;
    }

    readonly property var matugenSchemes: [
        { id: "scheme-tonal-spot", label: "Tonal Spot" },
        { id: "scheme-expressive", label: "Expressive" },
        { id: "scheme-fidelity",   label: "Fidelity" },
        { id: "scheme-vibrant",    label: "Vibrant" },
        { id: "scheme-content",    label: "Content" },
        { id: "scheme-monochrome", label: "Monochrome" }
    ]

    readonly property string vibeManagerBin: Quickshell.env("HOME") + "/.config/hypr/scripts/vibe-manager"
    property var _queuedVibeCmd: null

    function _runVibeManager(vibeName) {
        if (!vibeName) return;
        const cmd = [themeRoot.vibeManagerBin, vibeName];
        if (vibeManagerRun.running) {
            themeRoot._queuedVibeCmd = cmd;
        } else {
            vibeManagerRun.command = cmd;
            vibeManagerRun.running = true;
        }
    }

    function previewVibe(name) {
        if (!name || !themeRoot.panel) return;
        themeRoot.panel.draftMatugenEnabled = false;
        themeRoot.panel.stageVibe(name, false);
        themeRoot._runVibeManager(name);
    }

    function selectAuto() {
        if (!themeRoot.panel) return;
        themeRoot.panel.draftMatugenEnabled = false;
        themeRoot.panel.stageVibe("", true);
    }

    function revertTo(vibeName) {
        if (vibeName) themeRoot._runVibeManager(vibeName);
    }

    Process {
        id: vibeManagerRun
        onExited: {
            if (themeRoot._queuedVibeCmd) {
                command = themeRoot._queuedVibeCmd;
                themeRoot._queuedVibeCmd = null;
                running = true;
            }
        }
    }

    // Loads Matugen theme presets from ~/.config/quickshell/presets.json.
    property var matugenPresets: ({})
    readonly property var matugenPresetNames: {
        const all = matugenPresets || {};
        return Object.keys(all).filter(k => all[k] && all[k].matugenEnabled).sort();
    }

    FileView {
        id: themePresetsFile
        path: Quickshell.env("HOME") + "/.config/quickshell/presets.json"
        watchChanges: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (themePresetsFile.text() || "").trim();
            if (!raw) { themeRoot.matugenPresets = ({}); return; }
            try {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object") themeRoot.matugenPresets = parsed;
            } catch (e) {}
        }
    }

    Process { id: themePresetProc; command: [] }

    // presets.json stores wallpaper paths as ~/-relative so the file is
    // portable across machines/usernames; expand back to an absolute path
    // here since the matugen-theme binary and FileView both need one.
    function _expandHome(p) {
        return (p && p.indexOf("~/") === 0) ? Quickshell.env("HOME") + p.slice(1) : p;
    }

    // Applies a curated Matugen preset's wallpapers, fit mode, and palette.
    function applyMatugenPreset(name) {
        const p = matugenPresets && matugenPresets[name];
        if (!p) return;
        if (p.wallpaperFit && root.barLayout) root.barLayout.setWallpaperFit(p.wallpaperFit);
        if (themeRoot.panel) {
            themeRoot.panel.draftMatugenEnabled = true;
            themeRoot.panel._origMatugenEnabled = true;
            if (p.matugenScheme) {
                themeRoot.panel.draftMatugenScheme = p.matugenScheme;
                themeRoot.panel._origMatugenScheme = p.matugenScheme;
            }
            if (p.matugenMode) {
                themeRoot.panel.draftMatugenMode = p.matugenMode;
                themeRoot.panel._origMatugenMode = p.matugenMode;
            }
            if (p.wallpaperFit) {
                themeRoot.panel.draftWallpaperFit = p.wallpaperFit;
                themeRoot.panel._origWallpaperFit = p.wallpaperFit;
            }
            themeRoot.panel.draftMatugenWallpaper = _expandHome(p.matugenWallpaper) || "";
            themeRoot.panel._origMatugenWallpaper = _expandHome(p.matugenWallpaper) || "";
        }
        const bin = Quickshell.env("HOME") + "/.local/bin/matugen-theme";
        const hasWsMap = p.workspaceWallpapers && typeof p.workspaceWallpapers === "object"
            && Object.keys(p.workspaceWallpapers).length > 0;
        const wsAbs = {};
        if (hasWsMap) {
            for (const k in p.workspaceWallpapers) wsAbs[k] = _expandHome(p.workspaceWallpapers[k]);
        }
        const wsJson = hasWsMap ? JSON.stringify(wsAbs) : "";
        const scheme = p.matugenScheme || "scheme-tonal-spot";
        const mode = p.matugenMode || "dark";
        const wpArg = _expandHome(p.matugenWallpaper) || "";
        themePresetProc.running = false;
        themePresetProc.command = [
            "bash", "-c",
            "if [ -n \"$1\" ]; then " +
            "  tmp=\"$HOME/.cache/vibe_state.json.tmp.$$\"; " +
            "  if jq --argjson wps \"$1\" '.wallpapers = $wps' \"$HOME/.cache/vibe_state.json\" > \"$tmp\"; then " +
            "    mv \"$tmp\" \"$HOME/.cache/vibe_state.json\"; else rm -f \"$tmp\"; fi; " +
            "fi; " +
            "if [ -n \"$4\" ]; then exec \"$2\" apply \"$4\" --scheme \"$3\" --mode \"$5\"; " +
            "else exec \"$2\" apply --scheme \"$3\" --mode \"$5\"; fi",
            "_", wsJson, bin, scheme, wpArg, mode
        ];
        themePresetProc.running = true;
    }

    // Native file picker for Matugen source background (supports Image, GIF, and MP4/WebM).
    Process {
        id: matugenFilePicker
        command: [
            "zenity", "--file-selection",
            "--title=Choose Matugen Wallpaper (Image / GIF / MP4)",
            "--filename=" + Quickshell.env("HOME") + "/Pictures/",
            "--file-filter=Wallpapers (Image, GIF, Video) | *.png *.jpg *.jpeg *.webp *.gif *.mp4 *.webm *.mkv *.mov"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chosen = text.trim();
                if (chosen !== "" && themeRoot.panel) {
                    themeRoot.panel.draftMatugenWallpaper = chosen;
                    themeRoot.panel.draftWallpaper = chosen;
                    themeRoot.panel.draftMatugenEnabled = true;
                }
            }
        }
    }

    // Theme Engine Segmented Switch: Vibe Engine | Matugen (Material 3)
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(34 / themeRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(9 / themeRoot.screenScale)
        color: Qt.rgba(0, 0, 0, 0.25)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        Rectangle {
            y: Math.round(3 / themeRoot.screenScale)
            height: parent.height - Math.round(6 / themeRoot.screenScale)
            width: (parent.width - Math.round(6 / themeRoot.screenScale)) / 2
            x: Math.round(3 / themeRoot.screenScale) + (themeRoot.isMatugen ? width : 0)
            radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
            color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28)
            border.width: 1
            border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }

        Row {
            anchors.fill: parent
            anchors.margins: Math.round(3 / themeRoot.screenScale)

            Item {
                width: parent.width / 2; height: parent.height
                Text {
                    anchors.centerIn: parent
                    text: "Vibe Engine"
                    font.pixelSize: Math.round(11 / themeRoot.screenScale)
                    font.bold: !themeRoot.isMatugen
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: !themeRoot.isMatugen ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (themeRoot.panel) themeRoot.panel.draftMatugenEnabled = false }
            }

            Item {
                width: parent.width / 2; height: parent.height
                Text {
                    anchors.centerIn: parent
                    text: "Matugen (Material)"
                    font.pixelSize: Math.round(11 / themeRoot.screenScale)
                    font.bold: themeRoot.isMatugen
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: themeRoot.isMatugen ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (themeRoot.panel) themeRoot.panel.draftMatugenEnabled = true }
            }
        }
    }

    // ── Matugen (Material 3) Mode Panel ────────────────────────────────────
    Rectangle {
        visible: themeRoot.isMatugen
        Layout.fillWidth: true
        implicitHeight: matCol.implicitHeight + Math.round(24 / themeRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(11 / themeRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: matCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(12 / themeRoot.screenScale) }
            spacing: Math.round(10 / themeRoot.screenScale)

            Text {
                text: "MATERIAL 3 (MATUGEN)"
                font.pixelSize: Math.round(10 / themeRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            // Scheme picker chips
            ColumnLayout {
                Layout.fillWidth: true; spacing: Math.round(5 / themeRoot.screenScale)
                Text {
                    text: "Palette Scheme"
                    font.pixelSize: Math.round(10 / themeRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / themeRoot.screenScale)
                    Repeater {
                        model: themeRoot.matugenSchemes
                        delegate: Rectangle {
                            id: scChip
                            required property var modelData
                            readonly property bool sel: (themeRoot.panel ? themeRoot.panel.draftMatugenScheme : "scheme-tonal-spot") === modelData.id
                            height: Math.round(26 / themeRoot.screenScale)
                            width: scTxt.implicitWidth + Math.round(16 / themeRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
                            color: sel
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                                : (scHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05))
                            border.width: 1
                            border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: scTxt; anchors.centerIn: parent; text: scChip.modelData.label
                                font.pixelSize: Math.round(10 / themeRoot.screenScale); font.bold: scChip.sel
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: scChip.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            HoverHandler { id: scHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: if (themeRoot.panel) themeRoot.panel.draftMatugenScheme = scChip.modelData.id }
                        }
                    }
                }
            }

            // Dark / Light tone row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / themeRoot.screenScale)
                Text {
                    Layout.fillWidth: true
                    text: "Tone"
                    font.pixelSize: Math.round(11 / themeRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }
                Repeater {
                    model: [{ id: "dark", label: "Dark" }, { id: "light", label: "Light" }]
                    delegate: Rectangle {
                        id: modeChip
                        required property var modelData
                        readonly property bool sel: (themeRoot.panel ? themeRoot.panel.draftMatugenMode : "dark") === modelData.id
                        Layout.preferredWidth: Math.round(64 / themeRoot.screenScale)
                        Layout.preferredHeight: Math.round(26 / themeRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
                        color: sel
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                            : (mHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05))
                        border.width: 1
                        border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            anchors.centerIn: parent; text: modeChip.modelData.label
                            font.pixelSize: Math.round(10 / themeRoot.screenScale); font.bold: modeChip.sel
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: modeChip.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { id: mHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (themeRoot.panel) themeRoot.panel.draftMatugenMode = modeChip.modelData.id }
                    }
                }
            }

            // Source wallpaper picker (Image, GIF, or MP4)
            ColumnLayout {
                Layout.fillWidth: true; spacing: Math.round(6 / themeRoot.screenScale)
                Text {
                    text: "Source Background (Image, GIF, or MP4)"
                    font.pixelSize: Math.round(10 / themeRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: Math.round(6 / themeRoot.screenScale)
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: Math.round(30 / themeRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
                        color: Qt.rgba(0, 0, 0, 0.25); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideMiddle
                            text: {
                                const wp = themeRoot.panel ? themeRoot.panel.draftMatugenWallpaper : "";
                                if (wp) return wp.split("/").pop();
                                return "Active wallpaper (auto)";
                            }
                            font.pixelSize: Math.round(10 / themeRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                    }
                    Rectangle {
                        Layout.preferredHeight: Math.round(30 / themeRoot.screenScale)
                        implicitWidth: brwRow.implicitWidth + Math.round(16 / themeRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
                        color: brwHov.hovered
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.34) : Qt.rgba(0.55, 0.65, 1.0, 0.34))
                            : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.20) : Qt.rgba(0.55, 0.65, 1.0, 0.20))
                        border.width: 1; border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        RowLayout {
                            id: brwRow; anchors.centerIn: parent; spacing: Math.round(5 / themeRoot.screenScale)
                            Icon { icon: "folder_open"; font.pixelSize: Math.round(13 / themeRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                            Text { text: "Browse…"; font.pixelSize: Math.round(10 / themeRoot.screenScale); font.bold: true; font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"; color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                        }
                        HoverHandler { id: brwHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { matugenFilePicker.running = false; matugenFilePicker.running = true; } }
                    }
                }
            }

            // Curated & saved Matugen wallpaper theme presets.
            ColumnLayout {
                visible: themeRoot.matugenPresetNames.length > 0
                Layout.fillWidth: true
                spacing: Math.round(5 / themeRoot.screenScale)
                Text {
                    text: "Curated Themes (Instant Switch)"
                    font.pixelSize: Math.round(10 / themeRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / themeRoot.screenScale)
                    Repeater {
                        model: themeRoot.matugenPresetNames
                        delegate: Rectangle {
                            id: mtChip
                            required property string modelData
                            readonly property var pData: themeRoot.matugenPresets[modelData]
                            height: Math.round(26 / themeRoot.screenScale)
                            width: mtChipRow.implicitWidth + Math.round(16 / themeRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
                            color: mtHov.hovered
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                                : Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: mtHov.hovered ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.10)
                            RowLayout {
                                id: mtChipRow
                                anchors.centerIn: parent
                                spacing: Math.round(5 / themeRoot.screenScale)
                                Rectangle {
                                    visible: !!(mtChip.pData && mtChip.pData.previewAccent)
                                    width: Math.round(8 / themeRoot.screenScale)
                                    height: width
                                    radius: width / 2
                                    color: (mtChip.pData && mtChip.pData.previewAccent) ? mtChip.pData.previewAccent : "transparent"
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.25)
                                }
                                Text {
                                    text: mtChip.modelData
                                    font.pixelSize: Math.round(10 / themeRoot.screenScale)
                                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                                }
                            }
                            HoverHandler { id: mtHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: themeRoot.applyMatugenPreset(mtChip.modelData) }
                        }
                    }
                }
            }

            // Active Material swatch preview (shown when Matugen colors exist)
            RowLayout {
                visible: root.vibe && root.vibe.matugenColors && Object.keys(root.vibe.matugenColors).length > 0
                Layout.fillWidth: true
                spacing: Math.round(6 / themeRoot.screenScale)
                Repeater {
                    model: ["background", "surface", "accent", "secondary", "time_accent"]
                    delegate: Rectangle {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(18 / themeRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(5 / themeRoot.screenScale)
                        color: (root.vibe && root.vibe.matugenColors && root.vibe.matugenColors[modelData])
                            ? root.vibe.matugenColors[modelData] : "transparent"
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                    }
                }
            }

            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: "On Accept, Matugen generates Material 3 colors from your background and pauses the Vibe engine until you switch back."
                font.pixelSize: Math.round(10 / themeRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }
        }
    }

    // ── Vibe Engine Mode Panel ─────────────────────────────────────────────
    ColumnLayout {
        visible: !themeRoot.isMatugen
        Layout.fillWidth: true
        spacing: Math.round(8 / themeRoot.screenScale)

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "VIBE THEME"
                font.pixelSize: Math.round(10 / themeRoot.screenScale)
                font.bold: true
                font.letterSpacing: 1.5
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
            Text {
                text: {
                    if (!themeRoot.panel) return "";
                    if (themeRoot.panel.draftVibeAuto) return "Auto (pending Accept)";
                    if (themeRoot.panel.draftVibeName) return themeRoot.panel.draftVibeName;
                    return (root.vibe ? root.vibe.state : "");
                }
                font.pixelSize: Math.round(10 / themeRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }
        }

        // Scrollable list of Auto mode plus all weather-time vibe combinations filling down to footer.
        ListView {
            Layout.fillWidth: true
            implicitHeight: Math.max(
                Math.round(258 / themeRoot.screenScale),
                themeRoot.availableHeight - Math.round(68 / themeRoot.screenScale)
            )
            clip: true
            spacing: Math.round(3 / themeRoot.screenScale)
            boundsBehavior: Flickable.StopAtBounds
            model: ["Auto"].concat(themeRoot.allVibes)
            delegate: Rectangle {
                id: vibeRow
                required property string modelData
                readonly property bool selected: {
                    if (!themeRoot.panel) return false;
                    if (modelData === "Auto") return themeRoot.panel.draftVibeAuto;
                    const activeName = themeRoot.panel.draftVibeName || (root.vibe ? root.vibe.state : "");
                    return !themeRoot.panel.draftVibeAuto && activeName === modelData;
                }

                width: ListView.view ? ListView.view.width : 0
                height: Math.round(28 / themeRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(7 / themeRoot.screenScale)
                color: selected
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.25) : Qt.rgba(0.55, 0.65, 1.0, 0.25))
                    : (rowHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent")
                border.width: selected ? 1 : 0
                border.color: root.vibe ? root.vibe.accent : "#8EA6FF"

                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: Math.round(10 / themeRoot.screenScale) }
                    text: vibeRow.modelData
                    font.pixelSize: Math.round(11 / themeRoot.screenScale)
                    font.bold: vibeRow.selected
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: vibeRow.selected ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.text : "#F5F3F7")
                }
                HoverHandler { id: rowHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: vibeRow.modelData === "Auto" ? themeRoot.selectAuto() : themeRoot.previewVibe(vibeRow.modelData) }
            }
        }
    }
}
