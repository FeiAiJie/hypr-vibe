// Kanji lock-screen clock component with adaptive HSV accent colors.
import QtQuick

Item {
    id: clock

    property string fontFamily: "Noto Serif CJK JP"
    property color baseAccent: config.accentColor
    property bool use24HourClock: config.use24HourClock === "true"
    property color smartHoursColor: "#AED68A"
    property color smartMinutesColor: "#D4E4BC"
    property int hoursVal: 0
    property int minutesVal: 0

    implicitWidth: clockCol.implicitWidth
    implicitHeight: clockCol.implicitHeight

    // Converts a 0-99 integer into Japanese kanji numerals.
    function toKanji(n) {
        const v = Math.max(0, Math.min(99, Math.floor(Number(n) || 0)));
        const d = ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
        if (v === 0) return "〇";
        if (v < 10) return d[v];
        if (v === 10) return "十";
        if (v < 20) return "十" + d[v - 10];
        const t = Math.floor(v / 10);
        const o = v % 10;
        return d[t] + "十" + (o > 0 ? d[o] : "");
    }

    // Updates hour and minute values from the current wall clock.
    function updateTime() {
        const date = new Date();
        let h = date.getHours();
        const m = date.getMinutes();
        if (!clock.use24HourClock) {
            h = h % 12;
            if (h === 0) h = 12;
        }
        clock.hoursVal = h;
        clock.minutesVal = m;
    }

    // Derives high-contrast hour and minute tints from baseAccent.
    function updateColors() {
        const base = clock.baseAccent;
        if (base.hsvSaturation < 0.15) {
            if (base.hsvValue < 0.2) {
                clock.smartHoursColor = "#E0E0E0";
                clock.smartMinutesColor = "#A0A0A0";
            } else {
                clock.smartHoursColor = Qt.lighter(base, 1.3);
                clock.smartMinutesColor = Qt.darker(base, 1.4);
            }
            return;
        }
        if (base.hsvValue < 0.5) {
            clock.smartHoursColor = Qt.hsva(base.hsvHue, 0.7, 0.9, 1.0);
            clock.smartMinutesColor = Qt.hsva(base.hsvHue, 0.45, 0.85, 1.0);
        } else if (base.hsvValue > 0.8 && base.hsvSaturation < 0.2) {
            clock.smartHoursColor = Qt.hsva(base.hsvHue, 0.8, 0.7, 1.0);
            clock.smartMinutesColor = Qt.hsva(base.hsvHue, 0.5, 0.75, 1.0);
        } else {
            clock.smartHoursColor = Qt.hsva(base.hsvHue, Math.min(1.0, base.hsvSaturation * 1.3), 0.95, 1.0);
            clock.smartMinutesColor = Qt.hsva(base.hsvHue, Math.min(1.0, base.hsvSaturation * 0.75), 0.92, 1.0);
        }
    }

    onBaseAccentChanged: updateColors()
    onVisibleChanged: if (visible) updateTime()
    Component.onCompleted: { updateColors(); updateTime(); }

    Column {
        id: clockCol
        anchors.centerIn: parent
        spacing: 6

        Text {
            text: clock.toKanji(clock.hoursVal) + "時"
            color: clock.smartHoursColor
            font.family: clock.fontFamily
            font.pixelSize: 160
            font.weight: Font.Light
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: clock.toKanji(clock.minutesVal) + "分"
            color: clock.smartMinutesColor
            font.family: clock.fontFamily
            font.pixelSize: 160
            font.weight: Font.Light
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }

    Timer {
        interval: 1000
        running: clock.visible
        repeat: true
        onTriggered: clock.updateTime()
    }
}
