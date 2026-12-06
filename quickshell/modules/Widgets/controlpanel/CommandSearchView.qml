import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../"

// Inline full-tree fuzzy-search view embedded in ControlPanel's content pane.
ColumnLayout {
    id: searchRoot

    property var panel: null
    property real screenScale: 1.0
    property string queryText: ""
    property string activeCategory: "all"
    property var presetsData: ({})

    spacing: Math.round(8 / screenScale)

    readonly property var categories: [
        { id: "all",      label: "All",      prefix: ""  },
        { id: "actions",  label: "Actions",  prefix: ">" },
        { id: "settings", label: "Settings", prefix: ":" },
        { id: "themes",   label: "Themes",   prefix: "#" },
        { id: "apps",     label: "Apps",     prefix: "@" }
    ]

    readonly property var kanjiWs: ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

    FileView {
        id: presetsFile
        path: Quickshell.env("HOME") + "/.config/quickshell/presets.json"
        watchChanges: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (presetsFile.text() || "").trim();
            if (!raw) { searchRoot.presetsData = ({}); return; }
            try {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object") searchRoot.presetsData = parsed;
            } catch (e) {}
        }
    }

    Process { id: actionProc; command: [] }

    function _expandHome(p) {
        const s = String(p || "");
        if (s === "~") return Quickshell.env("HOME") || "";
        if (s.indexOf("~/") === 0) return (Quickshell.env("HOME") || "") + s.slice(1);
        return s;
    }

    function _escapeHtml(s) {
        return String(s || "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;");
    }

    // Scores a fuzzy subsequence match against text, returning score and indices.
    function _fuzzyScore(query, text) {
        if (!query) return { score: 1, indices: [] };
        const q = query.toLowerCase();
        const t = String(text || "");
        const tl = t.toLowerCase();
        if (tl === q) {
            const idx = [];
            for (let i = 0; i < t.length; i++) idx.push(i);
            return { score: 500, indices: idx };
        }
        const subPos = tl.indexOf(q);
        if (subPos === 0) {
            const idx = [];
            for (let i = 0; i < q.length; i++) idx.push(i);
            return { score: 360 - Math.min(60, t.length), indices: idx };
        }
        let qi = 0;
        let score = 0;
        let streak = 0;
        let lastMatch = -2;
        const indices = [];
        for (let ti = 0; ti < tl.length && qi < q.length; ti++) {
            if (tl[ti] === q[qi]) {
                indices.push(ti);
                score += 12;
                if (ti === lastMatch + 1) {
                    streak += 1;
                    score += 16 + streak * 4;
                } else {
                    streak = 0;
                }
                if (ti === 0 || " /-_›:.".indexOf(tl[ti - 1]) !== -1) score += 24;
                if (ti < t.length && t[ti] >= "A" && t[ti] <= "Z") score += 8;
                lastMatch = ti;
                qi += 1;
            }
        }
        if (qi < q.length) return null;
        if (subPos > 0) score += 60;
        score -= Math.min(40, indices[0] * 2);
        score -= Math.min(30, Math.floor((t.length - q.length) / 3));
        return { score: Math.max(1, score), indices: indices };
    }

    function _highlightLabel(label, indices, accentHex) {
        const s = String(label || "");
        if (!indices || indices.length === 0) return _escapeHtml(s);
        const set = {};
        for (let i = 0; i < indices.length; i++) set[indices[i]] = true;
        let out = "";
        let inMark = false;
        for (let i = 0; i < s.length; i++) {
            const ch = _escapeHtml(s[i]);
            if (set[i]) {
                if (!inMark) {
                    out += "<b style='color:" + accentHex + "'>";
                    inMark = true;
                }
                out += ch;
            } else {
                if (inMark) {
                    out += "</b>";
                    inMark = false;
                }
                out += ch;
            }
        }
        if (inMark) out += "</b>";
        return out;
    }

    function _buildCatalog() {
        const items = [];
        const targetScr = (searchRoot.panel && searchRoot.panel.screen) ? searchRoot.panel.screen : root.mainScreen;
        const barStyle = root.barLayout ? root.barLayout.barStyle : "hug";
        const wallFit = root.barLayout ? root.barLayout.wallpaperFit : "cover";
        const barPos = (root.barLayout && targetScr) ? root.barLayout.positionFor(targetScr.name) : "top";
        const activeWs = (root.ws && targetScr && root.ws.byScreen) ? root.ws.byScreen[targetScr.name] : -1;
        const curScheme = (root.vibe && root.vibe.matugenActive) ? root.vibe.matugenScheme : "";

        const panelTargets = [
            { label: "Appearance & Style",     crumb: "Control Panel › Appearance", icon: "palette",            sec: "appearance",    sub: "appearance", kw: "bar style corners visualizer layout preset" },
            { label: "Theme & Matugen Picker", crumb: "Control Panel › Appearance", icon: "color_lens",         sec: "appearance",    sub: "theme",      kw: "matugen vibe colors palette scheme dark light" },
            { label: "Wallpaper Browser",      crumb: "Control Panel › Appearance", icon: "wallpaper",          sec: "appearance",    sub: "wallpaper",  kw: "background image fit cover smart gif video" },
            { label: "Display Settings",       crumb: "Control Panel › Appearance", icon: "monitor",            sec: "appearance",    sub: "display",    kw: "monitors resolution refresh rate scale gaming" },
            { label: "Audio & Equalizer",      crumb: "Control Panel › System",     icon: "volume_up",          sec: "audio",         sub: "",           kw: "volume sound output mic easyeffects eq lockscreen audio" },
            { label: "Network, Wi-Fi & BT",    crumb: "Control Panel › System",     icon: "wifi",               sec: "connections",   sub: "",           kw: "connections ethernet bluetooth vpn internet" },
            { label: "Workspaces Overview",    crumb: "Control Panel › System",     icon: "workspaces",         sec: "spaces",        sub: "",           kw: "spaces desktop monitors windows" },
            { label: "System Usage & Procs",   crumb: "Control Panel › System",     icon: "monitoring",         sec: "usage",         sub: "",           kw: "cpu ram memory gpu temps disk processes" },
            { label: "Notifications & DND",    crumb: "Control Panel › System",     icon: "notifications",      sec: "notifications", sub: "",           kw: "alerts history do not disturb systemd discord ai export log" },
            { label: "Clipboard History",      crumb: "Control Panel › System",     icon: "content_paste",      sec: "clipboard",     sub: "",           kw: "cliphist copy paste" },
            { label: "Language & Input (IME)", crumb: "Control Panel › System",     icon: "translate",          sec: "ime",           sub: "",           kw: "fcitx keyboard japanese chinese english" },
            { label: "Weather & Forecast",     crumb: "Control Panel › System",     icon: "partly_cloudy_day",  sec: "weather",       sub: "",           kw: "hourly rain temperature" },
            { label: "Running Windows",        crumb: "Control Panel › System",     icon: "grid_view",          sec: "windowmanager", sub: "",           kw: "window manager close focus kill" },
            { label: "Calendar",               crumb: "Control Panel › System",     icon: "calendar_month",     sec: "calendar",      sub: "",           kw: "date month week iso today year" },
            { label: "Time & Location",        crumb: "Control Panel › System",     icon: "schedule",           sec: "timelocation",  sub: "",           kw: "clock 24h coordinates city units" },
            { label: "Keybinds Cheatsheet",    crumb: "Control Panel › System",     icon: "keyboard",           sec: "keybinds",      sub: "",           kw: "shortcuts hotkeys bindings" },
            { label: "Power & Session",        crumb: "Control Panel › System",     icon: "power_settings_new", sec: "power",         sub: "",           kw: "profile battery suspend reboot shutdown" },
            { label: "Profile & Avatar",       crumb: "Control Panel › System",     icon: "account_circle",     sec: "profile",       sub: "",           kw: "user nickname avatar system info" },
            { label: "App Drawer",             crumb: "Control Panel › Apps",       icon: "apps",               sec: "appdrawer",     sub: "",           kw: "applications launcher" }
        ];
        for (let i = 0; i < panelTargets.length; i++) {
            const t = panelTargets[i];
            items.push({
                id: "sec:" + t.sec + ":" + t.sub, category: "settings",
                label: t.label, breadcrumb: t.crumb, keywords: t.kw,
                icon: t.icon, appEntry: null, active: false, swatch: "",
                priority: 80, kind: "section", sectionId: t.sec, subTab: t.sub
            });
        }

        const pMap = searchRoot.presetsData || {};
        const pNames = Object.keys(pMap).sort();
        for (let i = 0; i < pNames.length; i++) {
            const name = pNames[i];
            const p = pMap[name];
            if (!p || typeof p !== "object") continue;
            const schemeLbl = String(p.matugenScheme || "preset").replace(/^scheme-/, "");
            const modeLbl = p.matugenMode || "dark";
            items.push({
                id: "preset:" + name, category: "themes",
                label: name, breadcrumb: "Themes › Curated Preset (" + schemeLbl + " · " + modeLbl + ")",
                keywords: "theme preset matugen wallpaper " + schemeLbl + " " + modeLbl,
                icon: "auto_awesome", appEntry: null, active: false, swatch: p.previewAccent || "",
                priority: 90, kind: "preset", presetName: name
            });
        }

        const schemes = [
            { id: "scheme-vibrant",     label: "Matugen: Vibrant"     },
            { id: "scheme-tonal-spot",  label: "Matugen: Tonal Spot"  },
            { id: "scheme-fidelity",    label: "Matugen: Fidelity"    },
            { id: "scheme-expressive",  label: "Matugen: Expressive"  },
            { id: "scheme-monochrome",  label: "Matugen: Monochrome"  }
        ];
        for (let i = 0; i < schemes.length; i++) {
            const sc = schemes[i];
            items.push({
                id: "scheme:" + sc.id, category: "themes",
                label: sc.label, breadcrumb: "Themes › Material 3 Scheme",
                keywords: "matugen color palette scheme material",
                icon: "palette", appEntry: null, active: curScheme === sc.id, swatch: "",
                priority: 65, kind: "matugen_scheme", schemeId: sc.id
            });
        }
        items.push({
            id: "theme:disable-matugen", category: "themes",
            label: "Switch to Dynamic Vibe Mode", breadcrumb: "Themes › Weather & Time Vibe",
            keywords: "vibe disable matugen weather dynamic auto",
            icon: "wb_twilight", appEntry: null, active: root.vibe ? !root.vibe.matugenActive : false, swatch: "",
            priority: 72, kind: "cmd", cmd: [Quickshell.env("HOME") + "/.local/bin/matugen-theme", "disable"]
        });
        items.push({
            id: "theme:obsidian-sync", category: "themes",
            label: "Sync Obsidian Theme Now", breadcrumb: "Themes › Live Palette Sync",
            keywords: "obsidian vault css snippet theme matugen vibe colors",
            icon: "sync", appEntry: null, active: false, swatch: "",
            priority: 74, kind: "cmd", cmd: [Quickshell.env("HOME") + "/.local/bin/sync-obsidian-theme"]
        });

        items.push({
            id: "act:sharp-corners", category: "actions",
            label: root.sharpCorners ? "Use Rounded Corners" : "Use Sharp Corners",
            breadcrumb: "Actions › Style Toggle", keywords: "corners radius sharp rounded square",
            icon: "rounded_corner", appEntry: null, active: !!root.sharpCorners, swatch: "",
            priority: 82, kind: "toggle_corners"
        });
        items.push({
            id: "act:widget-edit", category: "actions",
            label: "Toggle Desktop Widget Edit Mode", breadcrumb: "Actions › Desktop Widgets",
            keywords: "widgets drag unlock move layout", icon: "widgets",
            appEntry: null, active: false, swatch: "", priority: 82, kind: "toggle_widgets"
        });
        items.push({
            id: "act:screenshot", category: "actions",
            label: "Take Screenshot", breadcrumb: "Actions › Capture",
            keywords: "capture grim slurp screen region window", icon: "screenshot_monitor",
            appEntry: null, active: false, swatch: "", priority: 85, kind: "screenshot"
        });

        const fitModes = [
            { id: "smart",   label: "Wallpaper Fit: Smart"   },
            { id: "cover",   label: "Wallpaper Fit: Cover"   },
            { id: "fit",     label: "Wallpaper Fit: Fit"     },
            { id: "stretch", label: "Wallpaper Fit: Stretch" }
        ];
        for (let i = 0; i < fitModes.length; i++) {
            const f = fitModes[i];
            items.push({
                id: "fit:" + f.id, category: "actions", label: f.label,
                breadcrumb: "Actions › Wallpaper Scaling", keywords: "wallpaper resize scaling aspect ratio",
                icon: "aspect_ratio", appEntry: null, active: wallFit === f.id, swatch: "",
                priority: 60, kind: "wall_fit", value: f.id
            });
        }

        const barStyles = [
            { id: "islands", label: "Bar Style: Islands" },
            { id: "float",   label: "Bar Style: Float"   },
            { id: "hug",     label: "Bar Style: Hug"     },
            { id: "rect",    label: "Bar Style: Flat"    }
        ];
        for (let i = 0; i < barStyles.length; i++) {
            const b = barStyles[i];
            items.push({
                id: "bstyle:" + b.id, category: "actions", label: b.label,
                breadcrumb: "Actions › Top Bar", keywords: "bar style islands float hug flat",
                icon: "toolbar", appEntry: null, active: barStyle === b.id, swatch: "",
                priority: 58, kind: "bar_style", value: b.id
            });
        }

        const edges = ["top", "bottom", "left", "right"];
        for (let i = 0; i < edges.length; i++) {
            const e = edges[i];
            const cap = e.charAt(0).toUpperCase() + e.slice(1);
            items.push({
                id: "bpos:" + e, category: "actions", label: "Bar Position: " + cap,
                breadcrumb: "Actions › Top Bar Edge", keywords: "bar position edge top bottom left right",
                icon: "dock_to_bottom", appEntry: null, active: barPos === e, swatch: "",
                priority: 52, kind: "bar_pos", value: e
            });
        }

        items.push({
            id: "media:toggle", category: "actions", label: "Media: Play / Pause",
            breadcrumb: "Actions › Media", keywords: "music spotify playerctl pause resume",
            icon: "play_arrow", appEntry: null, active: false, swatch: "", priority: 70,
            kind: "cmd", cmd: ["playerctl", "play-pause"]
        });
        items.push({
            id: "media:next", category: "actions", label: "Media: Next Track",
            breadcrumb: "Actions › Media", keywords: "music skip next song",
            icon: "skip_next", appEntry: null, active: false, swatch: "", priority: 64,
            kind: "cmd", cmd: ["playerctl", "next"]
        });
        items.push({
            id: "media:prev", category: "actions", label: "Media: Previous Track",
            breadcrumb: "Actions › Media", keywords: "music back previous song",
            icon: "skip_previous", appEntry: null, active: false, swatch: "", priority: 62,
            kind: "cmd", cmd: ["playerctl", "previous"]
        });
        items.push({
            id: "hypr:reload", category: "actions", label: "Reload Hyprland Config",
            breadcrumb: "Actions › Compositor", keywords: "hyprctl reload refresh config",
            icon: "refresh", appEntry: null, active: false, swatch: "", priority: 78,
            kind: "cmd", cmd: ["hyprctl", "reload"]
        });
        items.push({
            id: "hypr:dpms-off", category: "actions", label: "Turn Displays Off (DPMS)",
            breadcrumb: "Actions › Power", keywords: "monitors sleep screen blank dpms",
            icon: "desktop_access_disabled", appEntry: null, active: false, swatch: "", priority: 72,
            kind: "cmd", cmd: ["bash", "-c", "sleep 0.4 && hyprctl dispatch 'hl.dsp.dpms(\"off\")'"]
        });

        const powerActions = [
            { id: "lock",      label: "Lock Screen", icon: "lock",               kw: "lockscreen security", cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/lock.sh\""] },
            { id: "suspend",   label: "Suspend PC",  icon: "bedtime",            kw: "sleep s3",            cmd: ["bash", "-c", "systemctl suspend || systemctl suspend -i"] },
            { id: "hibernate", label: "Hibernate",   icon: "snooze",             kw: "s4 disk sleep",       cmd: ["bash", "-c", "systemctl hibernate || systemctl hibernate -i"] },
            { id: "logout",    label: "Log Out",     icon: "logout",             kw: "exit session uwsm",   cmd: ["bash", "-c", "uwsm check is-active >/dev/null 2>&1 && uwsm stop || hyprctl dispatch 'hl.dsp.exit()'"] },
            { id: "reboot",    label: "Reboot",      icon: "restart_alt",        kw: "restart system",      cmd: ["bash", "-c", "systemctl reboot || systemctl reboot -i"] },
            { id: "shutdown",  label: "Shutdown",    icon: "power_settings_new", kw: "poweroff halt",       cmd: ["bash", "-c", "systemctl poweroff || systemctl poweroff -i"] }
        ];
        for (let i = 0; i < powerActions.length; i++) {
            const pa = powerActions[i];
            items.push({
                id: "power:" + pa.id, category: "actions", label: pa.label,
                breadcrumb: "Actions › Power & Session", keywords: "power session " + pa.kw,
                icon: pa.icon, appEntry: null, active: false, swatch: "", priority: 76,
                kind: "power_confirm", powerAction: { icon: pa.icon, label: pa.label, cmd: pa.cmd }
            });
        }

        for (let w = 1; w <= 10; w++) {
            const k = kanjiWs[w - 1] || String(w);
            items.push({
                id: "ws:" + w, category: "actions",
                label: "Switch to Workspace " + w + " (" + k + ")",
                breadcrumb: "Actions › Workspaces", keywords: "ws workspace desktop " + w + " " + k,
                icon: "workspaces", appEntry: null, active: activeWs === w, swatch: "",
                priority: 48, kind: "workspace", wsId: w
            });
        }

        const apps = DesktopEntries.applications.values || [];
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if (!a || a.noDisplay) continue;
            items.push({
                id: "app:" + (a.id || a.name), category: "apps", label: a.name || "",
                breadcrumb: "Applications" + (a.genericName ? (" › " + a.genericName) : ""),
                keywords: (a.comment || "") + " " + (a.id || ""),
                icon: "", appEntry: a, active: false, swatch: "", priority: 55, kind: "app"
            });
        }
        return items;
    }

    readonly property var filteredResults: {
        if (!searchRoot.visible) return [];
        const raw = (searchRoot.queryText || "").trim();
        let cat = searchRoot.activeCategory;
        let q = raw;
        if (raw.length > 0) {
            const ch = raw[0];
            if (ch === ">") { cat = "actions"; q = raw.slice(1).trim(); }
            else if (ch === ":") { cat = "settings"; q = raw.slice(1).trim(); }
            else if (ch === "#") { cat = "themes"; q = raw.slice(1).trim(); }
            else if (ch === "@") { cat = "apps"; q = raw.slice(1).trim(); }
        }
        const catalog = searchRoot._buildCatalog();
        const scored = [];
        for (let i = 0; i < catalog.length; i++) {
            const item = catalog[i];
            if (cat !== "all" && item.category !== cat) continue;
            if (!q) {
                if (cat === "all" && item.kind === "workspace") continue;
                scored.push({ item: item, score: item.priority, indices: [] });
                continue;
            }
            const mLabel = searchRoot._fuzzyScore(q, item.label);
            const mCrumb = searchRoot._fuzzyScore(q, item.breadcrumb);
            const mKw = searchRoot._fuzzyScore(q, item.keywords);
            const mAll = (!mLabel && !mCrumb && !mKw)
                ? searchRoot._fuzzyScore(q, item.label + " " + item.breadcrumb + " " + item.keywords)
                : null;
            if (!mLabel && !mCrumb && !mKw && !mAll) continue;
            let best = 0;
            let indices = [];
            if (mLabel) { best = Math.max(best, mLabel.score * 2 + 120); indices = mLabel.indices; }
            if (mCrumb) best = Math.max(best, Math.round(mCrumb.score * 1.1));
            if (mKw) best = Math.max(best, Math.round(mKw.score * 0.9));
            if (mAll) best = Math.max(best, Math.round(mAll.score * 0.7));
            scored.push({ item: item, score: best + Math.floor(item.priority / 4), indices: indices });
        }
        scored.sort((a, b) => (b.score - a.score) || a.item.label.localeCompare(b.item.label));
        return scored.slice(0, 60);
    }

    onQueryTextChanged: resultsList.currentIndex = 0
    onActiveCategoryChanged: resultsList.currentIndex = 0

    function moveSelection(delta) {
        if (resultsList.count <= 0) return;
        resultsList.currentIndex = (resultsList.currentIndex + delta + resultsList.count) % resultsList.count;
        resultsList.positionViewAtIndex(resultsList.currentIndex, ListView.Contain);
    }

    function cycleCategory(step) {
        let idx = 0;
        for (let i = 0; i < categories.length; i++) {
            if (categories[i].id === activeCategory) { idx = i; break; }
        }
        activeCategory = categories[(idx + step + categories.length) % categories.length].id;
    }

    function runCurrent() {
        const res = searchRoot.filteredResults;
        if (res.length > 0 && res[resultsList.currentIndex]) {
            executeEntry(res[resultsList.currentIndex]);
        }
    }

    function _applyPreset(name) {
        const p = presetsData && presetsData[name];
        if (!p) return;
        if (p.wallpaperFit && root.barLayout) root.barLayout.setWallpaperFit(p.wallpaperFit);
        const bin = Quickshell.env("HOME") + "/.local/bin/matugen-theme";
        const expandedWs = {};
        if (p.workspaceWallpapers && typeof p.workspaceWallpapers === "object") {
            const keys = Object.keys(p.workspaceWallpapers);
            for (let i = 0; i < keys.length; i++) {
                expandedWs[keys[i]] = _expandHome(p.workspaceWallpapers[keys[i]]);
            }
        }
        const wsJson = Object.keys(expandedWs).length > 0 ? JSON.stringify(expandedWs) : "";
        const scheme = p.matugenScheme || "scheme-tonal-spot";
        const mode = p.matugenMode || "dark";
        const wpArg = p.matugenWallpaper ? _expandHome(p.matugenWallpaper) : "";
        actionProc.running = false;
        actionProc.command = [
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
        actionProc.running = true;
    }

    // Executes the chosen search result inside or alongside ControlPanel.
    function executeEntry(entry) {
        if (!entry || !entry.item) return;
        const it = entry.item;
        const targetScr = (searchRoot.panel && searchRoot.panel.screen) ? searchRoot.panel.screen : root.mainScreen;

        if (it.kind === "section" && searchRoot.panel) {
            searchRoot.panel.activeSection = it.sectionId;
            if (it.sectionId === "appearance" && it.subTab) {
                searchRoot.panel.appearanceTab = it.subTab;
            }
            searchRoot.panel.clearSearch();
            return;
        }
        if (it.kind === "app" && it.appEntry) {
            it.appEntry.execute();
            if (searchRoot.panel) searchRoot.panel.closeWithoutRevert();
            return;
        }
        if (it.kind === "power_confirm" && it.powerAction) {
            if (searchRoot.panel) searchRoot.panel.closeWithoutRevert();
            root.powerConfirmPending = it.powerAction;
            root.powerConfirmOpen = true;
            return;
        }
        if (it.kind === "screenshot") {
            if (searchRoot.panel) searchRoot.panel.closeWithoutRevert();
            root.openScreenshotOn(targetScr);
            return;
        }
        if (it.kind === "preset") {
            _applyPreset(it.presetName);
            if (searchRoot.panel) searchRoot.panel.clearSearch();
        } else if (it.kind === "matugen_scheme") {
            const bin = Quickshell.env("HOME") + "/.local/bin/matugen-theme";
            const mode = (root.vibe && root.vibe.matugenMode === "light") ? "light" : "dark";
            actionProc.running = false;
            actionProc.command = [bin, "apply", "--scheme", it.schemeId, "--mode", mode];
            actionProc.running = true;
            if (searchRoot.panel) searchRoot.panel.clearSearch();
        } else if (it.kind === "toggle_corners") {
            root.sharpCorners = !root.sharpCorners;
            if (searchRoot.panel) {
                searchRoot.panel._origSharpCorners = root.sharpCorners;
                searchRoot.panel.draftSharpCorners = root.sharpCorners;
            }
        } else if (it.kind === "toggle_widgets") {
            const ws = (root.ws && targetScr) ? root.ws.byScreen[targetScr.name] : undefined;
            root.toggleWorkspaceLock(ws);
            if (searchRoot.panel) searchRoot.panel.closeWithoutRevert();
        } else if (it.kind === "wall_fit" && root.barLayout) {
            root.barLayout.setWallpaperFit(it.value);
            if (searchRoot.panel) {
                searchRoot.panel._origWallpaperFit = it.value;
                searchRoot.panel.draftWallpaperFit = it.value;
            }
        } else if (it.kind === "bar_style" && root.barLayout) {
            root.barLayout.setBarStyle(it.value);
            if (searchRoot.panel) {
                searchRoot.panel._origBarStyle = it.value;
                searchRoot.panel.draftBarStyle = it.value;
            }
        } else if (it.kind === "bar_pos" && root.barLayout && targetScr) {
            root.barLayout.setPositionFor(targetScr.name, it.value);
            if (searchRoot.panel) {
                searchRoot.panel._origBarPosition = it.value;
                searchRoot.panel.draftBarPosition = it.value;
            }
        } else if (it.kind === "workspace") {
            actionProc.running = false;
            actionProc.command = ["hyprctl", "dispatch", "hl.dsp.focus({workspace = " + it.wsId + "})"];
            actionProc.running = true;
            if (searchRoot.panel) searchRoot.panel.closeWithoutRevert();
        } else if (it.kind === "cmd" && it.cmd) {
            actionProc.running = false;
            actionProc.command = it.cmd;
            actionProc.running = true;
            if (searchRoot.panel) searchRoot.panel.clearSearch();
        }
    }

    // Category filter pills + keyboard hint row
    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(5 / searchRoot.screenScale)

        Repeater {
            model: searchRoot.categories
            delegate: Rectangle {
                id: catPill
                required property var modelData
                readonly property bool sel: searchRoot.activeCategory === modelData.id
                Layout.preferredHeight: Math.round(24 / searchRoot.screenScale)
                implicitWidth: catRow.implicitWidth + Math.round(14 / searchRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(7 / searchRoot.screenScale)
                color: sel
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                    : (catHov.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.04))
                border.width: 1
                border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)

                RowLayout {
                    id: catRow
                    anchors.centerIn: parent
                    spacing: Math.round(3 / searchRoot.screenScale)
                    Text {
                        visible: catPill.modelData.prefix !== ""
                        text: catPill.modelData.prefix
                        font.pixelSize: Math.round(10 / searchRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    Text {
                        text: catPill.modelData.label
                        font.pixelSize: Math.round(10 / searchRoot.screenScale)
                        font.weight: catPill.sel ? Font.DemiBold : Font.Normal
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: catPill.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }
                }
                HoverHandler { id: catHov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        searchRoot.activeCategory = catPill.modelData.id;
                        if (searchRoot.panel) searchRoot.panel.focusSearchInput();
                    }
                }
            }
        }

        Item { Layout.fillWidth: true }

        Text {
            text: searchRoot.filteredResults.length + " hits · Tab"
            font.pixelSize: Math.round(10 / searchRoot.screenScale)
            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
        }
    }

    // Ranked fuzzy-search results list
    ListView {
        id: resultsList
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Math.round(4 / searchRoot.screenScale)
        boundsBehavior: Flickable.StopAtBounds

        model: ScriptModel {
            values: searchRoot.filteredResults
        }

        delegate: Rectangle {
            id: rowRect
            required property var modelData
            required property int index
            readonly property bool sel: resultsList.currentIndex === index
            readonly property var itemObj: modelData.item
            readonly property string accentHex: root.vibe ? String(root.vibe.accent) : "#8EA6FF"

            width: resultsList.width
            implicitHeight: Math.round(44 / searchRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(9 / searchRoot.screenScale)
            color: sel
                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                : Qt.rgba(1, 1, 1, 0.035)
            border.width: sel ? 1 : 0
            border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.55) : Qt.rgba(0.55, 0.65, 1.0, 0.55)
            Behavior on color { ColorAnimation { duration: 90 } }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: Math.round(10 / searchRoot.screenScale)
                    rightMargin: Math.round(10 / searchRoot.screenScale)
                }
                spacing: Math.round(9 / searchRoot.screenScale)

                Item {
                    Layout.preferredWidth: Math.round(22 / searchRoot.screenScale)
                    Layout.preferredHeight: Math.round(22 / searchRoot.screenScale)

                    IconImage {
                        anchors.centerIn: parent
                        visible: rowRect.itemObj.appEntry !== null
                        source: rowRect.itemObj.appEntry ? Quickshell.iconPath(rowRect.itemObj.appEntry.icon, true) : ""
                        implicitSize: Math.round(20 / searchRoot.screenScale)
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        visible: rowRect.itemObj.appEntry === null && rowRect.itemObj.swatch !== ""
                        width: Math.round(15 / searchRoot.screenScale)
                        height: Math.round(15 / searchRoot.screenScale)
                        radius: width / 2
                        color: rowRect.itemObj.swatch || "#8EA6FF"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.35)
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: rowRect.itemObj.appEntry === null && rowRect.itemObj.swatch === ""
                        icon: rowRect.itemObj.icon || "bolt"
                        font.pixelSize: Math.round(17 / searchRoot.screenScale)
                        color: rowRect.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.StyledText
                        text: searchRoot._highlightLabel(rowRect.itemObj.label, rowRect.modelData.indices, rowRect.accentHex)
                        font.pixelSize: Math.round(12 / searchRoot.screenScale)
                        font.weight: rowRect.sel ? Font.DemiBold : Font.Medium
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: rowRect.itemObj.breadcrumb
                        font.pixelSize: Math.round(10 / searchRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        elide: Text.ElideRight
                    }
                }

                Icon {
                    visible: !!rowRect.itemObj.active
                    icon: "check_circle"
                    font.pixelSize: Math.round(15 / searchRoot.screenScale)
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }

                Rectangle {
                    Layout.preferredHeight: Math.round(18 / searchRoot.screenScale)
                    implicitWidth: badgeText.implicitWidth + Math.round(10 / searchRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(5 / searchRoot.screenScale)
                    color: Qt.rgba(1, 1, 1, 0.06)
                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: rowRect.itemObj.category.toUpperCase()
                        font.pixelSize: Math.round(8 / searchRoot.screenScale)
                        font.bold: true
                        font.letterSpacing: 0.7
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: rowRect.sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: resultsList.currentIndex = rowRect.index
                onClicked: searchRoot.executeEntry(rowRect.modelData)
            }
        }
    }
}
