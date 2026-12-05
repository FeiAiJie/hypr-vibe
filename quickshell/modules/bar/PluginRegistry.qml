import QtQuick
import Quickshell
import Quickshell.Io

// Discovers built-in and user plugin manifests and exposes bar widgets.
Scope {
    id: registry

    readonly property string builtinDir: Quickshell.shellDir + "/modules/bar/plugins"
    readonly property string userDir: Quickshell.env("HOME") + "/.config/quickshell/plugins"

    // Parsed manifests enriched with _dir and _source ("builtin" or "user").
    property var plugins: []

    readonly property var barWidgets: plugins.filter(p => p.kinds && p.kinds.includes("bar-widget"))

    // Resolves a safe plugin entry point path inside its manifest directory.
    function entryPointPath(plugin, kind) {
        if (!plugin || !plugin.entryPoints || !plugin.entryPoints[kind]) return "";
        const rel = String(plugin.entryPoints[kind]);
        if (rel.startsWith("/") || rel.split("/").indexOf("..") !== -1) return "";
        return plugin._dir + "/" + rel;
    }

    // Scans builtin and user plugin directories and collects valid manifests.
    Process {
        id: scanProc
        command: ["bash", "-c",
            "scan() { " +
            "  local src=\"$1\" base=\"$2\" f; " +
            "  [ -d \"$base\" ] || return 0; " +
            "  while IFS= read -r -d '' f; do " +
            "    jq -c --arg dir \"$(dirname \"$f\")\" --arg src \"$src\" " +
            "      '. + {_dir: $dir, _source: $src}' \"$f\" 2>/dev/null || true; " +
            "  done < <(find \"$base\" -maxdepth 2 -name manifest.json -print0 2>/dev/null); " +
            "}; " +
            "{ scan builtin \"$1\"; scan user \"$2\"; } | jq -s '.'",
            "_", registry.builtinDir, registry.userDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (!Array.isArray(parsed)) {
                        registry.plugins = [];
                        return;
                    }
                    // Deduplicates plugins by id with user precedence.
                    const byId = {};
                    const order = [];
                    for (let i = 0; i < parsed.length; i++) {
                        const p = parsed[i];
                        if (!p || typeof p !== "object" || !p.id) continue;
                        if (!(p.id in byId)) order.push(p.id);
                        byId[p.id] = p;
                    }
                    registry.plugins = order.map(id => byId[id]);
                } catch (e) {
                    console.log("PluginRegistry: failed to parse manifest scan output: " + e);
                    registry.plugins = [];
                }
            }
        }
    }

    Component.onCompleted: scanProc.running = true
}
