import QtQuick
import QtQuick.Layouts
import "base"

// Monthly calendar widget with today highlight, ISO week, and days left.
WidgetBase {
    id: widgetRoot

    widgetId: "calendar"
    showBorder: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int cardWidth: widgetRoot.s(325)
    implicitWidth: cardWidth
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    property date now: new Date()
    property string _lastDayKey: Qt.formatDate(now, "yyyy-MM-dd")

    // Polls for date changes and rebuilds the month grid on rollover.
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            const d = new Date();
            const key = Qt.formatDate(d, "yyyy-MM-dd");
            widgetRoot.now = d;
            if (key !== widgetRoot._lastDayKey) {
                widgetRoot._lastDayKey = key;
                calGrid.calData = calGrid.buildCalendar();
            }
        }
    }

    // Computes the Monday-first ISO-8601 week number for a date.
    function isoWeekNumber(d) {
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const dayNum = (t.getDay() + 6) % 7;
        t.setDate(t.getDate() - dayNum + 3);
        const firstThursday = new Date(t.getFullYear(), 0, 4);
        const fdDayNum = (firstThursday.getDay() + 6) % 7;
        firstThursday.setDate(firstThursday.getDate() - fdDayNum + 3);
        return 1 + Math.round((t - firstThursday) / (7 * 86400000));
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        width: widgetRoot.cardWidth - widgetRoot.contentMargin * 2
        spacing: widgetRoot.s(10)

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(widgetRoot.now, "yyyy") + "年" + Qt.formatDateTime(widgetRoot.now, "M") + "月"
            font.pixelSize: widgetRoot.s(19)
            font.bold: true
            font.family: widgetRoot.labelFont
            color: widgetRoot.labelColor
        }

        RowLayout {
            id: weekdayRow
            width: parent.width
            spacing: 0
            Repeater {
                model: ["月", "火", "水", "木", "金", "土", "日"]
                delegate: Item {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: widgetRoot.s(27)

                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        font.pixelSize: widgetRoot.s(16)
                        font.bold: true
                        font.family: widgetRoot.labelFont
                        color: index === 5 ? "#6FB8FF" : index === 6 ? "#FF7A85"
                            : (root.vibe ? root.vibe.accent : "#8EA6FF")
                    }
                }
            }
        }

        Grid {
            id: calGrid
            width: parent.width
            columns: 7
            rowSpacing: 0
            columnSpacing: 0

            readonly property real cellW: width / 7
            readonly property real rowH: widgetRoot.s(32)

            property var calData: buildCalendar()

            // Builds the 7-column day cell array for the current month.
            function buildCalendar() {
                const now = widgetRoot.now;
                const year = now.getFullYear();
                const month = now.getMonth();
                const today = now.getDate();
                const firstDay = new Date(year, month, 1).getDay();
                const offset = (firstDay + 6) % 7;
                const daysInMonth = new Date(year, month + 1, 0).getDate();
                const prevMonthDays = new Date(year, month, 0).getDate();
                const cells = [];
                for (let i = offset - 1; i >= 0; i--)
                    cells.push({ day: prevMonthDays - i, isToday: false, otherMonth: true, weekday: cells.length % 7 });
                for (let d = 1; d <= daysInMonth; d++)
                    cells.push({ day: d, isToday: d === today, otherMonth: false, weekday: cells.length % 7 });
                let nextDay = 1;
                while (cells.length % 7 !== 0)
                    cells.push({ day: nextDay++, isToday: false, otherMonth: true, weekday: cells.length % 7 });
                return cells;
            }

            Repeater {
                model: calGrid.calData
                delegate: Item {
                    id: dayCell
                    required property var modelData
                    width: calGrid.cellW; height: calGrid.rowH

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(calGrid.cellW, calGrid.rowH) - widgetRoot.s(7)
                        height: width
                        radius: width / 2
                        color: dayCell.modelData.isToday ? (root.vibe ? root.vibe.accent : "#8EA6FF") : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: String(dayCell.modelData.day)
                            font.pixelSize: widgetRoot.s(16)
                            font.bold: dayCell.modelData.isToday
                            font.family: widgetRoot.labelFont
                            color: dayCell.modelData.isToday ? (root.vibe ? root.vibe.background : "#0B1020")
                                : dayCell.modelData.otherMonth ? (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                : dayCell.modelData.weekday === 5 ? "#6FB8FF"
                                : dayCell.modelData.weekday === 6 ? "#FF7A85"
                                : widgetRoot.labelColor
                        }
                    }
                }
            }
        }

        // Centered ISO week number and days-remaining footer strip.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: widgetRoot.s(18)

            Column {
                spacing: widgetRoot.s(2)
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: widgetRoot.s(25)
                    font.bold: true
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.labelColor
                    text: "W" + widgetRoot.isoWeekNumber(widgetRoot.now)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    text: "week"
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: widgetRoot.s(34)
                color: root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.12)
            }

            Column {
                spacing: widgetRoot.s(2)
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: widgetRoot.s(25)
                    font.bold: true
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.labelColor
                    text: String(new Date(widgetRoot.now.getFullYear(), widgetRoot.now.getMonth() + 1, 0).getDate() - widgetRoot.now.getDate())
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    text: "days left"
                }
            }
        }
    }
}
