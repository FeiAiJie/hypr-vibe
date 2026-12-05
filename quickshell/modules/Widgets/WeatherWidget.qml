import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io

// Displays current vibe weather icon and cycles precipitation override mode.
Item {
    id: weatherRoot

    Layout.fillWidth: true
    implicitHeight: 80

    property string activeVibe: "clear-day"
    property string weatherIcon: "󰖙"

    property string precipMode: "auto"
    readonly property var precipModeCycle: ["auto", "rain", "snow", "off"]

    // Cycles precipitation override mode and writes it atomically to cache.
    function cyclePrecipMode() {
        const idx = precipModeCycle.indexOf(precipMode);
        precipMode = precipModeCycle[(idx + 1) % precipModeCycle.length];
        const outPath = Quickshell.env("HOME") + "/.cache/precip_override";
        precipOverrideWriter.command = [
            "sh", "-c",
            "tmp=\"$2.tmp.$$\" && printf '%s' \"$1\" > \"$tmp\" && mv \"$tmp\" \"$2\"",
            "_", precipMode, outPath
        ];
        precipOverrideWriter.running = false;
        precipOverrideWriter.running = true;
    }

    Process {
        id: precipOverrideWriter
    }

    // Watches ~/.cache/current_vibe and reloads activeVibe on external writes.
    FileView {
        id: vibeFileWatcher
        path: Quickshell.env("HOME") + "/.cache/current_vibe"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const raw = typeof text === "function" ? text() : String(text || "");
            const cleanText = raw.trim();
            if (cleanText.length > 0) {
                weatherRoot.activeVibe = cleanText;
                weatherRoot.updateIcon(cleanText);
            }
        }
    }

    // Maps vibe name string to a Nerd Font weather glyph.
    function updateIcon(vibeStr) {
        if (vibeStr.includes("rain")) weatherIcon = "󰖗";
        else if (vibeStr.includes("storm")) weatherIcon = "󰖓";
        else if (vibeStr.includes("overcast") || vibeStr.includes("cloud")) weatherIcon = "󰖐";
        else if (vibeStr.includes("snow")) weatherIcon = "󰖘";
        else if (vibeStr.includes("night")) weatherIcon = "󰼱";
        else if (vibeStr.includes("sunset")) weatherIcon = "󰖛";
        else weatherIcon = "󰖙";
    }

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: (root.vibe && root.vibe.surface) ? root.vibe.surface : "#130F22"
        border.width: 0

        RowLayout {
            anchors.fill: parent
            anchors.margins: 15
            spacing: 15

            Text {
                id: weatherIconText
                text: weatherRoot.weatherIcon
                font.pixelSize: 32
                color: (root.vibe && root.vibe.accent) ? root.vibe.accent : "#00f0ff"

                HoverHandler { id: precipHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: weatherRoot.cyclePrecipMode() }
                ToolTip.visible: precipHov.hovered
                ToolTip.text: "Precipitation overlay: " + weatherRoot.precipMode
                ToolTip.delay: 400
            }

            ColumnLayout {
                spacing: 2

                Text {
                    text: "SYSTEM VIBE"
                    font.family: (root.vibe && root.vibe.fontFamily) ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    font.pixelSize: 13
                    font.bold: true
                    color: (root.vibe && root.vibe.text) ? root.vibe.text : "#FFFFFF"
                }

                Text {
                    text: "Atmosphere: " + weatherRoot.activeVibe
                    font.family: (root.vibe && root.vibe.fontFamily) ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    font.pixelSize: 11
                    color: (root.vibe && root.vibe.textMuted) ? root.vibe.textMuted : "#8A829E"
                }
            }
        }
    }
}
