import QtQuick
import Quickshell
import Quickshell.Io

// Shared time format (12h/24h) and centralized weather/vibe location settings.
Scope {
    id: timeSettings

    readonly property string timeConfigPath: Quickshell.env("HOME") + "/.cache/time_settings.json"
    readonly property string weatherPrefsPath: Quickshell.env("HOME") + "/.cache/weather_display_prefs.json"
    readonly property string weatherConfPath: Quickshell.env("HOME") + "/.config/hypr/weather-vibes.conf"

    property bool use24Hour: true
    property string timezone: ""
    property string locationName: ""
    property string lat: ""
    property string lon: ""
    property string defaultVibe: "clear-night"

    // Weather display preferences (units & visible items).
    property string tempUnit: "both"        // "C", "F", or "both"
    property string windUnit: "kmh"         // "kmh" or "mph"
    property bool showFeelsLike: true
    property bool showHumidity: true
    property bool showWind: true
    property bool showUv: true
    property bool showSunTimes: true

    property bool searching: false
    property bool detecting: false
    property bool refreshingWeather: false
    property string statusMessage: ""
    property var searchResults: []

    property string _lastWrittenTimeJson: ""
    property string _lastWrittenWeatherPrefsJson: ""
    property string _lastWrittenWeatherConf: ""
    property bool _autoDetectAttempted: false

    // Formats a Date consistently as HH:MM:ss (24h) or HH:MM:ss AM/PM (12h).
    function formatTime(d) {
        const dt = d || new Date();
        let h = dt.getHours();
        let suffix = "";
        if (!timeSettings.use24Hour) {
            suffix = h >= 12 ? " PM" : " AM";
            h = h % 12;
            if (h === 0) h = 12;
        }
        const hh = String(h).padStart(2, "0");
        const mm = String(dt.getMinutes()).padStart(2, "0");
        const ss = String(dt.getSeconds()).padStart(2, "0");
        return hh + ":" + mm + ":" + ss + suffix;
    }

    // Formats just the HH:MM:ss digits without AM/PM suffix (for layouts with separate badge).
    function formatTimeDigits(d) {
        const dt = d || new Date();
        let h = dt.getHours();
        if (!timeSettings.use24Hour) {
            h = h % 12;
            if (h === 0) h = 12;
        }
        return String(h).padStart(2, "0") + ":" +
               String(dt.getMinutes()).padStart(2, "0") + ":" +
               String(dt.getSeconds()).padStart(2, "0");
    }

    function periodLabel(d) {
        const dt = d || new Date();
        return dt.getHours() >= 12 ? "PM" : "AM";
    }

    function formatHour(hour24) {
        const h = ((parseInt(hour24, 10) || 0) % 24 + 24) % 24;
        if (timeSettings.use24Hour) {
            return String(h).padStart(2, "0") + ":00";
        }
        if (h === 0) return "12a";
        if (h < 12) return h + "a";
        if (h === 12) return "12p";
        return (h - 12) + "p";
    }

    function setUse24Hour(val) {
        const next = !!val;
        if (timeSettings.use24Hour === next) return;
        timeSettings.use24Hour = next;
        const json = JSON.stringify({ use24Hour: next }, null, 4) + "\n";
        timeSettings._lastWrittenTimeJson = json.trim();
        timeFile.setText(json);
    }

    function cToF(c) {
        return Math.round(Number(c) * 9 / 5 + 32);
    }

    function formatTempPrimary(c) {
        const n = Number(c);
        if (!isFinite(n)) return "—";
        if (timeSettings.tempUnit === "F") return cToF(n) + "°F";
        return Math.round(n) + "°C";
    }

    function formatTempSecondary(c) {
        const n = Number(c);
        if (!isFinite(n) || timeSettings.tempUnit !== "both") return "";
        return cToF(n) + "°F";
    }

    function formatTempCompact(c) {
        const n = Number(c);
        if (!isFinite(n)) return "";
        if (timeSettings.tempUnit === "F") return cToF(n) + "°F";
        if (timeSettings.tempUnit === "both") return Math.round(n) + "°/" + cToF(n) + "°";
        return Math.round(n) + "°C";
    }

    function formatWind(kmph, dir) {
        const v = parseFloat(kmph);
        if (!isFinite(v)) return "";
        const suffix = dir ? (" " + dir) : "";
        if (timeSettings.windUnit === "mph") {
            return Math.round(v * 0.621371) + " mph" + suffix;
        }
        return Math.round(v) + " km/h" + suffix;
    }

    // Formats wttr.in astronomy strings like "07:12 AM" / "05:45 PM" according to use24Hour.
    function formatSunTime(raw) {
        const s = String(raw || "").trim();
        if (!s) return "";
        const m = s.match(/^(\d{1,2}):(\d{2})\s*(AM|PM)$/i);
        if (!m) return s;
        let h = parseInt(m[1], 10);
        const mins = m[2];
        const mer = m[3].toUpperCase();
        if (timeSettings.use24Hour) {
            if (mer === "AM" && h === 12) h = 0;
            else if (mer === "PM" && h < 12) h += 12;
            return String(h).padStart(2, "0") + ":" + mins;
        }
        return h + ":" + mins + (mer === "AM" ? "a" : "p");
    }

    function saveWeatherDisplayPrefs(prefs) {
        if (!prefs) return;
        const tu = (prefs.tempUnit === "C" || prefs.tempUnit === "F" || prefs.tempUnit === "both") ? prefs.tempUnit : timeSettings.tempUnit;
        const wu = (prefs.windUnit === "kmh" || prefs.windUnit === "mph") ? prefs.windUnit : timeSettings.windUnit;
        timeSettings.tempUnit = tu;
        timeSettings.windUnit = wu;
        if (typeof prefs.showFeelsLike === "boolean") timeSettings.showFeelsLike = prefs.showFeelsLike;
        if (typeof prefs.showHumidity === "boolean") timeSettings.showHumidity = prefs.showHumidity;
        if (typeof prefs.showWind === "boolean") timeSettings.showWind = prefs.showWind;
        if (typeof prefs.showUv === "boolean") timeSettings.showUv = prefs.showUv;
        if (typeof prefs.showSunTimes === "boolean") timeSettings.showSunTimes = prefs.showSunTimes;

        const payload = {
            tempUnit: timeSettings.tempUnit,
            windUnit: timeSettings.windUnit,
            showFeelsLike: timeSettings.showFeelsLike,
            showHumidity: timeSettings.showHumidity,
            showWind: timeSettings.showWind,
            showUv: timeSettings.showUv,
            showSunTimes: timeSettings.showSunTimes
        };
        const json = JSON.stringify(payload, null, 4) + "\n";
        timeSettings._lastWrittenWeatherPrefsJson = json.trim();
        weatherPrefsFile.setText(json);
    }

    function _parseWeatherConf(raw) {
        if (!raw) return;
        const lines = raw.split("\n");
        let parsedLat = timeSettings.lat;
        let parsedLon = timeSettings.lon;
        let parsedName = "";
        let parsedDefault = timeSettings.defaultVibe;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            let m;
            if ((m = line.match(/^LAT=["']?([^"'\s#]+)["']?/))) {
                parsedLat = m[1];
            } else if ((m = line.match(/^LON=["']?([^"'\s#]+)["']?/))) {
                parsedLon = m[1];
            } else if ((m = line.match(/^DEFAULT_VIBE=["']?([^"'\s#]+)["']?/))) {
                parsedDefault = m[1];
            } else if ((m = line.match(/^#?\s*LOCATION_NAME=["']([^"']+)["']/))) {
                parsedName = m[1];
            }
        }
        timeSettings.lat = parsedLat;
        timeSettings.lon = parsedLon;
        timeSettings.defaultVibe = parsedDefault;
        if (parsedName !== "") timeSettings.locationName = parsedName;
    }

    function saveLocation(name, newLat, newLon) {
        const latNum = parseFloat(String(newLat || "").trim());
        const lonNum = parseFloat(String(newLon || "").trim());
        if (!isFinite(latNum) || !isFinite(lonNum) || latNum < -90 || latNum > 90 || lonNum < -180 || lonNum > 180) {
            timeSettings.statusMessage = "Invalid coordinates";
            statusClearTimer.restart();
            return;
        }
        const cleanLat = latNum.toFixed(4);
        const cleanLon = lonNum.toFixed(4);
        const cleanName = String(name || "").replace(/["\r\n]/g, "").trim();
        timeSettings.lat = cleanLat;
        timeSettings.lon = cleanLon;
        if (cleanName !== "") timeSettings.locationName = cleanName;

        const conf =
            "# Weather coordinates and fallback vibe read by vibe-engine.\n" +
            "DEFAULT_VIBE=\"" + (timeSettings.defaultVibe || "clear-night") + "\"\n\n" +
            "LAT=\"" + cleanLat + "\"\n" +
            "LON=\"" + cleanLon + "\"\n" +
            "# LOCATION_NAME=\"" + (timeSettings.locationName || (cleanLat + ", " + cleanLon)) + "\"\n";
        timeSettings._lastWrittenWeatherConf = conf.trim();
        weatherConfFile.setText(conf);
        timeSettings.searchResults = [];
        timeSettings.statusMessage = "Saved " + (timeSettings.locationName || (cleanLat + ", " + cleanLon));
        statusClearTimer.restart();
        refreshWeather();
    }

    function searchLocation(query) {
        const q = String(query || "").trim();
        if (q.length < 2) return;
        timeSettings.searching = true;
        timeSettings.searchResults = [];
        geocodeProc.running = false;
        geocodeProc.command = [
            "python3", "-c",
            "import json, sys, urllib.parse, urllib.request\n" +
            "q = urllib.parse.quote(sys.argv[1])\n" +
            "url = f'https://geocoding-api.open-meteo.com/v1/search?name={q}&count=6&language=en&format=json'\n" +
            "req = urllib.request.Request(url, headers={'User-Agent': 'Quickshell-Vibe/1.0'})\n" +
            "with urllib.request.urlopen(req, timeout=8) as r:\n" +
            "    data = json.loads(r.read().decode('utf-8'))\n" +
            "out = []\n" +
            "for item in (data.get('results') or []):\n" +
            "    parts = [item.get('name', ''), item.get('admin1', ''), item.get('country_code', '')]\n" +
            "    label = ', '.join([p for p in parts if p])\n" +
            "    out.append({'name': label, 'lat': round(float(item['latitude']), 4), 'lon': round(float(item['longitude']), 4), 'tz': item.get('timezone', '')})\n" +
            "print(json.dumps(out))",
            q
        ];
        geocodeProc.running = true;
    }

    function detectLocation() {
        timeSettings.detecting = true;
        detectProc.running = false;
        detectProc.running = true;
    }

    function refreshWeather() {
        timeSettings.refreshingWeather = true;
        weatherRefreshProc.running = false;
        weatherRefreshProc.running = true;
    }

    function refreshTimezone() {
        tzProc.running = false;
        tzProc.running = true;
    }

    Timer {
        id: statusClearTimer
        interval: 3500
        onTriggered: timeSettings.statusMessage = ""
    }

    FileView {
        id: timeFile
        path: timeSettings.timeConfigPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (timeFile.text() || "").trim();
            if (!raw || raw === timeSettings._lastWrittenTimeJson) return;
            try {
                const parsed = JSON.parse(raw);
                if (typeof parsed.use24Hour === "boolean") {
                    timeSettings.use24Hour = parsed.use24Hour;
                }
            } catch (e) {}
        }
    }

    FileView {
        id: weatherPrefsFile
        path: timeSettings.weatherPrefsPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (weatherPrefsFile.text() || "").trim();
            if (!raw || raw === timeSettings._lastWrittenWeatherPrefsJson) return;
            try {
                const p = JSON.parse(raw);
                if (p.tempUnit === "C" || p.tempUnit === "F" || p.tempUnit === "both") timeSettings.tempUnit = p.tempUnit;
                if (p.windUnit === "kmh" || p.windUnit === "mph") timeSettings.windUnit = p.windUnit;
                if (typeof p.showFeelsLike === "boolean") timeSettings.showFeelsLike = p.showFeelsLike;
                if (typeof p.showHumidity === "boolean") timeSettings.showHumidity = p.showHumidity;
                if (typeof p.showWind === "boolean") timeSettings.showWind = p.showWind;
                if (typeof p.showUv === "boolean") timeSettings.showUv = p.showUv;
                if (typeof p.showSunTimes === "boolean") timeSettings.showSunTimes = p.showSunTimes;
            } catch (e) {}
        }
    }

    FileView {
        id: weatherConfFile
        path: timeSettings.weatherConfPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (weatherConfFile.text() || "").trim();
            if (raw && raw !== timeSettings._lastWrittenWeatherConf) {
                timeSettings._parseWeatherConf(raw);
            }
            if ((timeSettings.lat === "" || timeSettings.lon === "") && !timeSettings._autoDetectAttempted) {
                timeSettings._autoDetectAttempted = true;
                timeSettings.detectLocation();
            }
        }
        onLoadFailed: {
            if ((timeSettings.lat === "" || timeSettings.lon === "") && !timeSettings._autoDetectAttempted) {
                timeSettings._autoDetectAttempted = true;
                timeSettings.detectLocation();
            }
        }
    }

    Process {
        id: tzProc
        command: ["timedatectl", "show", "-p", "Timezone", "--value"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const tz = text.trim();
                if (tz) timeSettings.timezone = tz;
            }
        }
    }

    Process {
        id: geocodeProc
        stdout: StdioCollector {
            onStreamFinished: {
                timeSettings.searching = false;
                try {
                    const arr = JSON.parse(text.trim() || "[]");
                    timeSettings.searchResults = Array.isArray(arr) ? arr : [];
                    if (timeSettings.searchResults.length === 0) {
                        timeSettings.statusMessage = "No matching locations";
                        statusClearTimer.restart();
                    }
                } catch (e) {
                    timeSettings.searchResults = [];
                    timeSettings.statusMessage = "Location lookup failed";
                    statusClearTimer.restart();
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                timeSettings.searching = false;
                timeSettings.statusMessage = "Location lookup failed";
                statusClearTimer.restart();
            }
        }
    }

    Process {
        id: detectProc
        command: [
            "python3", "-c",
            "import json, urllib.request\n" +
            "req = urllib.request.Request('https://ipinfo.io/json', headers={'User-Agent': 'Quickshell-Vibe/1.0'})\n" +
            "with urllib.request.urlopen(req, timeout=8) as r:\n" +
            "    d = json.loads(r.read().decode('utf-8'))\n" +
            "loc = (d.get('loc') or '').split(',')\n" +
            "if len(loc) == 2:\n" +
            "    parts = [d.get('city', ''), d.get('region', '')]\n" +
            "    print(json.dumps({'name': ', '.join([p for p in parts if p]), 'lat': loc[0], 'lon': loc[1]}))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                timeSettings.detecting = false;
                try {
                    const d = JSON.parse(text.trim());
                    if (d && d.lat && d.lon) {
                        timeSettings.saveLocation(d.name || "", d.lat, d.lon);
                        return;
                    }
                } catch (e) {}
                timeSettings.statusMessage = "Auto-detect failed";
                statusClearTimer.restart();
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                timeSettings.detecting = false;
                timeSettings.statusMessage = "Auto-detect failed";
                statusClearTimer.restart();
            }
        }
    }

    Process {
        id: weatherRefreshProc
        command: [
            "bash", "-c",
            "set -o pipefail; " +
            "source \"$HOME/.config/hypr/weather-vibes.conf\" 2>/dev/null || true; " +
            "mkdir -p \"$HOME/.cache\"; " +
            "loc=\"\"; [ -n \"${LAT:-}\" ] && [ -n \"${LON:-}\" ] && loc=\"${LAT},${LON}\"; " +
            "tmp=\"$(mktemp \"$HOME/.cache/weather_full.json.tmp.XXXXXX\")\"; " +
            "trap 'rm -f \"$tmp\"' EXIT; " +
            "if curl -sf --connect-timeout 10 --max-time 20 \"https://wttr.in/${loc}?format=j1&m\" -o \"$tmp\" 2>/dev/null && [ -s \"$tmp\" ]; then " +
            "  mv \"$tmp\" \"$HOME/.cache/weather_full.json\"; " +
            "fi"
        ]
        onExited: timeSettings.refreshingWeather = false
    }
}
