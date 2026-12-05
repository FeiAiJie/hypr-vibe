import QtQuick
import Quickshell
import Quickshell.Io

// Tracks daily per-app focused duration from Hyprland window events.
Item {
    id: usageRoot

    readonly property string configPath: Quickshell.env("HOME") + "/.config/quickshell/app-usage.json"

    // Map of app class names to today's focused seconds.
    property var totals: ({})
    property string currentClass: ""
    property double lastSwitchMs: 0
    property string loadedDate: ""
    property bool _loaded: false
    property bool _dirty: false

    // Formats the current local calendar date as YYYY-MM-DD.
    function today(nowMs) {
        const d = nowMs !== undefined ? new Date(nowMs) : new Date();
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    // Credits elapsed seconds up to nowMs to the currently focused app.
    function _accrue(nowMs) {
        if (usageRoot.currentClass && usageRoot.lastSwitchMs > 0) {
            const elapsedSec = (nowMs - usageRoot.lastSwitchMs) / 1000;
            if (elapsedSec > 0) {
                const copy = Object.assign({}, usageRoot.totals);
                const nextVal = (copy[usageRoot.currentClass] || 0) + elapsedSec;
                copy[usageRoot.currentClass] = Math.round(nextVal * 10) / 10;
                usageRoot.totals = copy;
                usageRoot._dirty = true;
            }
        }
        usageRoot.lastSwitchMs = nowMs;
    }

    // Resets daily totals on date change without carrying prior-day time.
    function _rolloverIfNewDay(nowMs) {
        const d = today(nowMs);
        if (usageRoot.loadedDate && usageRoot.loadedDate !== d) {
            usageRoot.totals = {};
            const now = new Date(nowMs);
            const midnightMs = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
            if (usageRoot.lastSwitchMs > 0 && usageRoot.lastSwitchMs < midnightMs) {
                usageRoot.lastSwitchMs = midnightMs;
            }
            usageRoot._dirty = true;
        }
        usageRoot.loadedDate = d;
    }

    // Updates focused class and accrues previous app time on focus change.
    function onActiveWindowLine(line) {
        const rest = line.slice("activewindow>>".length);
        const comma = rest.indexOf(",");
        const cls = (comma >= 0 ? rest.slice(0, comma) : rest).trim();
        const now = Date.now();
        usageRoot._rolloverIfNewDay(now);
        usageRoot._accrue(now);
        usageRoot.currentClass = cls;
        usageRoot._scheduleSave();
    }

    Connections {
        target: root
        function onHyprEvent(line) {
            if (line.startsWith("activewindow>>")) usageRoot.onActiveWindowLine(line);
        }
    }

    // Seeds the initially focused window class on shell startup.
    Process {
        id: initialActiveWindow
        command: ["hyprctl", "-j", "activewindow"]
        running: root.isHyprland
        stdout: StdioCollector {
            onStreamFinished: {
                if (usageRoot.currentClass !== "") return;
                try {
                    const w = JSON.parse(text);
                    if (w && w.class) {
                        const now = Date.now();
                        usageRoot._rolloverIfNewDay(now);
                        usageRoot.currentClass = w.class;
                        usageRoot.lastSwitchMs = now;
                    }
                } catch (e) {}
            }
        }
    }

    // Periodically accrues active app time and persists dirty totals.
    Timer {
        interval: 30000
        running: root.isHyprland && usageRoot.currentClass !== ""
        repeat: true
        onTriggered: {
            const now = Date.now();
            usageRoot._rolloverIfNewDay(now);
            usageRoot._accrue(now);
            if (usageRoot._dirty) usageRoot._save();
        }
    }

    // Debounces rapid window-switch writes to app-usage.json.
    Timer {
        id: saveDebounce
        interval: 1500
        repeat: false
        onTriggered: usageRoot._save()
    }

    // Schedules a debounced disk flush once initial state has loaded.
    function _scheduleSave() {
        if (!usageRoot._loaded || !usageRoot._dirty) return;
        saveDebounce.restart();
    }

    // Atomically persists today's app-usage totals via FileView.
    function _save() {
        if (!usageRoot._loaded || !usageRoot._dirty) return;
        usageRoot._dirty = false;
        const payload = { date: usageRoot.loadedDate || today(), totals: usageRoot.totals };
        usageFile.setText(JSON.stringify(payload, null, 4) + "\n");
    }

    // Loads persisted daily totals and merges any early startup accruals.
    function _applyLoaded(rawText) {
        const todayKey = today();
        const raw = (rawText || "").trim();
        if (raw) {
            try {
                const parsed = JSON.parse(raw);
                if (parsed && parsed.date === todayKey && parsed.totals && typeof parsed.totals === "object") {
                    const merged = Object.assign({}, parsed.totals);
                    const keys = Object.keys(usageRoot.totals);
                    for (let i = 0; i < keys.length; i++) {
                        const k = keys[i];
                        merged[k] = (merged[k] || 0) + (usageRoot.totals[k] || 0);
                    }
                    usageRoot.totals = merged;
                }
            } catch (e) {}
        }
        usageRoot.loadedDate = todayKey;
        usageRoot._loaded = true;
        if (usageRoot._dirty) usageRoot._save();
    }

    // Reads and atomically writes ~/.config/quickshell/app-usage.json.
    FileView {
        id: usageFile
        path: usageRoot.configPath
        atomicWrites: true
        preload: true
        blockLoading: false
        onLoaded: usageRoot._applyLoaded(usageFile.text())
        onLoadFailed: usageRoot._applyLoaded("")
    }
}
