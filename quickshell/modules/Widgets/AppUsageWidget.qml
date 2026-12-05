import QtQuick
import QtQuick.Layouts
import "base"

// Ranked daily focused-time card backed by shell.qml's AppUsageState.
WidgetBase {
    id: widgetRoot

    widgetId: "app-usage"
    showBorder: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int rowWidth: widgetRoot.s(180)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color mutedColor: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    // Formats elapsed seconds into compact hour and minute labels.
    function formatDuration(sec) {
        const m = Math.floor(Math.max(0, sec) / 60);
        if (m < 1) return "<1m";
        const h = Math.floor(m / 60);
        const remM = m % 60;
        return h > 0 ? (h + "h " + remM + "m") : (m + "m");
    }

    // Builds the top-6 ranked application list sorted by duration.
    readonly property var ranked: {
        const src = (root.appUsage ? root.appUsage.totals : {}) || {};
        const rows = [];
        const keys = Object.keys(src);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            rows.push({ name: k, seconds: Number(src[k]) || 0 });
        }
        rows.sort(function(a, b) { return b.seconds - a.seconds; });
        return rows.slice(0, 6);
    }
    readonly property real topSeconds: Math.max(1, widgetRoot.ranked.length > 0 ? widgetRoot.ranked[0].seconds : 1)

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(8)

        Text {
            text: "FOCUS"
            font.pixelSize: widgetRoot.s(13)
            font.bold: true
            font.letterSpacing: 1.5
            font.family: widgetRoot.labelFont
            color: widgetRoot.labelColor
        }

        Text {
            visible: widgetRoot.ranked.length === 0
            text: "No activity yet"
            font.pixelSize: widgetRoot.s(11)
            font.family: widgetRoot.labelFont
            color: widgetRoot.mutedColor
        }

        Column {
            spacing: widgetRoot.s(6)
            Repeater {
                model: 6
                delegate: Column {
                    required property int index
                    readonly property var entry: index < widgetRoot.ranked.length ? widgetRoot.ranked[index] : null
                    visible: entry !== null
                    width: widgetRoot.rowWidth
                    spacing: widgetRoot.s(2)

                    RowLayout {
                        width: parent.width
                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: entry ? entry.name : ""
                            elide: Text.ElideRight
                            font.pixelSize: widgetRoot.s(11)
                            font.family: widgetRoot.labelFont
                            color: widgetRoot.labelColor
                        }
                        Text {
                            text: entry ? widgetRoot.formatDuration(entry.seconds) : ""
                            font.pixelSize: widgetRoot.s(10)
                            font.family: widgetRoot.labelFont
                            color: widgetRoot.mutedColor
                        }
                    }
                    Rectangle {
                        width: parent.width
                        height: Math.max(2, widgetRoot.s(4))
                        radius: Math.max(1, widgetRoot.s(2))
                        clip: true
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            height: parent.height
                            radius: parent.radius
                            width: entry
                                ? parent.width * Math.max(0.03, Math.min(1.0, entry.seconds / widgetRoot.topSeconds))
                                : 0
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                    }
                }
            }
        }
    }
}
