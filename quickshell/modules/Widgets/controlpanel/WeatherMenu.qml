import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Center Weather & Hourly Forecast section reading ~/.cache/weather_full.json.
ColumnLayout {
    id: weatherMenuRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(12 / screenScale)

    property string currentDesc: ""
    property int currentTempC: 0
    property int currentFeelsC: 0
    property int currentHumidity: 0
    property real currentWindKmh: 0
    property string currentUv: ""
    property string currentIcon: "sunny"
    property string locationLabel: ""
    property bool hasData: false
    property var hourlyData: []
    property var _rawPoints: []

    function codeToIcon(code) {
        const c = parseInt(code, 10);
        if (c === 113) return "sunny";
        if (c === 116) return "partly_cloudy_day";
        if (c === 119 || c === 122) return "cloud";
        if (c === 143 || c === 248 || c === 260) return "foggy";
        if (c >= 176 && c <= 186) return "rainy";
        if (c >= 200 && c <= 232) return "thunderstorm";
        if (c >= 263 && c <= 314) return "rainy";
        if (c >= 317 && c <= 395) return "weather_snowy";
        return "sunny";
    }

    function fmtHour(timeStr) {
        const h = Math.floor(parseInt(timeStr, 10) / 100);
        if (root.timeSettings) return root.timeSettings.formatHour(h);
        if (h === 0) return "12a";
        if (h < 12) return h + "a";
        if (h === 12) return "12p";
        return (h - 12) + "p";
    }

    function fmtTemp(c) {
        if (root.timeSettings) return root.timeSettings.formatTempCompact(c);
        return Math.round(c) + "°C";
    }

    function fmtWind(kmh) {
        if (root.timeSettings && root.timeSettings.windUnit === "mph") {
            return Math.round(kmh * 0.621371) + " mph";
        }
        return Math.round(kmh) + " km/h";
    }

    function _rebuildHourly() {
        const points = _rawPoints;
        if (!points || points.length === 0) return;
        const nowEpochHour = new Date().getHours();
        const result = [];
        for (let h = 0; h < 18; h++) {
            const target = nowEpochHour + h;
            let p0 = points[0], p1 = points[points.length - 1];
            for (let i = 0; i < points.length - 1; i++) {
                if (points[i].epochHour <= target && points[i + 1].epochHour >= target) {
                    p0 = points[i]; p1 = points[i + 1]; break;
                }
            }
            const span = p1.epochHour - p0.epochHour;
            const frac = span > 0 ? Math.max(0, Math.min(1, (target - p0.epochHour) / span)) : 0;
            result.push({
                time: (target % 24) * 100,
                tempC: Math.round(p0.tempC + (p1.tempC - p0.tempC) * frac),
                chanceRain: p0.chanceRain || 0,
                icon: p0.icon
            });
        }
        hourlyData = result;
    }

    function parseWeather(text) {
        if (!text || text.trim() === "") return;
        try {
            const d = JSON.parse(text);
            const cond = d && d.current_condition && d.current_condition[0];
            if (cond) {
                currentTempC = parseInt(cond.temp_C, 10) || 0;
                currentFeelsC = parseInt(cond.FeelsLikeC, 10) || currentTempC;
                currentHumidity = parseInt(cond.humidity, 10) || 0;
                currentWindKmh = parseFloat(cond.windspeedKmph) || 0;
                currentUv = String(cond.uvIndex || "");
                currentIcon = codeToIcon(cond.weatherCode);
                currentDesc = (cond.weatherDesc && cond.weatherDesc[0] && cond.weatherDesc[0].value)
                    ? String(cond.weatherDesc[0].value) : "";
                hasData = true;
            }
            const area = d && d.nearest_area && d.nearest_area[0];
            if (area) {
                const city = area.areaName && area.areaName[0] ? area.areaName[0].value : "";
                const reg = area.region && area.region[0] ? area.region[0].value : "";
                locationLabel = [city, reg].filter(Boolean).join(", ");
            }
            if (d && Array.isArray(d.weather)) {
                const points = [];
                for (let di = 0; di < Math.min(d.weather.length, 2); di++) {
                    const slots = d.weather[di] && Array.isArray(d.weather[di].hourly) ? d.weather[di].hourly : [];
                    for (let si = 0; si < slots.length; si++) {
                        points.push({
                            epochHour: di * 24 + Math.floor(parseInt(slots[si].time, 10) / 100),
                            tempC: parseInt(slots[si].tempC, 10) || 0,
                            chanceRain: parseInt(slots[si].chanceofrain, 10) || 0,
                            icon: codeToIcon(slots[si].weatherCode)
                        });
                    }
                }
                if (points.length > 0) {
                    points.sort((a, b) => a.epochHour - b.epochHour);
                    _rawPoints = points;
                    _rebuildHourly();
                }
            }
        } catch (e) {}
    }

    FileView {
        id: weatherFile
        path: Quickshell.env("HOME") + "/.cache/weather_full.json"
        watchChanges: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: weatherMenuRoot.parseWeather(weatherFile.text())
    }

    // Current Conditions Hero Card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + Math.round(24 / weatherMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / weatherMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: heroCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / weatherMenuRoot.screenScale)
            }
            spacing: Math.round(10 / weatherMenuRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(10 / weatherMenuRoot.screenScale)

                Icon {
                    icon: weatherMenuRoot.currentIcon
                    font.pixelSize: Math.round(36 / weatherMenuRoot.screenScale)
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: weatherMenuRoot.hasData ? weatherMenuRoot.fmtTemp(weatherMenuRoot.currentTempC) : "—"
                        font.pixelSize: Math.round(24 / weatherMenuRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    Text {
                        text: (weatherMenuRoot.currentDesc || "Waiting for weather data") +
                              (weatherMenuRoot.locationLabel ? ("  ·  " + weatherMenuRoot.locationLabel) : "")
                        font.pixelSize: Math.round(11 / weatherMenuRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.preferredHeight: Math.round(28 / weatherMenuRoot.screenScale)
                    implicitWidth: locJumpRow.implicitWidth + Math.round(14 / weatherMenuRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / weatherMenuRoot.screenScale)
                    color: locJumpHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                    RowLayout {
                        id: locJumpRow
                        anchors.centerIn: parent
                        spacing: Math.round(4 / weatherMenuRoot.screenScale)
                        Icon {
                            icon: "tune"
                            font.pixelSize: Math.round(13 / weatherMenuRoot.screenScale)
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                        Text {
                            text: "Units & City"
                            font.pixelSize: Math.round(10 / weatherMenuRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                    }
                    HoverHandler { id: locJumpHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (weatherMenuRoot.panel) weatherMenuRoot.panel.activeSection = "timelocation" }
                }

                Rectangle {
                    Layout.preferredWidth: Math.round(28 / weatherMenuRoot.screenScale)
                    Layout.preferredHeight: Math.round(28 / weatherMenuRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / weatherMenuRoot.screenScale)
                    color: refBtnHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                    Icon {
                        anchors.centerIn: parent
                        icon: "refresh"
                        font.pixelSize: Math.round(14 / weatherMenuRoot.screenScale)
                        color: (root.timeSettings && root.timeSettings.refreshingWeather)
                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                            : (root.vibe ? root.vibe.text : "#F5F3F7")
                    }
                    HoverHandler { id: refBtnHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (root.timeSettings) root.timeSettings.refreshWeather() }
                }
            }

            // Stat pills row
            RowLayout {
                visible: weatherMenuRoot.hasData
                Layout.fillWidth: true
                spacing: Math.round(8 / weatherMenuRoot.screenScale)

                Repeater {
                    model: [
                        { icon: "thermostat", label: "Feels " + weatherMenuRoot.fmtTemp(weatherMenuRoot.currentFeelsC) },
                        { icon: "water_drop", label: weatherMenuRoot.currentHumidity + "%" },
                        { icon: "air", label: weatherMenuRoot.fmtWind(weatherMenuRoot.currentWindKmh) },
                        { icon: "wb_sunny", label: "UV " + (weatherMenuRoot.currentUv || "0") }
                    ]
                    delegate: Rectangle {
                        id: statPill
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(28 / weatherMenuRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / weatherMenuRoot.screenScale)
                        color: Qt.rgba(0, 0, 0, 0.22)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.06)

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: Math.round(4 / weatherMenuRoot.screenScale)
                            Icon {
                                icon: statPill.modelData.icon
                                font.pixelSize: Math.round(12 / weatherMenuRoot.screenScale)
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }
                            Text {
                                text: statPill.modelData.label
                                font.pixelSize: Math.round(10 / weatherMenuRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                        }
                    }
                }
            }
        }
    }

    // 12-Hour Forecast Grid Card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: forecastCol.implicitHeight + Math.round(24 / weatherMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / weatherMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: forecastCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / weatherMenuRoot.screenScale)
            }
            spacing: Math.round(10 / weatherMenuRoot.screenScale)

            Text {
                text: "HOURLY FORECAST (NEXT 12 HOURS)"
                font.pixelSize: Math.round(10 / weatherMenuRoot.screenScale)
                font.bold: true
                font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Text {
                visible: weatherMenuRoot.hourlyData.length === 0
                text: "No cached forecast yet. Click Refresh above to fetch weather."
                font.pixelSize: Math.round(11 / weatherMenuRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }

            GridLayout {
                visible: weatherMenuRoot.hourlyData.length > 0
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Math.round(10 / weatherMenuRoot.screenScale)
                rowSpacing: Math.round(6 / weatherMenuRoot.screenScale)

                Repeater {
                    model: Math.min(weatherMenuRoot.hourlyData.length, 12)
                    delegate: Rectangle {
                        id: hourCell
                        required property int index
                        readonly property var entry: weatherMenuRoot.hourlyData[index]
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(32 / weatherMenuRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / weatherMenuRoot.screenScale)
                        color: index === 0
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.16) : Qt.rgba(0.55, 0.65, 1.0, 0.16))
                            : Qt.rgba(0, 0, 0, 0.20)
                        border.width: 1
                        border.color: index === 0
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.45) : Qt.rgba(0.55, 0.65, 1.0, 0.45))
                            : Qt.rgba(1, 1, 1, 0.05)

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: Math.round(10 / weatherMenuRoot.screenScale)
                                rightMargin: Math.round(10 / weatherMenuRoot.screenScale)
                            }
                            spacing: Math.round(6 / weatherMenuRoot.screenScale)

                            Text {
                                text: hourCell.entry ? weatherMenuRoot.fmtHour(hourCell.entry.time) : ""
                                font.pixelSize: Math.round(11 / weatherMenuRoot.screenScale)
                                font.bold: hourCell.index === 0
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: hourCell.index === 0
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                Layout.preferredWidth: Math.round(44 / weatherMenuRoot.screenScale)
                            }

                            Icon {
                                icon: hourCell.entry ? hourCell.entry.icon : "sunny"
                                font.pixelSize: Math.round(16 / weatherMenuRoot.screenScale)
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: hourCell.entry && hourCell.entry.chanceRain >= 20
                                text: hourCell.entry ? (hourCell.entry.chanceRain + "%") : ""
                                font.pixelSize: Math.round(9 / weatherMenuRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }

                            Text {
                                text: hourCell.entry ? weatherMenuRoot.fmtTemp(hourCell.entry.tempC) : ""
                                font.pixelSize: Math.round(11 / weatherMenuRoot.screenScale)
                                font.bold: true
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                        }
                    }
                }
            }
        }
    }
}
