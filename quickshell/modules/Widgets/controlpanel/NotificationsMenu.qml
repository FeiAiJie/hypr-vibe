import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../"

// Control Center Notifications tab: pinned DND + keyword/exemption filter tabs,
// internal chronological scroll list, and Zenity Save As log export.
ColumnLayout {
    id: notifMenuRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property var history: root.notifPopups ? root.notifPopups.history : []
    readonly property bool dndEnabled: root.notifPopups ? !!root.notifPopups.dnd : false
    readonly property string filterConfigPath: Quickshell.env("HOME") + "/.config/quickshell/notification_filters.json"

    property string activeTab: "all"
    property int relabelTick: 0

    readonly property var tabs: [
        { id: "all",     label: "All" },
        { id: "systemd", label: "systemd" },
        { id: "app",     label: "App" },
        { id: "discord", label: "Discord" },
        { id: "ai",      label: "AI" }
    ]

    // Keyword + exemption filter definitions (overridable via ~/.config/quickshell/notification_filters.json).
    readonly property var defaultFilterRules: ({
        systemd: {
            keywords: [
                "systemd", "systemd-error-notify", "vibe-", "ricectl", "polkit",
                "networkmanager", "hyprland", "hypridle", "quickshell", "kernel",
                "udev", "bluetooth", "pipewire", "wireplumber", "power", "journal",
                "unit failed"
            ],
            exemptions: []
        },
        discord: {
            keywords: ["discord", "vesktop", "equibop", "armcord", "webcord", "dorion", "legcord"],
            exemptions: []
        },
        ai: {
            keywords: [
                "antigravity", "claude", "ollama", "gemini", "codex", "cursor",
                "chatgpt", "openai", "anthropic", "copilot", "open-webui", "llm", "agy"
            ],
            exemptions: []
        },
        app: {
            keywords: [],
            exemptions: []
        }
    })

    property var filterRules: defaultFilterRules

    FileView {
        id: filterConfigFile
        path: notifMenuRoot.filterConfigPath
        preload: true
        blockLoading: false
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(filterConfigFile.text() || "{}");
                if (parsed && typeof parsed === "object") {
                    const merged = Object.assign({}, notifMenuRoot.defaultFilterRules);
                    const keys = ["systemd", "discord", "ai", "app"];
                    for (let i = 0; i < keys.length; i++) {
                        const k = keys[i];
                        if (parsed[k] && typeof parsed[k] === "object") {
                            merged[k] = {
                                keywords: Array.isArray(parsed[k].keywords) ? parsed[k].keywords : merged[k].keywords,
                                exemptions: Array.isArray(parsed[k].exemptions) ? parsed[k].exemptions : merged[k].exemptions
                            };
                        }
                    }
                    notifMenuRoot.filterRules = merged;
                }
            } catch (e) {}
        }
    }

    function _containsAny(haystack, words) {
        if (!Array.isArray(words) || words.length === 0) return false;
        for (let i = 0; i < words.length; i++) {
            const w = String(words[i] || "").trim().toLowerCase();
            if (w !== "" && haystack.indexOf(w) !== -1) return true;
        }
        return false;
    }

    function _matchesNamedRule(entry, ruleKey) {
        const rules = notifMenuRoot.filterRules || notifMenuRoot.defaultFilterRules;
        const rule = rules[ruleKey];
        if (!rule) return false;
        const appStr = String(entry.appName || "").trim();
        const hay = (appStr + " " + String(entry.summary || "")).toLowerCase();
        if (_containsAny(hay, rule.exemptions)) return false;
        if (ruleKey === "systemd" && appStr === "") return true;
        return _containsAny(hay, rule.keywords);
    }

    function categoryFor(entry) {
        if (!entry) return "app";
        if (_matchesNamedRule(entry, "discord")) return "discord";
        if (_matchesNamedRule(entry, "ai")) return "ai";
        if (_matchesNamedRule(entry, "systemd")) return "systemd";
        return "app";
    }

    function matchesTab(entry, tabId) {
        if (!entry) return false;
        if (tabId === "all") return true;
        if (tabId === "discord") return _matchesNamedRule(entry, "discord");
        if (tabId === "ai") return _matchesNamedRule(entry, "ai");
        if (tabId === "systemd") return _matchesNamedRule(entry, "systemd");
        if (tabId === "app") {
            const rules = notifMenuRoot.filterRules || notifMenuRoot.defaultFilterRules;
            const appRule = rules.app || { keywords: [], exemptions: [] };
            const hay = (String(entry.appName || "") + " " + String(entry.summary || "")).toLowerCase();
            if (_containsAny(hay, appRule.exemptions)) return false;
            if (Array.isArray(appRule.keywords) && appRule.keywords.length > 0 && _containsAny(hay, appRule.keywords)) {
                return true;
            }
            return !_matchesNamedRule(entry, "discord") &&
                   !_matchesNamedRule(entry, "ai") &&
                   !_matchesNamedRule(entry, "systemd");
        }
        return true;
    }

    function countForTab(tabId) {
        const list = notifMenuRoot.history || [];
        if (tabId === "all") return list.length;
        let c = 0;
        for (let i = 0; i < list.length; i++) {
            if (matchesTab(list[i], tabId)) c += 1;
        }
        return c;
    }

    readonly property var filteredHistory: {
        const list = notifMenuRoot.history || [];
        const tab = notifMenuRoot.activeTab;
        const _rules = notifMenuRoot.filterRules;
        if (tab === "all") return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (notifMenuRoot.matchesTab(list[i], tab)) out.push(list[i]);
        }
        return out;
    }

    readonly property int activeTabIdx: {
        for (let i = 0; i < tabs.length; i++) {
            if (tabs[i].id === activeTab) return i;
        }
        return 0;
    }

    Timer {
        interval: 30000
        running: notifMenuRoot.visible && notifMenuRoot.history.length > 0
        repeat: true
        onTriggered: notifMenuRoot.relabelTick += 1
    }

    Component.onCompleted: {
        if (root.notifPopups) root.notifPopups.markHistoryRead();
    }

    function relativeTime(ms, _tick) {
        const diff = Math.max(0, Date.now() - ms);
        const s = Math.floor(diff / 1000);
        if (s < 60) return "just now";
        const m = Math.floor(s / 60);
        if (m < 60) return m + "m ago";
        const h = Math.floor(m / 60);
        if (h < 24) return h + "h ago";
        return Math.floor(h / 24) + "d ago";
    }

    function categoryLabel(catId) {
        if (catId === "systemd") return "systemd";
        if (catId === "discord") return "Discord";
        if (catId === "ai") return "AI";
        return "App";
    }

    function exportToLog() {
        const items = notifMenuRoot.filteredHistory || [];
        if (items.length === 0 || exportProc.running) return;
        const payload = [];
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            payload.push({
                time: it.time || 0,
                urgency: it.urgency === NotificationUrgency.Critical ? "CRITICAL"
                    : (it.urgency === NotificationUrgency.Low ? "LOW" : "NORMAL"),
                category: notifMenuRoot.categoryLabel(notifMenuRoot.categoryFor(it)),
                appName: String(it.appName || "System"),
                count: it.count || 1,
                summary: String(it.summary || ""),
                body: String(it.body || "")
            });
        }
        const pyScript = [
            "import datetime, json, os, subprocess, sys",
            "tab = sys.argv[1]",
            "items = json.loads(sys.argv[2])",
            "stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S')",
            "default_path = os.path.expanduser(f'~/notifications-{tab}-{stamp}.log')",
            "res = subprocess.run([",
            "    'zenity', '--file-selection', '--save', '--confirm-overwrite',",
            "    '--title=Export Notifications Log',",
            "    f'--filename={default_path}',",
            "    '--file-filter=Log files (*.log *.txt) | *.log *.txt',",
            "    '--file-filter=All files | *'",
            "], capture_output=True, text=True)",
            "dest = res.stdout.strip()",
            "if res.returncode != 0 or not dest:",
            "    print('CANCELLED')",
            "    sys.exit(0)",
            "lines = [f'# hypr-vibe notification log (filter: {tab}, exported: {datetime.datetime.now().isoformat(timespec=\"seconds\")}, count: {len(items)})', '']",
            "for it in items:",
            "    ts = datetime.datetime.fromtimestamp(it['time'] / 1000.0).strftime('%Y-%m-%d %H:%M:%S') if it['time'] else 'unknown-time'",
            "    cnt = f\" (x{it['count']})\" if it.get('count', 1) > 1 else ''",
            "    lines.append(f\"[{ts}] [{it['urgency']}] [{it['category']}] {it['appName']}{cnt} — {it['summary']}\")",
            "    body = (it.get('body') or '').strip()",
            "    if body:",
            "        for bl in body.splitlines():",
            "            lines.append('    ' + bl)",
            "    lines.append('')",
            "with open(dest, 'w', encoding='utf-8') as f:",
            "    f.write('\\n'.join(lines))",
            "print(f'EXPORTED:{len(items)}:{os.path.basename(dest)}')"
        ].join("\n");
        exportProc.command = ["python3", "-c", pyScript, notifMenuRoot.activeTab, JSON.stringify(payload)];
        exportProc.running = true;
    }

    Process {
        id: exportProc
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                const out = (text || "").trim();
                if (out.indexOf("EXPORTED:") === 0 && notifMenuRoot.panel) {
                    const parts = out.split(":");
                    const cnt = parts[1] || "0";
                    const name = parts.slice(2).join(":");
                    notifMenuRoot.panel.showNotifStatus("Exported " + cnt + " → " + name);
                }
            }
        }
    }

    // ── PINNED HEADER ROW 1: Do Not Disturb toggle ──────────────────────────
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(44 / notifMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / notifMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Math.round(12 / notifMenuRoot.screenScale)
                rightMargin: Math.round(10 / notifMenuRoot.screenScale)
            }
            spacing: Math.round(8 / notifMenuRoot.screenScale)

            Icon {
                icon: notifMenuRoot.dndEnabled ? "notifications_off" : "notifications_active"
                font.pixelSize: Math.round(17 / notifMenuRoot.screenScale)
                color: notifMenuRoot.dndEnabled
                    ? (root.vibe ? root.vibe.warning : "#f9e2af")
                    : (root.vibe ? root.vibe.accent : "#8EA6FF")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    text: "Do Not Disturb"
                    font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                    font.weight: Font.DemiBold
                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }
                Text {
                    text: notifMenuRoot.dndEnabled ? "Toast popups silenced (still logged here)" : "Showing desktop notification toasts"
                    font.pixelSize: Math.round(9 / notifMenuRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            Rectangle {
                Layout.preferredWidth: Math.round(56 / notifMenuRoot.screenScale)
                Layout.preferredHeight: Math.round(26 / notifMenuRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(8 / notifMenuRoot.screenScale)
                color: notifMenuRoot.dndEnabled
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                    : (dndHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                border.width: 1
                border.color: notifMenuRoot.dndEnabled
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : Qt.rgba(1, 1, 1, 0.10)

                Text {
                    anchors.centerIn: parent
                    text: notifMenuRoot.dndEnabled ? "ON" : "OFF"
                    font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                    font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: notifMenuRoot.dndEnabled
                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                HoverHandler { id: dndHov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (root.notifPopups) root.notifPopups.dnd = !root.notifPopups.dnd;
                    }
                }
            }
        }
    }

    // ── PINNED HEADER ROW 2: Category filter bar [All | systemd | App | Discord | AI]
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(36 / notifMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(10 / notifMenuRoot.screenScale)
        color: Qt.rgba(0, 0, 0, 0.24)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)

        Rectangle {
            y: Math.round(3 / notifMenuRoot.screenScale)
            height: parent.height - Math.round(6 / notifMenuRoot.screenScale)
            width: (parent.width - Math.round(6 / notifMenuRoot.screenScale)) / notifMenuRoot.tabs.length
            x: Math.round(3 / notifMenuRoot.screenScale) + notifMenuRoot.activeTabIdx * width
            radius: root.sharpCorners ? 0 : Math.round(8 / notifMenuRoot.screenScale)
            color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.26) : Qt.rgba(0.55, 0.65, 1.0, 0.26)
            border.width: 1
            border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }

        Row {
            anchors.fill: parent
            anchors.margins: Math.round(3 / notifMenuRoot.screenScale)

            Repeater {
                model: notifMenuRoot.tabs
                delegate: Item {
                    id: catTab
                    required property var modelData
                    readonly property bool sel: notifMenuRoot.activeTab === modelData.id
                    readonly property int tabCount: notifMenuRoot.countForTab(modelData.id)
                    width: parent.width / notifMenuRoot.tabs.length
                    height: parent.height

                    Row {
                        anchors.centerIn: parent
                        spacing: Math.round(4 / notifMenuRoot.screenScale)

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: catTab.modelData.label
                            font.pixelSize: Math.round(11 / notifMenuRoot.screenScale)
                            font.weight: catTab.sel ? Font.DemiBold : Font.Medium
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: catTab.sel
                                ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }

                        Rectangle {
                            visible: catTab.tabCount > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(Math.round(16 / notifMenuRoot.screenScale), cntText.implicitWidth + Math.round(8 / notifMenuRoot.screenScale))
                            height: Math.round(15 / notifMenuRoot.screenScale)
                            radius: height / 2
                            color: catTab.sel
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.35) : Qt.rgba(0.55, 0.65, 1.0, 0.35))
                                : Qt.rgba(1, 1, 1, 0.10)

                            Text {
                                id: cntText
                                anchors.centerIn: parent
                                text: String(catTab.tabCount)
                                font.pixelSize: Math.round(9 / notifMenuRoot.screenScale)
                                font.bold: true
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: catTab.sel
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                        }
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: notifMenuRoot.activeTab = catTab.modelData.id }
                }
            }
        }
    }

    // Subtle separator between pinned controls and scrollable list
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Qt.rgba(1, 1, 1, 0.08)
    }

    // ── SCROLLABLE NOTIFICATION AREA ────────────────────────────────────────
    ScrollView {
        id: notifScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: notifScroll.availableWidth
            spacing: Math.round(6 / notifMenuRoot.screenScale)

            // Empty state placeholder
            Rectangle {
                visible: notifMenuRoot.filteredHistory.length === 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(Math.round(180 / notifMenuRoot.screenScale), notifScroll.availableHeight - Math.round(4 / notifMenuRoot.screenScale))
                radius: root.sharpCorners ? 0 : Math.round(12 / notifMenuRoot.screenScale)
                color: Qt.rgba(1, 1, 1, 0.03)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.06)

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Math.round(8 / notifMenuRoot.screenScale)
                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        icon: "notifications_none"
                        font.pixelSize: Math.round(32 / notifMenuRoot.screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        opacity: 0.65
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: notifMenuRoot.history.length === 0
                            ? "All caught up — no notifications"
                            : ("No " + notifMenuRoot.tabs[notifMenuRoot.activeTabIdx].label + " notifications")
                        font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }
            }

            // Flat chronological notification history cards
            Repeater {
                model: notifMenuRoot.filteredHistory

                delegate: Rectangle {
                    id: itemCard
                    required property var modelData
                    readonly property bool isCritical: modelData.urgency === NotificationUrgency.Critical
                    readonly property string itemCat: notifMenuRoot.categoryFor(modelData)
                    Layout.fillWidth: true
                    implicitHeight: cardCol.implicitHeight + Math.round(16 / notifMenuRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(10 / notifMenuRoot.screenScale)
                    color: isCritical ? Qt.rgba(0.95, 0.35, 0.45, 0.08) : Qt.rgba(1, 1, 1, 0.045)
                    border.width: 1
                    border.color: isCritical ? Qt.rgba(0.95, 0.35, 0.45, 0.42) : Qt.rgba(1, 1, 1, 0.08)

                    ColumnLayout {
                        id: cardCol
                        anchors {
                            left: parent.left; right: parent.right; top: parent.top
                            margins: Math.round(10 / notifMenuRoot.screenScale)
                        }
                        spacing: Math.round(3 / notifMenuRoot.screenScale)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(6 / notifMenuRoot.screenScale)

                            Text {
                                text: itemCard.modelData.appName || "System"
                                font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                                font.bold: true
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: itemCard.isCritical
                                    ? (root.vibe ? root.vibe.danger : "#f38ba8")
                                    : (root.vibe ? root.vibe.accent : "#8EA6FF")
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                            }

                            // Category tag shown when browsing All
                            Rectangle {
                                visible: notifMenuRoot.activeTab === "all"
                                Layout.preferredHeight: Math.round(16 / notifMenuRoot.screenScale)
                                Layout.preferredWidth: catBadgeLbl.implicitWidth + Math.round(10 / notifMenuRoot.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(5 / notifMenuRoot.screenScale)
                                color: Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.09)

                                Text {
                                    id: catBadgeLbl
                                    anchors.centerIn: parent
                                    text: notifMenuRoot.categoryLabel(itemCard.itemCat)
                                    font.pixelSize: Math.round(9 / notifMenuRoot.screenScale)
                                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                }
                            }

                            Text {
                                text: notifMenuRoot.relativeTime(itemCard.modelData.time, notifMenuRoot.relabelTick)
                                font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }

                            Rectangle {
                                Layout.preferredWidth: Math.round(20 / notifMenuRoot.screenScale)
                                Layout.preferredHeight: Math.round(20 / notifMenuRoot.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(6 / notifMenuRoot.screenScale)
                                color: rmHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                                Icon {
                                    anchors.centerIn: parent
                                    icon: "close"
                                    font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                                    color: rmHov.hovered
                                        ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                                HoverHandler { id: rmHov; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: if (root.notifPopups) root.notifPopups.removeHistoryEntry(itemCard.modelData.key) }
                            }
                        }

                        Text {
                            text: (itemCard.modelData.count > 1 ? "[" + itemCard.modelData.count + "] " : "") + (itemCard.modelData.summary || "")
                            font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                            font.bold: true
                            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            visible: (itemCard.modelData.body || "") !== ""
                            text: itemCard.modelData.body || ""
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(11 / notifMenuRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            maximumLineCount: 4
                            wrapMode: Text.WordWrap
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
