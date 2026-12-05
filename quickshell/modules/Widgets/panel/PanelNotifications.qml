import QtQuick
import QtQuick.Layouts
import Quickshell

// Notification history list with relative timestamps and dismiss controls.
ColumnLayout {
    id: notifPanel
    property real screenScale: 1.0
    spacing: Math.round(8 / screenScale)

    readonly property var history: root.notifPopups ? root.notifPopups.history : []

    // Periodically increments to refresh relative notification timestamps.
    property int relabelTick: 0
    Timer {
        interval: 30000
        running: notifPanel.visible && notifPanel.history.length > 0
        repeat: true
        onTriggered: notifPanel.relabelTick += 1
    }

    function relativeTime(ms, _tick) {
        const diff = Math.max(0, Date.now() - ms);
        const s = Math.floor(diff / 1000);
        if (s < 60) return "just now";
        const m = Math.floor(s / 60);
        if (m < 60) return m + "m ago";
        const h = Math.floor(m / 60);
        if (h < 24) return h + "h ago";
        return Math.floor(h / 24) + "d ago";
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            text: "Notifications"
            font.pixelSize: Math.round(16 / notifPanel.screenScale)
            font.bold: true
            font.family: (root.vibe && root.vibe.fontHeading) ? root.vibe.fontHeading : "Manrope"
            color: root.vibe ? root.vibe.text : "#EEEEF2"
            Layout.fillWidth: true
        }
        Text {
            visible: notifPanel.history.length > 0
            text: "Clear all"
            font.pixelSize: Math.round(12 / notifPanel.screenScale)
            font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
            color: clearHov.hovered
                ? (root.vibe ? root.vibe.text : "#EEEEF2")
                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
            Behavior on color { ColorAnimation { duration: 100 } }
            HoverHandler { id: clearHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: if (root.notifPopups) root.notifPopups.clearHistory() }
        }
    }

    // Placeholder shown when notification history is empty.
    ColumnLayout {
        visible: notifPanel.history.length === 0
        Layout.fillWidth: true
        Layout.topMargin: Math.round(24 / notifPanel.screenScale)
        spacing: Math.round(6 / notifPanel.screenScale)
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "No notifications yet"
            font.pixelSize: Math.round(13 / notifPanel.screenScale)
            font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
        }
    }

    // Flat notification history list scrolled by the parent container.
    ColumnLayout {
        id: historyCol
        visible: notifPanel.history.length > 0
        Layout.fillWidth: true
        spacing: Math.round(4 / notifPanel.screenScale)

        Repeater {
            model: notifPanel.history

            delegate: Rectangle {
                id: row
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: rowContent.implicitHeight + Math.round(12 / notifPanel.screenScale)
                radius: Math.round(8 / notifPanel.screenScale)
                color: root.vibe ? root.vibe.surfaceContainer : "#181B24"

                ColumnLayout {
                    id: rowContent
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    anchors.margins: Math.round(6 / notifPanel.screenScale)
                    spacing: 1

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(6 / notifPanel.screenScale)

                        Text {
                            text: row.modelData.appName
                            font.pixelSize: Math.round(10 / notifPanel.screenScale)
                            font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                        }

                        // Stacks dismiss button above the timestamp.
                        ColumnLayout {
                            spacing: 0
                            Layout.alignment: Qt.AlignTop

                            Item {
                                Layout.alignment: Qt.AlignRight
                                implicitWidth: Math.round(22 / notifPanel.screenScale)
                                implicitHeight: Math.round(22 / notifPanel.screenScale)
                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    font.pixelSize: Math.round(12 / notifPanel.screenScale)
                                    color: closeHov.hovered
                                        ? (root.vibe ? root.vibe.text : "#EEEEF2")
                                        : (root.vibe ? root.vibe.textMuted : "#6E6D82")
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                                HoverHandler { id: closeHov; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: if (root.notifPopups) root.notifPopups.removeHistoryEntry(row.modelData.key) }
                            }

                            Text {
                                Layout.alignment: Qt.AlignRight
                                text: notifPanel.relativeTime(row.modelData.time, notifPanel.relabelTick)
                                font.pixelSize: Math.round(10 / notifPanel.screenScale)
                                font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }
                    }

                    Text {
                        text: (row.modelData.count > 1 ? "[" + row.modelData.count + "] " : "") + row.modelData.summary
                        font.pixelSize: Math.round(13 / notifPanel.screenScale)
                        font.bold: true
                        font.family: (root.vibe && root.vibe.fontHeading) ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#EEEEF2"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: row.modelData.body !== ""
                        text: row.modelData.body
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(11 / notifPanel.screenScale)
                        font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
