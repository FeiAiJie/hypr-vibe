import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"

// Control Center Calendar section: live clock banner, interactive monthly grid with ISO weeks,
// selected-day details, and one-click jump to Time & Location settings.
ColumnLayout {
    id: calMenuRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(12 / screenScale)

    property date now: new Date()
    property int viewYear: now.getFullYear()
    property int viewMonth: now.getMonth()
    property date selectedDate: new Date(now.getFullYear(), now.getMonth(), now.getDate())
    property string _lastDayKey: Qt.formatDate(now, "yyyy-MM-dd")

    readonly property bool is24h: root.timeSettings ? !!root.timeSettings.use24Hour : true
    readonly property string curTz: root.timeSettings ? (root.timeSettings.timezone || "") : ""
    readonly property bool isCurrentMonth: viewYear === now.getFullYear() && viewMonth === now.getMonth()

    Timer {
        interval: 1000
        running: calMenuRoot.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const d = new Date();
            const key = Qt.formatDate(d, "yyyy-MM-dd");
            calMenuRoot.now = d;
            if (key !== calMenuRoot._lastDayKey) {
                calMenuRoot._lastDayKey = key;
                if (calMenuRoot.isCurrentMonth) {
                    calMenuRoot.selectedDate = new Date(d.getFullYear(), d.getMonth(), d.getDate());
                }
            }
        }
    }

    function formatClock(d) {
        let h = d.getHours();
        let suffix = "";
        if (!calMenuRoot.is24h) {
            suffix = h >= 12 ? " PM" : " AM";
            h = h % 12;
            if (h === 0) h = 12;
        }
        return String(h).padStart(2, "0") + ":" +
               String(d.getMinutes()).padStart(2, "0") + ":" +
               String(d.getSeconds()).padStart(2, "0") + suffix;
    }

    function isoWeekNumber(d) {
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const dayNum = (t.getDay() + 6) % 7;
        t.setDate(t.getDate() - dayNum + 3);
        const firstThursday = new Date(t.getFullYear(), 0, 4);
        const fdDayNum = (firstThursday.getDay() + 6) % 7;
        firstThursday.setDate(firstThursday.getDate() - fdDayNum + 3);
        return 1 + Math.round((t - firstThursday) / (7 * 86400000));
    }

    function dayOfYear(d) {
        const start = new Date(d.getFullYear(), 0, 1);
        const cur = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        return Math.round((cur - start) / 86400000) + 1;
    }

    function daysInYear(y) {
        return ((y % 4 === 0 && y % 100 !== 0) || (y % 400 === 0)) ? 366 : 365;
    }

    function relativeDaysLabel(d) {
        const todayStart = new Date(calMenuRoot.now.getFullYear(), calMenuRoot.now.getMonth(), calMenuRoot.now.getDate());
        const targetStart = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const diff = Math.round((targetStart - todayStart) / 86400000);
        if (diff === 0) return "Today";
        if (diff === 1) return "Tomorrow";
        if (diff === -1) return "Yesterday";
        if (diff > 1) return "In " + diff + " days";
        return Math.abs(diff) + " days ago";
    }

    function stepMonth(delta) {
        const d = new Date(calMenuRoot.viewYear, calMenuRoot.viewMonth + delta, 1);
        calMenuRoot.viewYear = d.getFullYear();
        calMenuRoot.viewMonth = d.getMonth();
    }

    function jumpToday() {
        const d = new Date();
        calMenuRoot.now = d;
        calMenuRoot.viewYear = d.getFullYear();
        calMenuRoot.viewMonth = d.getMonth();
        calMenuRoot.selectedDate = new Date(d.getFullYear(), d.getMonth(), d.getDate());
    }

    readonly property var monthRows: {
        const y = calMenuRoot.viewYear;
        const m = calMenuRoot.viewMonth;
        const todayY = calMenuRoot.now.getFullYear();
        const todayM = calMenuRoot.now.getMonth();
        const todayD = calMenuRoot.now.getDate();
        const selY = calMenuRoot.selectedDate.getFullYear();
        const selM = calMenuRoot.selectedDate.getMonth();
        const selD = calMenuRoot.selectedDate.getDate();

        const firstDow = (new Date(y, m, 1).getDay() + 6) % 7; // Monday = 0
        const startDate = new Date(y, m, 1 - firstDow);
        const rows = [];
        for (let r = 0; r < 6; r++) {
            const cells = [];
            const rowStart = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + r * 7);
            for (let c = 0; c < 7; c++) {
                const cd = new Date(rowStart.getFullYear(), rowStart.getMonth(), rowStart.getDate() + c);
                const cy = cd.getFullYear();
                const cm = cd.getMonth();
                const dayNum = cd.getDate();
                cells.push({
                    year: cy,
                    month: cm,
                    day: dayNum,
                    weekday: c,
                    otherMonth: (cy !== y || cm !== m),
                    isToday: (cy === todayY && cm === todayM && dayNum === todayD),
                    isSelected: (cy === selY && cm === selM && dayNum === selD)
                });
            }
            rows.push({
                weekNum: calMenuRoot.isoWeekNumber(rowStart),
                cells: cells
            });
        }
        return rows;
    }

    // ── Live Clock Banner + Quick Link to Time & Location ───────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: clockRow.implicitHeight + Math.round(22 / calMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / calMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        RowLayout {
            id: clockRow
            anchors {
                left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                leftMargin: Math.round(14 / calMenuRoot.screenScale)
                rightMargin: Math.round(12 / calMenuRoot.screenScale)
            }
            spacing: Math.round(12 / calMenuRoot.screenScale)

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(2 / calMenuRoot.screenScale)

                Text {
                    text: calMenuRoot.formatClock(calMenuRoot.now)
                    font.pixelSize: Math.round(24 / calMenuRoot.screenScale)
                    font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }

                Text {
                    text: Qt.formatDateTime(calMenuRoot.now, "dddd, MMMM d, yyyy") +
                          "  ·  W" + calMenuRoot.isoWeekNumber(calMenuRoot.now) +
                          (calMenuRoot.curTz ? ("  ·  " + calMenuRoot.curTz) : "")
                    font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                Layout.preferredHeight: Math.round(30 / calMenuRoot.screenScale)
                Layout.preferredWidth: tlJumpRow.implicitWidth + Math.round(18 / calMenuRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(8 / calMenuRoot.screenScale)
                color: tlJumpHov.hovered
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                    : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: tlJumpHov.hovered
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : Qt.rgba(1, 1, 1, 0.11)

                Row {
                    id: tlJumpRow
                    anchors.centerIn: parent
                    spacing: Math.round(5 / calMenuRoot.screenScale)

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "schedule"
                        font.pixelSize: Math.round(13 / calMenuRoot.screenScale)
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Time & Location"
                        font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                        font.weight: Font.DemiBold
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                }
                HoverHandler { id: tlJumpHov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: if (calMenuRoot.panel) calMenuRoot.panel.activeSection = "timelocation"
                }
            }
        }
    }

    // ── Interactive Monthly Calendar Card ───────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: calBodyCol.implicitHeight + Math.round(24 / calMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / calMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: calBodyCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / calMenuRoot.screenScale)
            }
            spacing: Math.round(8 / calMenuRoot.screenScale)

            // Month navigation row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / calMenuRoot.screenScale)

                Repeater {
                    model: [
                        { icon: "keyboard_double_arrow_left", delta: -12, tip: "Previous year" },
                        { icon: "chevron_left",               delta: -1,  tip: "Previous month" }
                    ]
                    delegate: Rectangle {
                        id: navPrev
                        required property var modelData
                        Layout.preferredWidth: Math.round(28 / calMenuRoot.screenScale)
                        Layout.preferredHeight: Math.round(28 / calMenuRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / calMenuRoot.screenScale)
                        color: prevHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.08)
                        Icon {
                            anchors.centerIn: parent
                            icon: navPrev.modelData.icon
                            font.pixelSize: Math.round(15 / calMenuRoot.screenScale)
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                        HoverHandler { id: prevHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: calMenuRoot.stepMonth(navPrev.modelData.delta) }
                    }
                }

                Item { Layout.fillWidth: true }

                ColumnLayout {
                    spacing: 0
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDate(new Date(calMenuRoot.viewYear, calMenuRoot.viewMonth, 1), "MMMM yyyy")
                        font.pixelSize: Math.round(14 / calMenuRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: calMenuRoot.viewYear + "年" + (calMenuRoot.viewMonth + 1) + "月"
                        font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: !calMenuRoot.isCurrentMonth
                    Layout.preferredHeight: Math.round(28 / calMenuRoot.screenScale)
                    Layout.preferredWidth: todayLbl.implicitWidth + Math.round(16 / calMenuRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / calMenuRoot.screenScale)
                    color: todayHov.hovered
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                        : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.16) : Qt.rgba(0.55, 0.65, 1.0, 0.16))
                    border.width: 1
                    border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Text {
                        id: todayLbl
                        anchors.centerIn: parent
                        text: "Today"
                        font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    HoverHandler { id: todayHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: calMenuRoot.jumpToday() }
                }

                Repeater {
                    model: [
                        { icon: "chevron_right",               delta: 1,  tip: "Next month" },
                        { icon: "keyboard_double_arrow_right", delta: 12, tip: "Next year" }
                    ]
                    delegate: Rectangle {
                        id: navNext
                        required property var modelData
                        Layout.preferredWidth: Math.round(28 / calMenuRoot.screenScale)
                        Layout.preferredHeight: Math.round(28 / calMenuRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / calMenuRoot.screenScale)
                        color: nextHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.08)
                        Icon {
                            anchors.centerIn: parent
                            icon: navNext.modelData.icon
                            font.pixelSize: Math.round(15 / calMenuRoot.screenScale)
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                        HoverHandler { id: nextHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: calMenuRoot.stepMonth(navNext.modelData.delta) }
                    }
                }
            }

            // Weekday header row (WK + Mon..Sun)
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(4 / calMenuRoot.screenScale)

                Item {
                    Layout.preferredWidth: Math.round(30 / calMenuRoot.screenScale)
                    Layout.preferredHeight: Math.round(22 / calMenuRoot.screenScale)
                    Text {
                        anchors.centerIn: parent
                        text: "WK"
                        font.pixelSize: Math.round(9 / calMenuRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        opacity: 0.7
                    }
                }

                Repeater {
                    model: [
                        { en: "Mon", jp: "月" },
                        { en: "Tue", jp: "火" },
                        { en: "Wed", jp: "水" },
                        { en: "Thu", jp: "木" },
                        { en: "Fri", jp: "金" },
                        { en: "Sat", jp: "土" },
                        { en: "Sun", jp: "日" }
                    ]
                    delegate: Item {
                        id: wdHead
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(22 / calMenuRoot.screenScale)

                        Text {
                            anchors.centerIn: parent
                            text: wdHead.modelData.en + " " + wdHead.modelData.jp
                            font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                            font.bold: true
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: wdHead.index === 5 ? "#6FB8FF"
                                : wdHead.index === 6 ? "#FF7A85"
                                : (root.vibe ? root.vibe.accent : "#8EA6FF")
                        }
                    }
                }
            }

            // 6-week calendar rows
            Repeater {
                model: calMenuRoot.monthRows
                delegate: RowLayout {
                    id: weekRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Math.round(4 / calMenuRoot.screenScale)

                    // ISO week number column
                    Item {
                        Layout.preferredWidth: Math.round(30 / calMenuRoot.screenScale)
                        Layout.preferredHeight: Math.round(36 / calMenuRoot.screenScale)
                        Text {
                            anchors.centerIn: parent
                            text: String(weekRow.modelData.weekNum)
                            font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            opacity: 0.65
                        }
                    }

                    Repeater {
                        model: weekRow.modelData.cells
                        delegate: Rectangle {
                            id: dayCell
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(36 / calMenuRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(8 / calMenuRoot.screenScale)
                            color: modelData.isToday
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                                : (modelData.isSelected
                                    ? Qt.rgba(1, 1, 1, 0.13)
                                    : (dayHov.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.02)))
                            border.width: (modelData.isToday || modelData.isSelected) ? 1 : 0
                            border.color: modelData.isToday
                                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                : Qt.rgba(1, 1, 1, 0.30)

                            Text {
                                anchors.centerIn: parent
                                text: String(dayCell.modelData.day)
                                font.pixelSize: Math.round(12 / calMenuRoot.screenScale)
                                font.bold: dayCell.modelData.isToday || dayCell.modelData.isSelected
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                opacity: dayCell.modelData.otherMonth ? 0.35 : 1.0
                                color: dayCell.modelData.isToday
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (dayCell.modelData.weekday === 5 ? "#6FB8FF"
                                        : dayCell.modelData.weekday === 6 ? "#FF7A85"
                                        : (root.vibe ? root.vibe.text : "#F5F3F7"))
                            }

                            HoverHandler { id: dayHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    calMenuRoot.selectedDate = new Date(dayCell.modelData.year, dayCell.modelData.month, dayCell.modelData.day);
                                    if (dayCell.modelData.otherMonth) {
                                        calMenuRoot.viewYear = dayCell.modelData.year;
                                        calMenuRoot.viewMonth = dayCell.modelData.month;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Selected Date Details Strip ─────────────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: selRow.implicitHeight + Math.round(18 / calMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(10 / calMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.035)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)

        RowLayout {
            id: selRow
            anchors {
                left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                leftMargin: Math.round(12 / calMenuRoot.screenScale)
                rightMargin: Math.round(12 / calMenuRoot.screenScale)
            }
            spacing: Math.round(8 / calMenuRoot.screenScale)

            Icon {
                icon: "event"
                font.pixelSize: Math.round(15 / calMenuRoot.screenScale)
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Text {
                Layout.fillWidth: true
                text: Qt.formatDate(calMenuRoot.selectedDate, "dddd, MMMM d, yyyy") +
                      "  ·  Week " + calMenuRoot.isoWeekNumber(calMenuRoot.selectedDate) +
                      "  ·  Day " + calMenuRoot.dayOfYear(calMenuRoot.selectedDate) + "/" + calMenuRoot.daysInYear(calMenuRoot.selectedDate.getFullYear())
                font.pixelSize: Math.round(11 / calMenuRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.text : "#F5F3F7"
                elide: Text.ElideRight
            }

            Text {
                text: calMenuRoot.relativeDaysLabel(calMenuRoot.selectedDate)
                font.pixelSize: Math.round(10 / calMenuRoot.screenScale)
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
        }
    }
}
