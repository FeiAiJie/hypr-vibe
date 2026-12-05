import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "base"

// Desktop weather card showing current temperature, metrics, UV, and sun times.
WidgetBase {
    id: widgetRoot

    widgetId: "weather"
    showBorder: true

    readonly property int contentMargin: widgetRoot.s(16)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color titleColor: widgetRoot.labelColor
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    property string condition: ""
    property bool hasTemp: false
    property int tempC: 0
    property bool hasFeelsLike: false
    property int feelsLikeC: 0
    property int humidity: 0
    property int uvIndex: 0
    property string windKmph: ""
    property string windDir: ""
    property string windDesc: ""
    property string sunrise: ""
    property string sunset: ""
    property string vibeStr: ""
    property string weatherIcon: "sunny"

    readonly property bool showFeelsLikePref: root.timeSettings ? root.timeSettings.showFeelsLike : true
    readonly property bool showHumidityPref: root.timeSettings ? root.timeSettings.showHumidity : true
    readonly property bool showWindPref: root.timeSettings ? root.timeSettings.showWind : true
    readonly property bool showUvPref: root.timeSettings ? root.timeSettings.showUv : true
    readonly property bool showSunTimesPref: root.timeSettings ? root.timeSettings.showSunTimes : true
    readonly property string formattedPrimaryTemp: widgetRoot.hasTemp
        ? (root.timeSettings ? root.timeSettings.formatTempPrimary(widgetRoot.tempC) : (widgetRoot.tempC + "°C"))
        : "—"
    readonly property string formattedSecondaryTemp: widgetRoot.hasTemp
        ? (root.timeSettings ? root.timeSettings.formatTempSecondary(widgetRoot.tempC) : (Math.round(widgetRoot.tempC * 9 / 5 + 32) + "°F"))
        : ""
    readonly property string formattedFeelsLike: widgetRoot.hasFeelsLike
        ? (root.timeSettings ? root.timeSettings.formatTempPrimary(widgetRoot.feelsLikeC) : (widgetRoot.feelsLikeC + "°C"))
        : ""
    readonly property string formattedWind: widgetRoot.windKmph !== ""
        ? (root.timeSettings ? root.timeSettings.formatWind(widgetRoot.windKmph, widgetRoot.windDir) : widgetRoot.windDesc)
        : ""
    readonly property string formattedSunrise: root.timeSettings
        ? root.timeSettings.formatSunTime(widgetRoot.sunrise)
        : widgetRoot.sunrise.replace(" AM", "a").replace(" PM", "p")
    readonly property string formattedSunset: root.timeSettings
        ? root.timeSettings.formatSunTime(widgetRoot.sunset)
        : widgetRoot.sunset.replace(" AM", "a").replace(" PM", "p")

    // Maps a vibe name to a Material Symbols weather icon.
    function vibeToIcon(v) {
        if (v.includes("rain")) return "rainy";
        if (v.includes("storm")) return "thunderstorm";
        if (v.includes("snow")) return "weather_snowy";
        if (v.includes("fog")) return "foggy";
        if (v.includes("overcast") || v.includes("cloud")) return "cloud";
        if (v.includes("night")) return "clear_night";
        if (v.includes("evening") || v.includes("dusk")) return "wb_twilight";
        return "sunny";
    }

    // Converts a numeric UV index to a human-readable severity label.
    function uvLabel(uv) {
        if (uv <= 2) return "Low";
        if (uv <= 5) return "Moderate";
        if (uv <= 7) return "High";
        if (uv <= 10) return "Very High";
        return "Extreme";
    }

    // Maps UV index severity to a vibe status color.
    function uvColor(uv) {
        if (uv <= 2) return root.vibe ? root.vibe.success : "#A6E3A1";
        if (uv <= 7) return root.vibe ? root.vibe.warning : "#F9E2AF";
        return root.vibe ? root.vibe.danger : "#F38BA8";
    }

    // Watches ~/.cache/current_vibe and reloads on external updates.
    FileView {
        id: vibeFile
        path: Quickshell.env("HOME") + "/.cache/current_vibe"
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (vibeFile.text() || "").trim();
            if (!raw) return;
            widgetRoot.vibeStr = raw;
            widgetRoot.weatherIcon = widgetRoot.vibeToIcon(raw);
        }
    }

    // Parses wttr.in JSON weather response into display properties.
    function applyWeatherJson(text) {
        if (!text || text.trim() === "" || text.trim().startsWith("err")) return;
        try {
            const d = JSON.parse(text);
            const cur = (d && Array.isArray(d.current_condition) && d.current_condition.length > 0) ? d.current_condition[0] : null;
            if (!cur) return;
            const t = parseInt(cur.temp_C, 10);
            if (!isNaN(t)) {
                widgetRoot.tempC = t;
                widgetRoot.hasTemp = true;
            }
            const fl = parseInt(cur.FeelsLikeC, 10);
            widgetRoot.hasFeelsLike = !isNaN(fl);
            if (widgetRoot.hasFeelsLike) widgetRoot.feelsLikeC = fl;
            widgetRoot.humidity = parseInt(cur.humidity, 10) || 0;
            widgetRoot.uvIndex = parseInt(cur.uvIndex, 10) || 0;
            widgetRoot.windKmph = String(cur.windspeedKmph || "");
            widgetRoot.windDir = String(cur.winddir16Point || "");
            widgetRoot.windDesc = (cur.windspeedKmph || "") + " km/h " + (cur.winddir16Point || "");
            widgetRoot.condition = (cur.weatherDesc && cur.weatherDesc[0]) ? cur.weatherDesc[0].value : "";
            const w = (Array.isArray(d.weather) && d.weather.length > 0) ? d.weather[0] : null;
            const astro = (w && Array.isArray(w.astronomy) && w.astronomy.length > 0) ? w.astronomy[0] : null;
            widgetRoot.sunrise = astro ? (astro.sunrise || "") : "";
            widgetRoot.sunset = astro ? (astro.sunset || "") : "";
        } catch (e) {}
    }

    // Watches ~/.cache/weather_full.json and reloads when updated on disk.
    FileView {
        id: cachedWeatherFile
        path: Quickshell.env("HOME") + "/.cache/weather_full.json"
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: widgetRoot.applyWeatherJson(cachedWeatherFile.text())
    }

    // Refreshes cached weather via centralized TimeSettingsState.
    Timer {
        interval: 1800000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (root.timeSettings) root.timeSettings.refreshWeather()
    }

    ColumnLayout {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(10)

        Text {
            text: "ATMOSPHERE"
            font.pixelSize: widgetRoot.s(22)
            font.bold: true
            font.letterSpacing: 2
            font.family: widgetRoot.labelFont
            color: widgetRoot.titleColor
        }

        RowLayout {
            spacing: widgetRoot.s(14)

            Icon {
                icon: widgetRoot.weatherIcon
                font.pixelSize: widgetRoot.s(88)
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            ColumnLayout {
                spacing: widgetRoot.s(4)

                Text {
                    text: widgetRoot.formattedPrimaryTemp
                    font.pixelSize: widgetRoot.s(46)
                    font.bold: true
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.labelColor
                }
                Text {
                    visible: widgetRoot.formattedSecondaryTemp !== ""
                    text: widgetRoot.formattedSecondaryTemp
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                Text {
                    text: widgetRoot.vibeStr !== "" ? widgetRoot.vibeStr.replace(/-/g, " · ") : (widgetRoot.condition || "clear")
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }
        }

        RowLayout {
            spacing: widgetRoot.s(14)
            readonly property bool anyMetricVisible:
                (widgetRoot.showFeelsLikePref && widgetRoot.hasFeelsLike) ||
                (widgetRoot.showHumidityPref && widgetRoot.humidity > 0) ||
                (widgetRoot.showWindPref && widgetRoot.formattedWind !== "")
            visible: anyMetricVisible

            RowLayout {
                visible: widgetRoot.showFeelsLikePref && widgetRoot.hasFeelsLike
                spacing: widgetRoot.s(3)
                Icon { icon: "thermostat"; font.pixelSize: widgetRoot.s(13); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                Text {
                    text: widgetRoot.formattedFeelsLike
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }
            RowLayout {
                visible: widgetRoot.showHumidityPref && widgetRoot.humidity > 0
                spacing: widgetRoot.s(3)
                Icon { icon: "water_drop"; font.pixelSize: widgetRoot.s(13); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                Text {
                    text: widgetRoot.humidity + "%"
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }
            RowLayout {
                visible: widgetRoot.showWindPref && widgetRoot.formattedWind !== ""
                spacing: widgetRoot.s(3)
                Icon { icon: "air"; font.pixelSize: widgetRoot.s(13); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                Text {
                    text: widgetRoot.formattedWind
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.08)
            visible: (widgetRoot.showUvPref && widgetRoot.uvIndex > 0) ||
                     (widgetRoot.showSunTimesPref && widgetRoot.sunrise !== "" && widgetRoot.sunset !== "")
        }

        RowLayout {
            spacing: widgetRoot.s(14)
            visible: (widgetRoot.showUvPref && widgetRoot.uvIndex > 0) ||
                     (widgetRoot.showSunTimesPref && widgetRoot.sunrise !== "" && widgetRoot.sunset !== "")

            RowLayout {
                visible: widgetRoot.showUvPref && widgetRoot.uvIndex > 0
                spacing: widgetRoot.s(5)
                Icon { icon: "wb_sunny"; font.pixelSize: widgetRoot.s(13); color: widgetRoot.uvColor(widgetRoot.uvIndex) }
                Text {
                    text: "UV " + widgetRoot.uvIndex + "  " + widgetRoot.uvLabel(widgetRoot.uvIndex)
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.uvColor(widgetRoot.uvIndex)
                }
            }
            RowLayout {
                visible: widgetRoot.showSunTimesPref && widgetRoot.sunrise !== "" && widgetRoot.sunset !== ""
                spacing: widgetRoot.s(10)
                RowLayout {
                    spacing: widgetRoot.s(3)
                    Icon { icon: "wb_twilight"; font.pixelSize: widgetRoot.s(13); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                    Text {
                        text: widgetRoot.formattedSunrise
                        font.pixelSize: widgetRoot.s(13)
                        font.family: widgetRoot.labelFont
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }
                RowLayout {
                    spacing: widgetRoot.s(3)
                    Icon { icon: "nights_stay"; font.pixelSize: widgetRoot.s(13); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                    Text {
                        text: widgetRoot.formattedSunset
                        font.pixelSize: widgetRoot.s(13)
                        font.family: widgetRoot.labelFont
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }
            }
        }
    }
}
