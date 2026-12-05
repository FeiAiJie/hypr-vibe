import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Two-column interpolated hourly weather forecast panel card.
Item {
    id: hourlyRoot
    property real screenScale: 1.0
    implicitHeight: cardLayout.implicitHeight + 16

    property var hourlyData: []
    property var _rawPoints: []

    // Maps wttr.in WWO weather codes to Material Symbols icon names.
    function codeToIcon(code) {
        const c = parseInt(code, 10)
        if (c === 113)                           return "sunny"
        if (c === 116)                           return "cloud"
        if (c === 119 || c === 122)              return "cloud"
        if (c === 143 || c === 248 || c === 260) return "foggy"
        if (c >= 176 && c <= 186)                return "rainy"
        if (c >= 200 && c <= 232)                return "thunderstorm"
        if (c >= 263 && c <= 314)                return "rainy"
        if (c >= 317 && c <= 395)                return "weather_snowy"
        return "sunny"
    }

    // Formats wttr.in HHMM timestamps respecting the shared 12h/24h setting.
    function fmtHour(timeStr) {
        const h = Math.floor(parseInt(timeStr, 10) / 100)
        if (root.timeSettings) return root.timeSettings.formatHour(h)
        if (h === 0)  return "12a"
        if (h < 12)   return h + "a"
        if (h === 12) return "12p"
        return (h - 12) + "p"
    }

    // Rebuilds 18 interpolated hours starting from the current local hour.
    function _rebuildHourly() {
        const points = _rawPoints
        if (!points || points.length === 0) return
        const nowEpochHour = new Date().getHours()
        const result = []
        for (let h = 0; h < 18; h++) {
            const target = nowEpochHour + h
            let p0 = points[0], p1 = points[points.length - 1]
            for (let i = 0; i < points.length - 1; i++) {
                if (points[i].epochHour <= target && points[i + 1].epochHour >= target) {
                    p0 = points[i]; p1 = points[i + 1]; break
                }
            }
            const span = p1.epochHour - p0.epochHour
            const frac = span > 0 ? Math.max(0, Math.min(1, (target - p0.epochHour) / span)) : 0
            result.push({
                time:  (target % 24) * 100,
                tempC: Math.round(p0.tempC + (p1.tempC - p0.tempC) * frac),
                icon:  p0.icon
            })
        }
        hourlyData = result
    }

    // Parses wttr.in 3-hour slots and updates the interpolated forecast.
    function parseHourly(text) {
        if (!text || text.trim() === "") return
        try {
            const d = JSON.parse(text)
            if (!d || !Array.isArray(d.weather)) return
            const points = []
            for (let di = 0; di < Math.min(d.weather.length, 2); di++) {
                const slots = d.weather[di] && Array.isArray(d.weather[di].hourly) ? d.weather[di].hourly : []
                for (let si = 0; si < slots.length; si++) {
                    points.push({
                        epochHour: di * 24 + Math.floor(parseInt(slots[si].time, 10) / 100),
                        tempC:     parseInt(slots[si].tempC, 10),
                        icon:      codeToIcon(slots[si].weatherCode)
                    })
                }
            }
            if (points.length === 0) return
            points.sort((a, b) => a.epochHour - b.epochHour)
            _rawPoints = points
            _rebuildHourly()
        } catch(e) {}
    }

    onVisibleChanged: if (visible) _rebuildHourly()

    // Refreshes the starting hour boundary while the forecast panel is open.
    Timer {
        interval: 900000
        running: hourlyRoot.visible && hourlyRoot._rawPoints.length > 0
        repeat: true
        onTriggered: hourlyRoot._rebuildHourly()
    }

    // Watches cached wttr.in JSON and reloads whenever weather updates.
    FileView {
        id: hourlyFile
        path: Quickshell.env("HOME") + "/.cache/weather_full.json"
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: hourlyRoot.parseHourly(hourlyFile.text())
    }

    Rectangle {
        anchors.fill: parent
        radius: 10
        clip: true
        color: root.vibe ? root.vibe.surfaceVariant : "#181B24"
        border.width: 0

        ColumnLayout {
            id: cardLayout
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Math.round(8 / screenScale) }
            spacing: Math.round(9 / screenScale)

            Text {
                text: "HOURLY"
                font.pixelSize: Math.round(13 / screenScale)
                font.bold: true
                font.letterSpacing: Math.round(1.5 / screenScale)
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            // Two side-by-side columns interleaving the next 12 forecast hours.
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(10 / screenScale)

                Repeater {
                    model: 2
                    delegate: ColumnLayout {
                        id: colDelegate
                        required property int index
                        Layout.fillWidth: true
                        spacing: Math.round(8 / screenScale)

                        Repeater {
                            model: {
                                const total = Math.min(hourlyRoot.hourlyData.length, 12);
                                let count = 0;
                                for (let i = 0; i < total; i++) if (i % 2 === colDelegate.index) count++;
                                return count;
                            }
                            delegate: RowLayout {
                                id: rowDelegate
                                required property int index
                                readonly property int dataIndex: rowDelegate.index * 2 + colDelegate.index
                                readonly property var entry: hourlyRoot.hourlyData[dataIndex]
                                Layout.fillWidth: true
                                spacing: Math.round(6 / screenScale)

                                Text {
                                    text: rowDelegate.entry ? hourlyRoot.fmtHour(rowDelegate.entry.time) : ""
                                    font.pixelSize: Math.round(12 / screenScale)
                                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                    Layout.preferredWidth: Math.round((root.use24Hour ? 42 : 28) / screenScale)
                                }
                                Icon {
                                    icon: rowDelegate.entry ? rowDelegate.entry.icon : "sunny"
                                    font.pixelSize: Math.round(18 / screenScale)
                                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: rowDelegate.entry
                                        ? (root.timeSettings ? root.timeSettings.formatTempCompact(rowDelegate.entry.tempC) : (rowDelegate.entry.tempC + "°C"))
                                        : ""
                                    font.pixelSize: Math.round(12 / screenScale)
                                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                                    Layout.preferredWidth: Math.round(((root.timeSettings && root.timeSettings.tempUnit === "both") ? 58 : 42) / screenScale)
                                    horizontalAlignment: Text.AlignRight
                                }
                            }
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 2 }
        }
    }
}
