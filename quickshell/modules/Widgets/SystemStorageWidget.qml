import QtQuick
import QtQuick.Layouts
import "base"

// Desktop card showing root and secondary storage capacity gauges.
WidgetBase {
    id: widgetRoot

    widgetId: "system-storage"
    showBorder: true

    readonly property int contentMargin: widgetRoot.s(16)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color titleColor: widgetRoot.labelColor
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
    readonly property int gaugeSize: widgetRoot.s(84)

    readonly property int columns: root.widgetLayout ? root.widgetLayout.columnsFor("system-storage", 2) : 2
    readonly property var gaugeDefs: (root.sysMonitor && root.sysMonitor.storTotal > 0)
        ? [
            { key: "rootPct", label: "ROOT", maxVal: 100 },
            { key: "storPct", label: "STOR", maxVal: 100 }
        ]
        : [
            { key: "rootPct", label: "ROOT", maxVal: 100 }
        ]

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(8)

        Text {
            text: "STORAGE"
            font.pixelSize: widgetRoot.s(13)
            font.bold: true
            font.letterSpacing: 1.5
            font.family: widgetRoot.labelFont
            color: widgetRoot.titleColor
        }

        GridLayout {
            columns: widgetRoot.columns
            rowSpacing: widgetRoot.s(10)
            columnSpacing: widgetRoot.s(14)

            Repeater {
                model: widgetRoot.gaugeDefs
                delegate: Column {
                    required property var modelData
                    readonly property real rawVal: root.sysMonitor ? (Number(root.sysMonitor[modelData.key]) || 0) : 0
                    spacing: widgetRoot.s(4)
                    CircularGauge {
                        width: widgetRoot.gaugeSize
                        height: widgetRoot.gaugeSize
                        ringWidth: widgetRoot.s(7)
                        value: Math.max(0, Math.min(1, rawVal / modelData.maxVal))
                        progressColor: root.vibe ? root.vibe.accent : "#8EA6FF"
                        textColor: widgetRoot.labelColor
                        trackColor: Qt.rgba(1, 1, 1, 0.22)
                    }
                    Text {
                        width: widgetRoot.gaugeSize
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.label
                        font.pixelSize: widgetRoot.s(11)
                        font.bold: true
                        font.family: widgetRoot.labelFont
                        color: widgetRoot.labelColor
                    }
                }
            }
        }
    }
}
