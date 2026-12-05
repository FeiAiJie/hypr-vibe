import QtQuick
import Quickshell
import Quickshell.Io

// Manages widget.json layout, workspace bindings, and drag persistence.
Item {
    id: layoutRoot

    readonly property string configPath: Quickshell.env("HOME") + "/.config/quickshell/widget.json"

    readonly property var defaultConfig: ({
        "gap": 16,
        "ringSpacing": 300,
        "order": [
            "system-usage", "system-temps", "system-storage", "now-playing",
            "time", "calendar", "weather", "archnote", "app-usage",
            "calculator", "coffee-timer", "network-status", "flashcard",
            "lyrics", "quick-toggles"
        ],
        "workspaces": {}
    })

    property var config: defaultConfig
    property bool hasLoadedRealConfig: false
    property string _lastWrittenJson: ""

    // Merges missing default or workspace-bound widget IDs into order.
    function _normalizeConfig(parsed) {
        const cfg = parsed && typeof parsed === "object" ? parsed : JSON.parse(JSON.stringify(defaultConfig));
        const order = Array.isArray(cfg.order) ? cfg.order.slice() : [];
        const seen = {};
        for (let i = 0; i < order.length; i++) seen[order[i]] = true;
        const defaults = defaultConfig.order;
        for (let j = 0; j < defaults.length; j++) {
            if (!seen[defaults[j]]) {
                order.push(defaults[j]);
                seen[defaults[j]] = true;
            }
        }
        if (cfg.workspaces && typeof cfg.workspaces === "object") {
            const keys = Object.keys(cfg.workspaces);
            for (let k = 0; k < keys.length; k++) {
                if (!seen[keys[k]]) {
                    order.push(keys[k]);
                    seen[keys[k]] = true;
                }
            }
        }
        cfg.order = order;
        return cfg;
    }

    // Atomically persists updated config to widget.json via FileView.
    function _persistConfig(newConfig) {
        const normalized = _normalizeConfig(newConfig);
        config = normalized;
        hasLoadedRealConfig = true;
        const json = JSON.stringify(normalized, null, 4);
        _lastWrittenJson = json.trim();
        configFile.setText(json);
    }

    // Returns widget IDs enabled on the given screen's active workspace.
    function orderFor(screen) {
        if (!screen) return [];
        const order = (config && config.order) || [];
        const result = [];
        for (let i = 0; i < order.length; i++) {
            if (isEnabledForWorkspace(order[i], screen)) result.push(order[i]);
        }
        return result;
    }

    // Returns the list of workspace IDs bound to a widget.
    function workspaceBindingFor(id) {
        const map = (config && config.workspaces) || {};
        return map[id] || [];
    }

    // Checks whether a widget is enabled on the screen's active workspace.
    function isEnabledForWorkspace(id, screen) {
        if (!screen || !root.ws) return false;
        const active = root.ws.byScreen[screen.name];
        if (active === undefined) return false;
        return workspaceBindingFor(id).indexOf(active) >= 0;
    }

    function isEnabledFor(id, screen) {
        return isEnabledForWorkspace(id, screen);
    }

    // Saves a widget's workspace binding list to widget.json.
    function setWorkspaceBinding(id, workspaceList) {
        const newConfig = JSON.parse(JSON.stringify(config));
        if (!newConfig.workspaces) newConfig.workspaces = {};
        if (!workspaceList || workspaceList.length === 0) {
            delete newConfig.workspaces[id];
        } else {
            newConfig.workspaces[id] = workspaceList;
        }
        _persistConfig(newConfig);
    }

    // Binds a widget to the active workspace on the given screen.
    function addToCurrentWorkspace(id, screen) {
        if (!screen || !root.ws) return;
        const active = root.ws.byScreen[screen.name];
        if (active === undefined) return;
        const current = workspaceBindingFor(id).slice();
        if (current.indexOf(active) < 0) {
            current.push(active);
            setWorkspaceBinding(id, current);
        }
    }

    // Removes a widget from the active workspace on the given screen.
    function removeFromCurrentWorkspace(id, screen) {
        if (!screen || !root.ws) return;
        const active = root.ws.byScreen[screen.name];
        if (active === undefined) return;
        const current = workspaceBindingFor(id).slice();
        const idx = current.indexOf(active);
        if (idx >= 0) {
            current.splice(idx, 1);
            setWorkspaceBinding(id, current);
        }
    }

    // Returns the configured gauge column count for a widget.
    function columnsFor(id, fallback) {
        const map = (config && config.columns) || {};
        return map[id] !== undefined ? map[id] : fallback;
    }

    // Persists a widget's gauge column count to widget.json.
    function setColumns(id, n) {
        const newConfig = JSON.parse(JSON.stringify(config));
        if (!newConfig.columns) newConfig.columns = {};
        newConfig.columns[id] = n;
        _persistConfig(newConfig);
    }

    // Builds a screen-scoped lookup key for live widget geometry.
    function _screenKey(id, screen) {
        return (screen ? screen.name : "") + "::" + id;
    }

    // Stores measured widget card dimensions for ring spacing and collisions.
    property var sizes: ({})
    function registerSize(id, screen, w, h) {
        if (!screen) return;
        const key = _screenKey(id, screen);
        const prev = sizes[key];
        if (prev && prev.w === w && prev.h === h) return;
        const copy = Object.assign({}, sizes);
        copy[key] = { w: w, h: h };
        copy[id] = { w: w, h: h };
        sizes = copy;
    }
    function sizeEntryFor(id, screen) {
        if (screen) {
            const scoped = sizes[_screenKey(id, screen)];
            if (scoped) return scoped;
        }
        return sizes[id] || fallbackSize;
    }
    readonly property var fallbackSize: ({ w: 300, h: 200 })

    // Tracks live screen centers of mounted widgets per monitor.
    property var livePositions: ({})
    function registerPosition(id, screen, cx, cy) {
        if (!screen) return;
        const key = _screenKey(id, screen);
        const prev = livePositions[key];
        if (prev && prev.cx === cx && prev.cy === cy) return;
        const copy = Object.assign({}, livePositions);
        copy[key] = { cx: cx, cy: cy };
        livePositions = copy;
    }
    function unregisterPosition(id, screen) {
        if (!screen) return;
        const key = _screenKey(id, screen);
        if (livePositions[key] === undefined) return;
        const copy = Object.assign({}, livePositions);
        delete copy[key];
        livePositions = copy;
    }
    function positionEntryFor(id, screen) {
        return screen ? (livePositions[_screenKey(id, screen)] || null) : null;
    }

    // Resolves a manually saved fractional screen center for a widget.
    function overridePositionFor(id, screen) {
        const overrides = (config && config.positions) || {};
        const o = overrides[id];
        if (!o) return null;
        const barHeight = root.barHeightFor ? root.barHeightFor(screen) : 34;
        const gap = (config && config.gap !== undefined) ? config.gap : 16;
        return {
            cx: o.cxFrac * screen.width,
            cy: Math.max(barHeight + gap, o.cyFrac * screen.height)
        };
    }

    function rectFor(point, size) {
        return { x: point.cx - size.w / 2, y: point.cy - size.h / 2, w: size.w, h: size.h };
    }

    function rectsOverlap(a, b) {
        return a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y;
    }

    // Computes non-overlapping centers for all widgets active on a screen.
    function computeAllPositions(screen) {
        const order = orderFor(screen);
        const gap = (config && config.gap !== undefined) ? config.gap : 16;
        const ringSpacing = (config && config.ringSpacing !== undefined) ? config.ringSpacing : 300;
        const barHeight = root.barHeightFor ? root.barHeightFor(screen) : 34;
        const baseCx = screen.width / 2;
        const baseCy = barHeight + (screen.height - barHeight) / 2;

        const result = {};
        const placed = [];

        // Pass 1 places widgets with explicit saved screen coordinates.
        for (let i = 0; i < order.length; i++) {
            const oid = order[i];
            const ov = overridePositionFor(oid, screen);
            if (!ov) continue;
            result[oid] = ov;
            placed.push(rectFor(ov, sizeEntryFor(oid, screen)));
        }

        // Pass 2 places remaining widgets outward from center avoiding overlap.
        for (let j = 0; j < order.length; j++) {
            const id = order[j];
            if (result[id] !== undefined) continue;

            const size = sizeEntryFor(id, screen);
            let cx = baseCx, cy = baseCy;
            let direction = -1;

            if (j > 0) {
                const ring = Math.ceil(j / 4);
                direction = (j - 1) % 4;
                let offset;
                if (ring === 1) {
                    const centerId = order[0];
                    const centerSize = sizeEntryFor(centerId, screen);
                    offset = (direction === 0 || direction === 1)
                        ? centerSize.w / 2 + gap + size.w / 2
                        : centerSize.h / 2 + gap + size.h / 2;
                } else {
                    offset = ring * ringSpacing;
                }
                if (direction === 0) cx += offset;
                else if (direction === 1) cx -= offset;
                else if (direction === 2) cy += offset;
                else cy -= offset;
            }

            // Nudges outward along the placement axis until clear of siblings.
            let guard = 0;
            while (guard < 60 && direction >= 0) {
                const rect = rectFor({ cx: cx, cy: cy }, size);
                let collides = false;
                for (let p = 0; p < placed.length; p++) {
                    if (rectsOverlap(rect, placed[p])) { collides = true; break; }
                }
                if (!collides) break;
                const step = gap + 24;
                if (direction === 0) cx += step;
                else if (direction === 1) cx -= step;
                else if (direction === 2) cy += step;
                else cy -= step;
                guard++;
            }

            result[id] = { cx: cx, cy: cy };
            placed.push(rectFor({ cx: cx, cy: cy }, size));
        }

        return result;
    }

    // Returns the resolved screen-space center for one enabled widget.
    function positionFor(id, screen) {
        if (!screen) return null;
        if (!isEnabledForWorkspace(id, screen)) return null;
        const all = computeAllPositions(screen);
        if (all[id] !== undefined) return all[id];
        return overridePositionFor(id, screen);
    }

    // Clamps a dragged widget rectangle inside the usable screen margins.
    function clampToScreenBounds(screen, left, top, w, h) {
        const barHeight = root.barHeightFor ? root.barHeightFor(screen) : 34;
        const gap = (config && config.gap !== undefined) ? config.gap : 16;
        const minX = gap, minY = barHeight + gap;
        const maxX = screen.width - w - gap, maxY = screen.height - h - gap;
        return {
            left: Math.round(Math.max(minX, Math.min(maxX, left))),
            top: Math.round(Math.max(minY, Math.min(maxY, top)))
        };
    }

    // Tracks sticky collision-resolution axis per dragged-neighbor pair.
    readonly property var _axisChoiceSticky: ({})
    function clearAxisChoice(id) {
        const prefix = id + "::";
        for (const key in _axisChoiceSticky) {
            if (key.indexOf(prefix) === 0) delete _axisChoiceSticky[key];
        }
    }

    // Resolves drag coordinates against screen bounds and sibling widgets.
    function resolveDragPosition(id, screen, newLeft, newTop, w, h) {
        const gap = (config && config.gap !== undefined) ? config.gap : 16;
        let left = newLeft, top = newTop;

        let guard = 0, movedThisPass = true;
        while (movedThisPass && guard < 30) {
            movedThisPass = false;
            guard++;

            const bounded = clampToScreenBounds(screen, left, top, w, h);
            if (bounded.left !== left || bounded.top !== top) {
                left = bounded.left;
                top = bounded.top;
                movedThisPass = true;
            }

            const activeIds = orderFor(screen);
            for (let idx = 0; idx < activeIds.length; idx++) {
                const otherId = activeIds[idx];
                if (otherId === id) continue;
                const otherPos = positionEntryFor(otherId, screen);
                if (!otherPos) continue;
                const otherSize = sizeEntryFor(otherId, screen);
                const other = rectFor(otherPos, otherSize);
                const key = id + "::" + otherId;

                const inflatedX = left - gap, inflatedY = top - gap;
                const inflatedW = w + gap * 2, inflatedH = h + gap * 2;
                const overlapX = Math.min(inflatedX + inflatedW, other.x + other.w) - Math.max(inflatedX, other.x);
                const overlapY = Math.min(inflatedY + inflatedH, other.y + other.h) - Math.max(inflatedY, other.y);
                if (overlapX <= 0 || overlapY <= 0) {
                    if (_axisChoiceSticky[key] !== undefined) {
                        delete _axisChoiceSticky[key];
                    }
                    continue;
                }

                let chosenAxis = _axisChoiceSticky[key];
                if (chosenAxis === undefined) {
                    chosenAxis = overlapX < overlapY ? "x" : "y";
                    _axisChoiceSticky[key] = chosenAxis;
                }

                const myCenterX = left + w / 2, otherCenterX = other.x + other.w / 2;
                const myCenterY = top + h / 2, otherCenterY = other.y + other.h / 2;
                if (chosenAxis === "x") {
                    left = (myCenterX < otherCenterX) ? (other.x - gap - w) : (other.x + other.w + gap);
                } else {
                    top = (myCenterY < otherCenterY) ? (other.y - gap - h) : (other.y + other.h + gap);
                }
                movedThisPass = true;
            }
        }

        return clampToScreenBounds(screen, Math.round(left), Math.round(top), w, h);
    }

    // Saves a dragged widget's fractional center to widget.json.
    function savePosition(id, cxFrac, cyFrac) {
        const newConfig = JSON.parse(JSON.stringify(config));
        if (!newConfig.positions) newConfig.positions = {};
        newConfig.positions[id] = { cxFrac: cxFrac, cyFrac: cyFrac };
        _persistConfig(newConfig);
    }

    // Applies a named desktop widget arrangement preset to the active workspace with smooth shifting.
    function applyWidgetPreset(presetId, screen) {
        if (!screen || !root.ws) return;
        const active = root.ws.byScreen[screen.name];
        if (active === undefined) return;
        const newConfig = JSON.parse(JSON.stringify(config));
        if (!newConfig.workspaces) newConfig.workspaces = {};
        if (!newConfig.positions) newConfig.positions = {};

        const allIds = (newConfig.order || defaultConfig.order).slice();
        function setWsMembers(memberIds) {
            for (let i = 0; i < allIds.length; i++) {
                const id = allIds[i];
                const cur = (newConfig.workspaces[id] || []).filter(w => w !== active);
                if (memberIds.indexOf(id) >= 0) cur.push(active);
                if (cur.length > 0) newConfig.workspaces[id] = cur;
                else delete newConfig.workspaces[id];
            }
        }

        if (presetId === "clean") {
            setWsMembers([]);
        } else if (presetId === "minimal") {
            setWsMembers(["time", "weather", "now-playing"]);
            newConfig.positions["time"] = { cxFrac: 0.50, cyFrac: 0.18 };
            newConfig.positions["weather"] = { cxFrac: 0.12, cyFrac: 0.22 };
            newConfig.positions["now-playing"] = { cxFrac: 0.50, cyFrac: 0.54 };
        } else if (presetId === "dashboard") {
            if (!newConfig.columns) newConfig.columns = {};
            newConfig.columns["system-usage"] = 2;
            newConfig.columns["system-temps"] = 2;
            setWsMembers(["time", "weather", "quick-toggles", "now-playing", "lyrics", "system-usage", "system-temps", "calendar"]);
            // Clean 3-column non-overlapping layout tuned for 16:9 and 21:9 screens
            newConfig.positions["weather"]       = { cxFrac: 0.11, cyFrac: 0.20 };
            newConfig.positions["quick-toggles"] = { cxFrac: 0.11, cyFrac: 0.50 };
            newConfig.positions["calendar"]      = { cxFrac: 0.12, cyFrac: 0.80 };
            newConfig.positions["time"]          = { cxFrac: 0.50, cyFrac: 0.16 };
            newConfig.positions["now-playing"]   = { cxFrac: 0.50, cyFrac: 0.49 };
            newConfig.positions["lyrics"]        = { cxFrac: 0.50, cyFrac: 0.80 };
            newConfig.positions["system-usage"]  = { cxFrac: 0.89, cyFrac: 0.26 };
            newConfig.positions["system-temps"]  = { cxFrac: 0.89, cyFrac: 0.64 };
        } else if (presetId === "reset") {
            newConfig.positions = {};
        } else {
            return;
        }
        _persistConfig(newConfig);
    }

    // Parses external widget.json edits while ignoring self-write echoes.
    function _applyLoadedConfig(rawText) {
        const raw = (rawText || "").trim();
        if (!raw) {
            if (!layoutRoot.hasLoadedRealConfig) layoutRoot.config = layoutRoot.defaultConfig;
            return;
        }
        if (raw === layoutRoot._lastWrittenJson) return;
        try {
            layoutRoot.config = layoutRoot._normalizeConfig(JSON.parse(raw));
            layoutRoot.hasLoadedRealConfig = true;
        } catch (e) {
            if (!layoutRoot.hasLoadedRealConfig) {
                console.log("WidgetLayoutConfig: failed to parse " + layoutRoot.configPath + ": " + e);
                layoutRoot.config = layoutRoot.defaultConfig;
            }
        }
    }

    // Watches and atomically persists ~/.config/quickshell/widget.json.
    FileView {
        id: configFile
        path: layoutRoot.configPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: layoutRoot._applyLoadedConfig(configFile.text())
        onLoadFailed: {
            if (!layoutRoot.hasLoadedRealConfig) layoutRoot.config = layoutRoot.defaultConfig;
        }
    }
}
