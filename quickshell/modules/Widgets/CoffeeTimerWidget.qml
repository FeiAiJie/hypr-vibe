import QtQuick
import Quickshell
import Quickshell.Io
import "base"

// Persistent elapsed-time coffee cup tracker with color escalation.
WidgetBase {
    id: widgetRoot

    widgetId: "coffee-timer"
    showBorder: true
    interactive: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int cardWidth: widgetRoot.s(160)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color mutedColor: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    readonly property color accentColor: root.vibe ? root.vibe.accent : "#8EA6FF"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    readonly property string configPath: Quickshell.env("HOME") + "/.config/quickshell/coffee-timer.json"
    property double lastCup: 0
    property string _lastWrittenJson: ""

    // Refreshes current epoch timestamp every 30s for minute-level display.
    property double nowMs: Date.now()
    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: widgetRoot.nowMs = Date.now()
    }

    readonly property real elapsedMs: widgetRoot.lastCup > 0 ? Math.max(0, widgetRoot.nowMs - widgetRoot.lastCup) : -1
    readonly property real elapsedHours: widgetRoot.elapsedMs / 3600000

    // Formats elapsed duration since the last logged cup.
    function formatElapsed() {
        if (widgetRoot.lastCup <= 0) return "No cup logged yet";
        const totalMin = Math.floor(widgetRoot.elapsedMs / 60000);
        const h = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        return (h > 0 ? (h + "h " + m + "m") : (m + "m")) + " since last cup";
    }

    readonly property color escalationColor: {
        if (widgetRoot.lastCup <= 0) return widgetRoot.mutedColor;
        if (widgetRoot.elapsedHours < 1) return widgetRoot.accentColor;
        if (widgetRoot.elapsedHours < 3) return "#E8B339";
        return "#F38BA8";
    }

    // Records the current timestamp and atomically persists coffee-timer.json.
    function logCup() {
        widgetRoot.lastCup = Date.now();
        widgetRoot.nowMs = widgetRoot.lastCup;
        const json = JSON.stringify({ lastCup: widgetRoot.lastCup }, null, 4) + "\n";
        widgetRoot._lastWrittenJson = json.trim();
        coffeeFile.setText(json);
    }

    // Applies external JSON updates across multi-monitor widget instances.
    function _applyLoaded(rawText) {
        const raw = (rawText || "").trim();
        if (!raw || raw === widgetRoot._lastWrittenJson) return;
        try {
            const parsed = JSON.parse(raw);
            if (typeof parsed.lastCup === "number") {
                widgetRoot.lastCup = parsed.lastCup;
                widgetRoot.nowMs = Date.now();
            }
        } catch (e) {}
    }

    // Watches and atomically persists ~/.config/quickshell/coffee-timer.json.
    FileView {
        id: coffeeFile
        path: widgetRoot.configPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: widgetRoot._applyLoaded(coffeeFile.text())
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(10)

        Text {
            text: "COFFEE"
            font.pixelSize: widgetRoot.s(13)
            font.bold: true
            font.letterSpacing: 1.5
            font.family: widgetRoot.labelFont
            color: widgetRoot.labelColor
        }

        Text {
            width: widgetRoot.cardWidth
            wrapMode: Text.WordWrap
            text: widgetRoot.formatElapsed()
            font.pixelSize: widgetRoot.s(13)
            font.bold: true
            font.family: widgetRoot.labelFont
            color: widgetRoot.escalationColor
        }

        Rectangle {
            width: widgetRoot.cardWidth
            height: widgetRoot.s(28)
            radius: root.sharpCorners ? 0 : widgetRoot.s(6)
            color: cupHov.hovered
                ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.35)
                : Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.20)
            Text {
                anchors.centerIn: parent
                text: "☕ Had a cup"
                font.pixelSize: widgetRoot.s(12)
                font.bold: true
                font.family: widgetRoot.labelFont
                color: widgetRoot.accentColor
            }
            HoverHandler { id: cupHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: widgetRoot.logCup() }
        }
    }
}
