import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "."

// Control Panel Appearance submenu: Style, Theme, Wallpaper(s), Display(s).
// Directly bound to panel.appearanceTab (no menuStack desync) and staged into panel draft.
ColumnLayout {
    id: appearanceRoot
    property var panel: null
    property real screenScale: 1.0
    property real availableHeight: 0
    spacing: Math.round(8 / screenScale)

    // Direct binding avoids any signal-ordering race with menuStack.
    readonly property string subMenu: panel ? panel.appearanceTab : "appearance"
    readonly property bool multiDisplay: (root.normalScreens ? root.normalScreens.length : 1) > 1

    function revertThemePreview(originalVibe) {
        themePickerItem.revertTo(originalVibe);
    }

    // Clickable settings row displaying a label and staged/live value.
    component SettingsRow: Rectangle {
        id: rowRoot
        property string label: ""
        property string valueText: ""
        property real screenScale: 1.0
        signal pressedTap()
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(36 / screenScale)
        radius: root.sharpCorners ? 0 : Math.round(9 / screenScale)
        color: rowHov.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)
        RowLayout {
            anchors { fill: parent; leftMargin: Math.round(12 / screenScale); rightMargin: Math.round(12 / screenScale) }
            Text {
                Layout.fillWidth: true
                text: rowRoot.label
                font.pixelSize: Math.round(12 / rowRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.text : "#F5F3F7"
            }
            Text {
                text: rowRoot.valueText
                font.pixelSize: Math.round(11 / rowRoot.screenScale)
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
        }
        HoverHandler { id: rowHov; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: rowRoot.pressedTap() }
    }

    // Style tab: staged settings applied on Accept, plus immediate preset & wallpaper utilities.
    ColumnLayout {
        visible: appearanceRoot.subMenu === "appearance"
        Layout.fillWidth: true
        spacing: Math.round(8 / appearanceRoot.screenScale)

        PillSelectorRow {
            screenScale: appearanceRoot.screenScale
            label: "Bar Layout Preset"
            selectedId: appearanceRoot.panel ? appearanceRoot.panel.draftBarLayoutPreset : "noctalia"
            options: [
                { id: "noctalia", label: "Noctalia" },
                { id: "end4", label: "End-4" },
                { id: "classic", label: "Classic" }
            ]
            onPicked: (optId) => { if (appearanceRoot.panel) appearanceRoot.panel.draftBarLayoutPreset = optId; }
        }

        PillSelectorRow {
            screenScale: appearanceRoot.screenScale
            label: "Bar Style"
            selectedId: appearanceRoot.panel ? appearanceRoot.panel.draftBarStyle : "hug"
            options: [
                { id: "hug", label: "Hug" },
                { id: "float", label: "Float" },
                { id: "rect", label: "Rect" },
                { id: "islands", label: "Islands" }
            ]
            onPicked: (optId) => { if (appearanceRoot.panel) appearanceRoot.panel.draftBarStyle = optId; }
        }

        PillSelectorRow {
            screenScale: appearanceRoot.screenScale
            label: "Bottom Spectral Visualizer"
            selectedId: appearanceRoot.panel ? appearanceRoot.panel.draftVisualizerMode : "wave"
            options: [
                { id: "wave", label: "Wave" },
                { id: "bars", label: "Bars" },
                { id: "mirror", label: "Mirror" },
                { id: "off", label: "Off" }
            ]
            onPicked: (optId) => { if (appearanceRoot.panel) appearanceRoot.panel.draftVisualizerMode = optId; }
        }

        PillSelectorRow {
            screenScale: appearanceRoot.screenScale
            label: "Wallpaper Fit"
            selectedId: appearanceRoot.panel ? appearanceRoot.panel.draftWallpaperFit : "cover"
            options: [
                { id: "cover", label: "Cover" },
                { id: "smart", label: "Smart" },
                { id: "fit", label: "Fit" },
                { id: "stretch", label: "Stretch" }
            ]
            onPicked: (optId) => { if (appearanceRoot.panel) appearanceRoot.panel.draftWallpaperFit = optId; }
        }

        PillSelectorRow {
            screenScale: appearanceRoot.screenScale
            label: "Desktop Widget Layout (Instant Shift)"
            selectedId: ""
            options: [
                { id: "minimal", label: "Minimal" },
                { id: "dashboard", label: "Dashboard" },
                { id: "clean", label: "Clean" },
                { id: "reset", label: "Reset Pos" }
            ]
            onPicked: (optId) => {
                if (root.widgetLayout) {
                    root.widgetLayout.applyWidgetPreset(optId, appearanceRoot.panel ? appearanceRoot.panel.screen : root.mainScreen);
                }
            }
        }

        SettingsRow {
            screenScale: appearanceRoot.screenScale
            label: "Corners"
            valueText: (appearanceRoot.panel && appearanceRoot.panel.draftSharpCorners) ? "Sharp" : "Rounded"
            onPressedTap: if (appearanceRoot.panel) appearanceRoot.panel.draftSharpCorners = !appearanceRoot.panel.draftSharpCorners
        }

        SettingsRow {
            screenScale: appearanceRoot.screenScale
            label: "Bar Position"
            valueText: appearanceRoot.panel ? appearanceRoot.panel.draftBarPosition : "top"
            readonly property var cycle: ["top", "bottom", "left", "right"]
            onPressedTap: {
                if (!appearanceRoot.panel) return;
                const current = appearanceRoot.panel.draftBarPosition || "top";
                const idx = cycle.indexOf(current);
                appearanceRoot.panel.draftBarPosition = cycle[(idx + 1) % cycle.length];
            }
        }

        SettingsRow {
            screenScale: appearanceRoot.screenScale
            label: "Audio-Reactive Pulse"
            valueText: (appearanceRoot.panel && appearanceRoot.panel.draftAudioReactive) ? "On" : "Off"
            onPressedTap: if (appearanceRoot.panel) appearanceRoot.panel.draftAudioReactive = !appearanceRoot.panel.draftAudioReactive
        }

        SettingsRow {
            screenScale: appearanceRoot.screenScale
            label: "Album Art Color Match"
            valueText: (appearanceRoot.panel && appearanceRoot.panel.draftAlbumArt) ? "On" : "Off"
            onPressedTap: if (appearanceRoot.panel) appearanceRoot.panel.draftAlbumArt = !appearanceRoot.panel.draftAlbumArt
        }

        PresetManagerCard {
            panel: appearanceRoot.panel
            screenScale: appearanceRoot.screenScale
        }

        RgbDevicesCard {
            screenScale: appearanceRoot.screenScale
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: Math.round(4 / appearanceRoot.screenScale)
            Layout.bottomMargin: Math.round(4 / appearanceRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.07)
        }

        SettingsRow {
            screenScale: appearanceRoot.screenScale
            label: appearanceRoot.multiDisplay ? "Randomize Wallpaper (Current Display)" : "Randomize Wallpaper"
            valueText: "Run"
            onPressedTap: appearanceRoot.randomWallpaperForScreen(appearanceRoot.panel ? appearanceRoot.panel.screen : null)
        }

        SettingsRow {
            screenScale: appearanceRoot.screenScale
            label: appearanceRoot.multiDisplay ? "Shuffle All Wallpapers" : "Shuffle Workspace Wallpapers"
            valueText: "Run"
            onPressedTap: appearanceRoot.shuffleWallpapers()
        }
    }

    // Immediate wallpaper randomization helpers
    function randomWallpaperForScreen(screen) {
        const ws = root.ws && screen ? root.ws.byScreen[screen.name] : undefined;
        if (ws === undefined || ws <= 0) return;
        wallpaperRandomProc.running = false;
        wallpaperRandomProc.command = ["bash", "-c",
            "ws=\"$1\"; vibe=$(tr -d '\\r\\n' < \"$HOME/.cache/current_vibe\" 2>/dev/null); " +
            "w=${vibe%%-*}; t=${vibe#*-}; " +
            "[[ \"$w\" =~ ^[a-z0-9_]+$ ]] || w=clear; [[ \"$t\" =~ ^[a-z0-9_]+$ ]] || t=night; " +
            "pick=$(find \"$HOME/Pictures/Wallpapers/$w\" \"$HOME/Pictures/Wallpapers/$t\" -type f " +
            "  \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) 2>/dev/null | shuf -n1); " +
            "tmp=\"$HOME/.cache/vibe_state.json.tmp.$$\"; " +
            "if [ -n \"$pick\" ] && jq --arg ws \"$ws\" --arg p \"$pick\" '.wallpapers[$ws]=$p' \"$HOME/.cache/vibe_state.json\" > \"$tmp\"; then " +
            "  mv \"$tmp\" \"$HOME/.cache/vibe_state.json\"; else rm -f \"$tmp\"; fi",
            "_", String(ws)];
        wallpaperRandomProc.running = true;
    }
    Process { id: wallpaperRandomProc }

    function shuffleWallpapers() {
        wallpaperAllProc.running = false;
        wallpaperAllProc.command = ["sh", "-c",
            "vibe=$(tr -d '\\r\\n' < \"$HOME/.cache/current_vibe\" 2>/dev/null); " +
            "exec \"$HOME/.config/hypr/scripts/vibe-wallpaper-pool\" \"$vibe\""];
        wallpaperAllProc.running = true;
    }
    Process { id: wallpaperAllProc }

    property var wallpaperCategories: []
    property string wallpaperActiveCategory: ""
    property var wallpaperImages: []

    Component.onCompleted: {
        categoryListProc.running = true;
    }

    Process {
        id: categoryListProc
        command: ["find", Quickshell.env("HOME") + "/Pictures/Wallpapers", "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-printf", "%f\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                lines = lines.filter(c => c !== "");
                lines.sort();
                appearanceRoot.wallpaperCategories = lines;
                if (lines.length > 0 && appearanceRoot.wallpaperActiveCategory === "") {
                    appearanceRoot.loadWallpaperCategory(lines[0]);
                }
            }
        }
    }

    function loadWallpaperCategory(cat) {
        wallpaperActiveCategory = cat;
        wallpaperListProc.running = false;
        wallpaperListProc.command = [
            "find", Quickshell.env("HOME") + "/Pictures/Wallpapers/" + cat,
            "-maxdepth", "1", "-type", "f",
            "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
            "-o", "-iname", "*.png", "-o", "-iname", "*.webp",
            "-o", "-iname", "*.gif", "-o", "-iname", "*.mp4", "-o", "-iname", "*.webm", ")"
        ];
        wallpaperListProc.running = true;
    }

    function loadWallpaperCategoryForCurrentVibe() {
        const state = root.vibe ? root.vibe.state : "";
        const weather = state.trim().split("-")[0];
        if (appearanceRoot.wallpaperCategories.indexOf(weather) !== -1) {
            appearanceRoot.loadWallpaperCategory(weather);
        } else if (appearanceRoot.wallpaperCategories.length > 0) {
            appearanceRoot.loadWallpaperCategory(appearanceRoot.wallpaperCategories[0]);
        }
    }

    Process {
        id: wallpaperListProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                lines.sort();
                appearanceRoot.wallpaperImages = lines;
            }
        }
    }

    DisplaySettings {
        visible: appearanceRoot.subMenu === "display"
        Layout.fillWidth: true
        panel: appearanceRoot.panel
        screenScale: appearanceRoot.screenScale
    }

    ThemePicker {
        id: themePickerItem
        visible: appearanceRoot.subMenu === "theme"
        Layout.fillWidth: true
        panel: appearanceRoot.panel
        screenScale: appearanceRoot.screenScale
        availableHeight: appearanceRoot.availableHeight
    }

    // Embedded two-column wallpaper picker filling full available height down to the footer.
    Item {
        visible: appearanceRoot.subMenu === "wallpaper"
        Layout.fillWidth: true
        implicitHeight: Math.max(Math.round(340 / appearanceRoot.screenScale), appearanceRoot.availableHeight)

        ColumnLayout {
            anchors.fill: parent
            spacing: Math.round(8 / appearanceRoot.screenScale)

            Text {
                text: (appearanceRoot.multiDisplay ? "WALLPAPERS (" : "WALLPAPER (") + appearanceRoot.wallpaperImages.length + ")"
                font.pixelSize: Math.round(10 / appearanceRoot.screenScale)
                font.bold: true
                font.letterSpacing: 1.5
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                Layout.fillWidth: true
            }

            Flow {
                Layout.fillWidth: true
                spacing: Math.round(5 / appearanceRoot.screenScale)

                Repeater {
                    model: appearanceRoot.wallpaperCategories
                    delegate: Rectangle {
                        id: chipItem
                        required property string modelData
                        readonly property bool active: appearanceRoot.wallpaperActiveCategory === chipItem.modelData
                        implicitWidth: chipText.implicitWidth + Math.round(20 / appearanceRoot.screenScale)
                        implicitHeight: Math.round(26 / appearanceRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(13 / appearanceRoot.screenScale)
                        color: chipItem.active
                            ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                      root.vibe ? root.vibe.accent.g : 0.65,
                                      root.vibe ? root.vibe.accent.b : 1.0, 0.30)
                            : (chipHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: chipItem.modelData
                            font.pixelSize: Math.round(11 / appearanceRoot.screenScale)
                            font.bold: chipItem.active
                            font.capitalization: Font.Capitalize
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: chipItem.active ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.text : "#F5F3F7")
                        }
                        HoverHandler { id: chipHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: appearanceRoot.loadWallpaperCategory(chipItem.modelData) }
                    }
                }
            }

            GridView {
                id: thumbGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: Math.max(1, Math.floor(width / 2))
                cellHeight: Math.round(cellWidth * 0.60)
                model: (appearanceRoot.subMenu === "wallpaper" && appearanceRoot.panel && appearanceRoot.panel.panelOpen)
                    ? appearanceRoot.wallpaperImages : []

                delegate: Item {
                    id: thumbItem
                    required property string modelData
                    readonly property bool selected: appearanceRoot.panel && appearanceRoot.panel.draftWallpaper === modelData
                    width: thumbGrid.cellWidth
                    height: thumbGrid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: Math.round(4 / appearanceRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / appearanceRoot.screenScale)
                        color: Qt.rgba(1, 1, 1, 0.05)
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: "file://" + encodeURI(thumbItem.modelData).replace(/#/g, "%23").replace(/\?/g, "%3F")
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: Math.round(180 / appearanceRoot.screenScale)
                            sourceSize.height: Math.round(110 / appearanceRoot.screenScale)
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "transparent"
                            border.width: thumbItem.selected ? 3 : (thumbHov.hovered ? 2 : 0)
                            border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            radius: root.sharpCorners ? 0 : Math.round(8 / appearanceRoot.screenScale)
                        }

                        HoverHandler { id: thumbHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: if (appearanceRoot.panel) appearanceRoot.panel.draftWallpaper = thumbItem.modelData
                        }
                    }
                }
            }
        }
    }
}
