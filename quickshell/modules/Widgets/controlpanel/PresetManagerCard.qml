import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Named Rice Preset saver/loader (~/.config/quickshell/presets.json).
Rectangle {
    id: presetCard
    property var panel: null
    property real screenScale: 1.0

    readonly property string presetsPath: Quickshell.env("HOME") + "/.config/quickshell/presets.json"
    property var presets: ({})
    property string statusMsg: ""

    readonly property var presetNames: Object.keys(presets || {}).sort()

    Layout.fillWidth: true
    implicitHeight: cardCol.implicitHeight + Math.round(20 / screenScale)
    radius: root.sharpCorners ? 0 : Math.round(10 / screenScale)
    color: Qt.rgba(1, 1, 1, 0.045)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)

    function _writePresets(mapObj) {
        presets = mapObj;
        presetsFile.setText(JSON.stringify(mapObj, null, 4) + "\n");
    }

    // Stores wallpaper paths as ~/-relative in presets.json so the file is
    // portable across machines/usernames; ThemePicker.qml expands it back
    // to an absolute path before use.
    function _toRelHome(p) {
        const home = Quickshell.env("HOME");
        return (p && home && p.indexOf(home + "/") === 0) ? "~" + p.slice(home.length) : p;
    }

    function _expandHome(p) {
        return (p && p.indexOf("~/") === 0) ? Quickshell.env("HOME") + p.slice(1) : p;
    }

    function saveCurrentPreset(rawName) {
        const name = String(rawName || "").trim();
        if (!name) return;
        const scrName = (panel && panel.screen) ? panel.screen.name : root.mainScreenName;
        const wsWpsAbs = (root.vibe && root.vibe.matugenWorkspaceWallpapers && Object.keys(root.vibe.matugenWorkspaceWallpapers).length > 0)
            ? root.vibe.matugenWorkspaceWallpapers : ({});
        const wsWps = {};
        for (const k in wsWpsAbs) wsWps[k] = _toRelHome(wsWpsAbs[k]);
        const snap = {
            savedAt: new Date().toISOString(),
            sharpCorners: panel ? !!panel.draftSharpCorners : !!root.sharpCorners,
            barStyle: panel ? panel.draftBarStyle : (root.barLayout ? root.barLayout.barStyle : "hug"),
            barLayoutPreset: panel ? panel.draftBarLayoutPreset : (root.barLayout ? root.barLayout.layoutPreset : "noctalia"),
            barPosition: panel ? panel.draftBarPosition : (root.barLayout ? root.barLayout.positionFor(scrName) : "top"),
            visualizerMode: panel ? panel.draftVisualizerMode : (root.barLayout ? root.barLayout.visualizerMode : "wave"),
            wallpaperFit: panel ? panel.draftWallpaperFit : (root.barLayout ? root.barLayout.wallpaperFit : "cover"),
            matugenEnabled: panel ? !!panel.draftMatugenEnabled : (root.vibe ? !!root.vibe.matugenActive : false),
            matugenScheme: panel ? panel.draftMatugenScheme : (root.vibe ? root.vibe.matugenScheme : "scheme-tonal-spot"),
            matugenMode: panel ? panel.draftMatugenMode : (root.vibe ? root.vibe.matugenMode : "dark"),
            matugenWallpaper: _toRelHome(panel ? panel.draftMatugenWallpaper : (root.vibe ? root.vibe.matugenWallpaper : "")),
            previewAccent: root.vibe ? String(root.vibe.accent) : "",
            workspaceWallpapers: wsWps,
            widgetConfig: root.widgetLayout ? {
                workspaces: (root.widgetLayout.config && root.widgetLayout.config.workspaces) || ({}),
                positions: (root.widgetLayout.config && root.widgetLayout.config.positions) || ({}),
                columns: (root.widgetLayout.config && root.widgetLayout.config.columns) || ({})
            } : null
        };
        const copy = Object.assign({}, presets || {});
        copy[name] = snap;
        _writePresets(copy);
        presetNameInput.text = "";
        statusMsg = "Saved \"" + name + "\"";
    }

    function applyPreset(name) {
        const p = presets && presets[name];
        if (!p) return;
        const scrName = (panel && panel.screen) ? panel.screen.name : root.mainScreenName;
        if (p.sharpCorners !== undefined) root.sharpCorners = !!p.sharpCorners;
        if (root.barLayout) {
            if (p.barStyle) root.barLayout.setBarStyle(p.barStyle);
            if (p.barLayoutPreset) root.barLayout.applyLayoutPreset(p.barLayoutPreset);
            if (p.barPosition && scrName) root.barLayout.setPositionFor(scrName, p.barPosition);
            if (p.visualizerMode) root.barLayout.setVisualizerMode(p.visualizerMode);
            if (p.wallpaperFit) root.barLayout.setWallpaperFit(p.wallpaperFit);
        }
        if (root.widgetLayout && p.widgetConfig) {
            const nextW = JSON.parse(JSON.stringify(root.widgetLayout.config || {}));
            nextW.workspaces = p.widgetConfig.workspaces || {};
            nextW.positions = p.widgetConfig.positions || {};
            nextW.columns = p.widgetConfig.columns || {};
            root.widgetLayout._persistConfig(nextW);
        }
        if (panel) {
            if (p.sharpCorners !== undefined) {
                panel.draftSharpCorners = !!p.sharpCorners;
                panel._origSharpCorners = !!p.sharpCorners;
            }
            if (p.barStyle) { panel.draftBarStyle = p.barStyle; panel._origBarStyle = p.barStyle; }
            if (p.barLayoutPreset) { panel.draftBarLayoutPreset = p.barLayoutPreset; panel._origBarLayoutPreset = p.barLayoutPreset; }
            if (p.barPosition) { panel.draftBarPosition = p.barPosition; panel._origBarPosition = p.barPosition; }
            if (p.visualizerMode) { panel.draftVisualizerMode = p.visualizerMode; panel._origVisualizerMode = p.visualizerMode; }
            if (p.wallpaperFit) { panel.draftWallpaperFit = p.wallpaperFit; panel._origWallpaperFit = p.wallpaperFit; }
            if (p.matugenEnabled !== undefined) {
                panel.draftMatugenEnabled = !!p.matugenEnabled;
                panel._origMatugenEnabled = !!p.matugenEnabled;
            }
            if (p.matugenScheme) { panel.draftMatugenScheme = p.matugenScheme; panel._origMatugenScheme = p.matugenScheme; }
            if (p.matugenMode) { panel.draftMatugenMode = p.matugenMode; panel._origMatugenMode = p.matugenMode; }
            if (p.matugenWallpaper !== undefined) {
                panel.draftMatugenWallpaper = _expandHome(p.matugenWallpaper);
                panel._origMatugenWallpaper = _expandHome(p.matugenWallpaper);
            }
        }
        // Applies workspace wallpapers to vibe_state.json before Matugen sync.
        presetThemeProc.running = false;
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
        const matAction = p.matugenEnabled ? "apply" : "disable";
        presetThemeProc.command = [
            "bash", "-c",
            "if [ -n \"$1\" ]; then " +
            "  tmp=\"$HOME/.cache/vibe_state.json.tmp.$$\"; " +
            "  if jq --argjson wps \"$1\" '.wallpapers = $wps' \"$HOME/.cache/vibe_state.json\" > \"$tmp\"; then " +
            "    mv \"$tmp\" \"$HOME/.cache/vibe_state.json\"; else rm -f \"$tmp\"; fi; " +
            "fi; " +
            "if [ \"$2\" = \"apply\" ]; then " +
            "  if [ -n \"$5\" ]; then exec \"$3\" apply \"$5\" --scheme \"$4\" --mode \"$6\"; " +
            "  else exec \"$3\" apply --scheme \"$4\" --mode \"$6\"; fi; " +
            "else exec \"$3\" disable; fi",
            "_", wsJson, matAction, bin, scheme, wpArg, mode
        ];
        presetThemeProc.running = true;
        statusMsg = "Applied \"" + name + "\"";
    }

    function deletePreset(name) {
        const copy = Object.assign({}, presets || {});
        delete copy[name];
        _writePresets(copy);
        statusMsg = "Removed \"" + name + "\"";
    }

    Process { id: presetThemeProc; command: [] }

    FileView {
        id: presetsFile
        path: presetCard.presetsPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (presetsFile.text() || "").trim();
            if (!raw) { presetCard.presets = ({}); return; }
            try {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object") presetCard.presets = parsed;
            } catch (e) {}
        }
    }

    ColumnLayout {
        id: cardCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(10 / presetCard.screenScale) }
        spacing: Math.round(7 / presetCard.screenScale)

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "SAVED RICE PRESETS"
                font.pixelSize: Math.round(10 / presetCard.screenScale); font.bold: true; font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                Layout.fillWidth: true
            }
            Text {
                visible: presetCard.statusMsg !== ""
                text: presetCard.statusMsg
                font.pixelSize: Math.round(9 / presetCard.screenScale)
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }
        }

        // Save current setup as named preset
        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(6 / presetCard.screenScale)

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(28 / presetCard.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(7 / presetCard.screenScale)
                color: Qt.rgba(0, 0, 0, 0.25)
                border.width: 1
                border.color: presetNameInput.activeFocus ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.10)

                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                    visible: presetNameInput.text === "" && !presetNameInput.activeFocus
                    text: "Preset name (e.g. Monster Hunter)…"
                    font.pixelSize: Math.round(10 / presetCard.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: Qt.rgba(1, 1, 1, 0.34)
                }
                TextInput {
                    id: presetNameInput
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                    font.pixelSize: Math.round(10 / presetCard.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    clip: true
                    onAccepted: presetCard.saveCurrentPreset(text)
                }
            }

            Rectangle {
                Layout.preferredHeight: Math.round(28 / presetCard.screenScale)
                Layout.preferredWidth: Math.round(64 / presetCard.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(7 / presetCard.screenScale)
                color: saveHov.hovered
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.36) : Qt.rgba(0.55, 0.65, 1.0, 0.36))
                    : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                border.width: 1; border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                Text {
                    anchors.centerIn: parent; text: "Save"
                    font.pixelSize: Math.round(10 / presetCard.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }
                HoverHandler { id: saveHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: presetCard.saveCurrentPreset(presetNameInput.text) }
            }
        }

        // Saved preset chips
        Flow {
            visible: presetCard.presetNames.length > 0
            Layout.fillWidth: true
            spacing: Math.round(6 / presetCard.screenScale)

            Repeater {
                model: presetCard.presetNames
                delegate: Rectangle {
                    id: pChip
                    required property string modelData
                    height: Math.round(26 / presetCard.screenScale)
                    width: chipInner.implicitWidth + Math.round(14 / presetCard.screenScale)
                    radius: height / 2
                    color: pHov.hovered
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.26) : Qt.rgba(0.55, 0.65, 1, 0.26))
                        : Qt.rgba(1, 1, 1, 0.08)
                    border.width: 1
                    border.color: pHov.hovered ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.12)

                    RowLayout {
                        id: chipInner
                        anchors.centerIn: parent
                        spacing: Math.round(5 / presetCard.screenScale)
                        Rectangle {
                            visible: !!(presetCard.presets[pChip.modelData] && presetCard.presets[pChip.modelData].previewAccent)
                            width: Math.round(9 / presetCard.screenScale)
                            height: width
                            radius: width / 2
                            color: (presetCard.presets[pChip.modelData] && presetCard.presets[pChip.modelData].previewAccent)
                                ? presetCard.presets[pChip.modelData].previewAccent : "transparent"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.25)
                        }
                        Icon {
                            visible: !(presetCard.presets[pChip.modelData] && presetCard.presets[pChip.modelData].previewAccent)
                            icon: "bookmarks"
                            font.pixelSize: Math.round(12 / presetCard.screenScale)
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                        Text {
                            text: pChip.modelData
                            font.pixelSize: Math.round(10 / presetCard.screenScale)
                            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                        Item {
                            implicitWidth: Math.round(14 / presetCard.screenScale)
                            implicitHeight: Math.round(14 / presetCard.screenScale)
                            Icon {
                                anchors.centerIn: parent
                                icon: "close"
                                font.pixelSize: Math.round(11 / presetCard.screenScale)
                                color: delChHov.hovered ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            HoverHandler { id: delChHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: presetCard.deletePreset(pChip.modelData) }
                        }
                    }
                    HoverHandler { id: pHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: presetCard.applyPreset(pChip.modelData) }
                }
            }
        }
    }
}
