import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"

// Control Panel Time & Location settings staged into panel draft until Accept/Close.
ColumnLayout {
    id: timeLocRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(12 / screenScale)

    property date now: new Date()
    readonly property bool is24h: panel ? panel.draftUse24Hour : (root.timeSettings ? root.timeSettings.use24Hour : true)
    readonly property string curLat: panel ? panel.draftLat : (root.timeSettings ? root.timeSettings.lat : "")
    readonly property string curLon: panel ? panel.draftLon : (root.timeSettings ? root.timeSettings.lon : "")
    readonly property string curLocName: panel ? panel.draftLocationName : (root.timeSettings ? root.timeSettings.locationName : "")
    readonly property string curTz: root.timeSettings ? root.timeSettings.timezone : ""

    function previewClock(d) {
        let h = d.getHours();
        let suffix = "";
        if (!timeLocRoot.is24h) {
            suffix = h >= 12 ? " PM" : " AM";
            h = h % 12;
            if (h === 0) h = 12;
        }
        return String(h).padStart(2, "0") + ":" +
               String(d.getMinutes()).padStart(2, "0") + ":" +
               String(d.getSeconds()).padStart(2, "0") + suffix;
    }

    Timer {
        interval: 1000
        running: timeLocRoot.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: timeLocRoot.now = new Date()
    }

    onVisibleChanged: {
        if (visible && root.timeSettings) {
            root.timeSettings.refreshTimezone();
        }
    }

    // Live Clock + 12h / 24h Format Card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: clockCardCol.implicitHeight + Math.round(24 / timeLocRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / timeLocRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: clockCardCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / timeLocRoot.screenScale)
            }
            spacing: Math.round(10 / timeLocRoot.screenScale)

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(2 / timeLocRoot.screenScale)

                Text {
                    text: "CLOCK FORMAT"
                    font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                    font.bold: true
                    font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }

                Text {
                    text: timeLocRoot.previewClock(timeLocRoot.now)
                    font.pixelSize: Math.round(28 / timeLocRoot.screenScale)
                    font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }

                Text {
                    text: Qt.formatDateTime(timeLocRoot.now, "dddd, MMMM d") + (timeLocRoot.curTz ? ("  ·  " + timeLocRoot.curTz) : "")
                    font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            // Segmented 12-Hour | 24-Hour switch (staged until Accept)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(36 / timeLocRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(10 / timeLocRoot.screenScale)
                color: Qt.rgba(0, 0, 0, 0.25)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.08)

                Rectangle {
                    y: Math.round(3 / timeLocRoot.screenScale)
                    height: parent.height - Math.round(6 / timeLocRoot.screenScale)
                    width: (parent.width - Math.round(6 / timeLocRoot.screenScale)) / 2
                    x: Math.round(3 / timeLocRoot.screenScale) + (timeLocRoot.is24h ? width : 0)
                    radius: root.sharpCorners ? 0 : Math.round(8 / timeLocRoot.screenScale)
                    color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28)
                    border.width: 1
                    border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: Math.round(3 / timeLocRoot.screenScale)

                    Item {
                        width: parent.width / 2
                        height: parent.height
                        Text {
                            anchors.centerIn: parent
                            text: "12-Hour  (HH:MM:ss AM/PM)"
                            font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                            font.bold: !timeLocRoot.is24h
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: !timeLocRoot.is24h ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (timeLocRoot.panel) timeLocRoot.panel.draftUse24Hour = false }
                    }

                    Item {
                        width: parent.width / 2
                        height: parent.height
                        Text {
                            anchors.centerIn: parent
                            text: "24-Hour  (HH:MM:ss)"
                            font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                            font.bold: timeLocRoot.is24h
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: timeLocRoot.is24h ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (timeLocRoot.panel) timeLocRoot.panel.draftUse24Hour = true }
                    }
                }
            }

            Text {
                text: "Applies to Desktop bar, widgets, and lockscreen on Accept."
                font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }
        }
    }

    // Weather & Location Card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: locCardCol.implicitHeight + Math.round(24 / timeLocRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / timeLocRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: locCardCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / timeLocRoot.screenScale)
            }
            spacing: Math.round(10 / timeLocRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / timeLocRoot.screenScale)

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(2 / timeLocRoot.screenScale)
                    Text {
                        text: "WEATHER & LOCATION"
                        font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                        font.bold: true
                        font.letterSpacing: 1.4
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    Text {
                        text: timeLocRoot.curLocName || (timeLocRoot.curLat && timeLocRoot.curLon ? (timeLocRoot.curLat + ", " + timeLocRoot.curLon) : "Not configured")
                        font.pixelSize: Math.round(14 / timeLocRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: timeLocRoot.curLat !== "" && timeLocRoot.curLon !== ""
                        text: "LAT " + timeLocRoot.curLat + "  ·  LON " + timeLocRoot.curLon
                        font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }

                Rectangle {
                    Layout.preferredHeight: Math.round(30 / timeLocRoot.screenScale)
                    implicitWidth: autoRow.implicitWidth + Math.round(16 / timeLocRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / timeLocRoot.screenScale)
                    color: autoHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        id: autoRow
                        anchors.centerIn: parent
                        spacing: Math.round(5 / timeLocRoot.screenScale)
                        Icon {
                            icon: "my_location"
                            font.pixelSize: Math.round(13 / timeLocRoot.screenScale)
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                        }
                        Text {
                            text: (timeLocRoot.panel && timeLocRoot.panel.detectingDraftLoc) ? "Detecting…" : "Auto"
                            font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                        }
                    }
                    HoverHandler { id: autoHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (timeLocRoot.panel) timeLocRoot.panel.autoDetectDraftLocation() }
                }

                Rectangle {
                    Layout.preferredHeight: Math.round(30 / timeLocRoot.screenScale)
                    Layout.preferredWidth: Math.round(30 / timeLocRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / timeLocRoot.screenScale)
                    color: refHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                    Icon {
                        anchors.centerIn: parent
                        icon: "refresh"
                        font.pixelSize: Math.round(14 / timeLocRoot.screenScale)
                        color: (root.timeSettings && root.timeSettings.refreshingWeather)
                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                            : (root.vibe ? root.vibe.text : "#F5F3F7")
                    }
                    HoverHandler { id: refHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (root.timeSettings) root.timeSettings.refreshWeather() }
                }
            }

            // Search city row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / timeLocRoot.screenScale)

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(32 / timeLocRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / timeLocRoot.screenScale)
                    color: Qt.rgba(0, 0, 0, 0.25)
                    border.width: 1
                    border.color: searchInput.activeFocus
                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                        : Qt.rgba(1, 1, 1, 0.10)

                    Text {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: Math.round(10 / timeLocRoot.screenScale) }
                        visible: searchInput.text === "" && !searchInput.activeFocus
                        text: "Search city (e.g. Tokyo, London)…"
                        font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: Qt.rgba(1, 1, 1, 0.35)
                    }

                    TextInput {
                        id: searchInput
                        anchors { fill: parent; leftMargin: Math.round(10 / timeLocRoot.screenScale); rightMargin: Math.round(10 / timeLocRoot.screenScale) }
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        clip: true
                        onAccepted: if (root.timeSettings) root.timeSettings.searchLocation(text)
                    }
                }

                Rectangle {
                    Layout.preferredHeight: Math.round(32 / timeLocRoot.screenScale)
                    Layout.preferredWidth: Math.round(74 / timeLocRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(8 / timeLocRoot.screenScale)
                    color: searchBtnHov.hovered
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.35) : Qt.rgba(0.55, 0.65, 1.0, 0.35))
                        : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                    Text {
                        anchors.centerIn: parent
                        text: (root.timeSettings && root.timeSettings.searching) ? "…" : "Search"
                        font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    HoverHandler { id: searchBtnHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (root.timeSettings) root.timeSettings.searchLocation(searchInput.text) }
                }
            }

            // Geocoding search results (click stages into draft)
            ColumnLayout {
                visible: root.timeSettings && root.timeSettings.searchResults && root.timeSettings.searchResults.length > 0
                Layout.fillWidth: true
                spacing: Math.round(4 / timeLocRoot.screenScale)

                Repeater {
                    model: root.timeSettings ? root.timeSettings.searchResults : []
                    delegate: Rectangle {
                        id: resRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(32 / timeLocRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / timeLocRoot.screenScale)
                        color: resHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05)

                        RowLayout {
                            anchors { fill: parent; leftMargin: Math.round(10 / timeLocRoot.screenScale); rightMargin: Math.round(10 / timeLocRoot.screenScale) }
                            spacing: Math.round(8 / timeLocRoot.screenScale)
                            Text {
                                Layout.fillWidth: true
                                text: resRow.modelData.name || ""
                                font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                                elide: Text.ElideRight
                            }
                            Text {
                                text: resRow.modelData.lat + ", " + resRow.modelData.lon
                                font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }
                        HoverHandler { id: resHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (timeLocRoot.panel) {
                                    timeLocRoot.panel.draftLocationName = resRow.modelData.name || "";
                                    timeLocRoot.panel.draftLat = String(resRow.modelData.lat);
                                    timeLocRoot.panel.draftLon = String(resRow.modelData.lon);
                                }
                                if (root.timeSettings) root.timeSettings.searchResults = [];
                                searchInput.text = "";
                            }
                        }
                    }
                }
            }

            // Manual Lat / Lon inputs (staged into draft as you edit)
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / timeLocRoot.screenScale)

                Text {
                    text: "LAT"
                    font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(28 / timeLocRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / timeLocRoot.screenScale)
                    color: Qt.rgba(0, 0, 0, 0.22)
                    border.width: 1
                    border.color: latInput.activeFocus ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                    TextInput {
                        id: latInput
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        verticalAlignment: TextInput.AlignVCenter
                        text: timeLocRoot.curLat
                        onTextEdited: if (timeLocRoot.panel) timeLocRoot.panel.draftLat = text
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    }
                }
                Text {
                    text: "LON"
                    font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(28 / timeLocRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / timeLocRoot.screenScale)
                    color: Qt.rgba(0, 0, 0, 0.22)
                    border.width: 1
                    border.color: lonInput.activeFocus ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                    TextInput {
                        id: lonInput
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        verticalAlignment: TextInput.AlignVCenter
                        text: timeLocRoot.curLon
                        onTextEdited: if (timeLocRoot.panel) timeLocRoot.panel.draftLon = text
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    }
                }
            }

            Text {
                visible: root.timeSettings && root.timeSettings.statusMessage !== ""
                text: root.timeSettings ? root.timeSettings.statusMessage : ""
                font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
        }
    }

    // Weather Display Preferences Card (temperature/wind units & visible widget items)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: weatherDispCol.implicitHeight + Math.round(24 / timeLocRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / timeLocRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        readonly property string curTempUnit: timeLocRoot.panel
            ? timeLocRoot.panel.draftTempUnit
            : (root.timeSettings ? root.timeSettings.tempUnit : "both")
        readonly property string curWindUnit: timeLocRoot.panel
            ? timeLocRoot.panel.draftWindUnit
            : (root.timeSettings ? root.timeSettings.windUnit : "kmh")

        ColumnLayout {
            id: weatherDispCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / timeLocRoot.screenScale)
            }
            spacing: Math.round(10 / timeLocRoot.screenScale)

            Text {
                text: "WEATHER DISPLAY"
                font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                font.bold: true
                font.letterSpacing: 1.4
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            // Temperature Unit row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / timeLocRoot.screenScale)

                Text {
                    Layout.fillWidth: true
                    text: "Temperature"
                    font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }

                Repeater {
                    model: [
                        { id: "C", label: "°C" },
                        { id: "F", label: "°F" },
                        { id: "both", label: "Both" }
                    ]
                    delegate: Rectangle {
                        id: tempUnitBtn
                        required property var modelData
                        readonly property bool sel: weatherDispCol.parent.curTempUnit === modelData.id
                        Layout.preferredWidth: Math.round(52 / timeLocRoot.screenScale)
                        Layout.preferredHeight: Math.round(26 / timeLocRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / timeLocRoot.screenScale)
                        color: sel
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                            : (tuHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            anchors.centerIn: parent
                            text: tempUnitBtn.modelData.label
                            font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                            font.bold: tempUnitBtn.sel
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: tempUnitBtn.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { id: tuHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (timeLocRoot.panel) timeLocRoot.panel.draftTempUnit = tempUnitBtn.modelData.id }
                    }
                }
            }

            // Wind Speed Unit row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / timeLocRoot.screenScale)

                Text {
                    Layout.fillWidth: true
                    text: "Wind Speed"
                    font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }

                Repeater {
                    model: [
                        { id: "kmh", label: "km/h" },
                        { id: "mph", label: "mph" }
                    ]
                    delegate: Rectangle {
                        id: windUnitBtn
                        required property var modelData
                        readonly property bool sel: weatherDispCol.parent.curWindUnit === modelData.id
                        Layout.preferredWidth: Math.round(58 / timeLocRoot.screenScale)
                        Layout.preferredHeight: Math.round(26 / timeLocRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / timeLocRoot.screenScale)
                        color: sel
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                            : (wuHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: sel ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            anchors.centerIn: parent
                            text: windUnitBtn.modelData.label
                            font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                            font.bold: windUnitBtn.sel
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: windUnitBtn.sel ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { id: wuHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (timeLocRoot.panel) timeLocRoot.panel.draftWindUnit = windUnitBtn.modelData.id }
                    }
                }
            }

            // Visible Weather Widget Items toggle chips
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 / timeLocRoot.screenScale)

                Text {
                    text: "Displayed Details"
                    font.pixelSize: Math.round(11 / timeLocRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / timeLocRoot.screenScale)

                    Repeater {
                        model: [
                            { key: "feels", label: "Feels Like", icon: "thermostat" },
                            { key: "humidity", label: "Humidity", icon: "water_drop" },
                            { key: "wind", label: "Wind", icon: "air" },
                            { key: "uv", label: "UV Index", icon: "wb_sunny" },
                            { key: "sun", label: "Sun Times", icon: "wb_twilight" }
                        ]
                        delegate: Rectangle {
                            id: detailChip
                            required property var modelData
                            readonly property bool active: {
                                if (!timeLocRoot.panel) return true;
                                if (modelData.key === "feels") return timeLocRoot.panel.draftShowFeelsLike;
                                if (modelData.key === "humidity") return timeLocRoot.panel.draftShowHumidity;
                                if (modelData.key === "wind") return timeLocRoot.panel.draftShowWind;
                                if (modelData.key === "uv") return timeLocRoot.panel.draftShowUv;
                                return timeLocRoot.panel.draftShowSunTimes;
                            }
                            height: Math.round(26 / timeLocRoot.screenScale)
                            width: chipRow.implicitWidth + Math.round(14 / timeLocRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(7 / timeLocRoot.screenScale)
                            color: active
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                                : (chipHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05))
                            border.width: 1
                            border.color: active
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.70) : Qt.rgba(0.55, 0.65, 1.0, 0.70))
                                : Qt.rgba(1, 1, 1, 0.08)

                            RowLayout {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: Math.round(4 / timeLocRoot.screenScale)
                                Icon {
                                    icon: detailChip.modelData.icon
                                    font.pixelSize: Math.round(12 / timeLocRoot.screenScale)
                                    color: detailChip.active
                                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                                Text {
                                    text: detailChip.modelData.label
                                    font.pixelSize: Math.round(10 / timeLocRoot.screenScale)
                                    font.weight: detailChip.active ? Font.DemiBold : Font.Normal
                                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                    color: detailChip.active
                                        ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                            }
                            HoverHandler { id: chipHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    if (!timeLocRoot.panel) return;
                                    const k = detailChip.modelData.key;
                                    if (k === "feels") timeLocRoot.panel.draftShowFeelsLike = !timeLocRoot.panel.draftShowFeelsLike;
                                    else if (k === "humidity") timeLocRoot.panel.draftShowHumidity = !timeLocRoot.panel.draftShowHumidity;
                                    else if (k === "wind") timeLocRoot.panel.draftShowWind = !timeLocRoot.panel.draftShowWind;
                                    else if (k === "uv") timeLocRoot.panel.draftShowUv = !timeLocRoot.panel.draftShowUv;
                                    else if (k === "sun") timeLocRoot.panel.draftShowSunTimes = !timeLocRoot.panel.draftShowSunTimes;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
