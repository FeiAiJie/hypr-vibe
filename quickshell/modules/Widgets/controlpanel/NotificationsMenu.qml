import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"

// Control Center Notifications tab: Do Not Disturb toggle + scrollable history list.
ColumnLayout {
    id: notifMenuRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property var history: root.notifPopups ? root.notifPopups.history : []
    readonly property bool dndEnabled: root.notifPopups ? !!root.notifPopups.dnd : false

    property int relabelTick: 0
    Timer {
        interval: 30000
        running: notifMenuRoot.visible && notifMenuRoot.history.length > 0
        repeat: true
        onTriggered: notifMenuRoot.relabelTick += 1
    }

    Component.onCompleted: {
        if (root.notifPopups) root.notifPopups.markHistoryRead();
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

    // Header actions bar: Do Not Disturb toggle + Clear All button
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(44 / notifMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / notifMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Math.round(12 / notifMenuRoot.screenScale)
                rightMargin: Math.round(10 / notifMenuRoot.screenScale)
            }
            spacing: Math.round(8 / notifMenuRoot.screenScale)

            Icon {
                icon: notifMenuRoot.dndEnabled ? "notifications_off" : "notifications_active"
                font.pixelSize: Math.round(17 / notifMenuRoot.screenScale)
                color: notifMenuRoot.dndEnabled
                    ? (root.vibe ? root.vibe.warning : "#f9e2af")
                    : (root.vibe ? root.vibe.accent : "#8EA6FF")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    text: "Do Not Disturb"
                    font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                    font.weight: Font.DemiBold
                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }
                Text {
                    text: notifMenuRoot.dndEnabled ? "Toast popups silenced (still logged here)" : "Showing desktop notification toasts"
                    font.pixelSize: Math.round(9 / notifMenuRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            Rectangle {
                Layout.preferredWidth: Math.round(52 / notifMenuRoot.screenScale)
                Layout.preferredHeight: Math.round(26 / notifMenuRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(8 / notifMenuRoot.screenScale)
                color: notifMenuRoot.dndEnabled
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                    : (dndHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                border.width: 1
                border.color: notifMenuRoot.dndEnabled
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : Qt.rgba(1, 1, 1, 0.10)

                Text {
                    anchors.centerIn: parent
                    text: notifMenuRoot.dndEnabled ? "On" : "Off"
                    font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                    font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: notifMenuRoot.dndEnabled
                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                HoverHandler { id: dndHov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (root.notifPopups) root.notifPopups.dnd = !root.notifPopups.dnd;
                    }
                }
            }

            Rectangle {
                visible: notifMenuRoot.history.length > 0
                Layout.preferredHeight: Math.round(26 / notifMenuRoot.screenScale)
                implicitWidth: clearLbl.implicitWidth + Math.round(16 / notifMenuRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(8 / notifMenuRoot.screenScale)
                color: clearAllHov.hovered ? Qt.rgba(0.95, 0.35, 0.45, 0.25) : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: clearAllHov.hovered ? Qt.rgba(0.95, 0.35, 0.45, 0.55) : Qt.rgba(1, 1, 1, 0.10)

                Text {
                    id: clearLbl
                    anchors.centerIn: parent
                    text: "Clear All"
                    font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                    font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: clearAllHov.hovered
                        ? (root.vibe ? root.vibe.danger : "#f38ba8")
                        : (root.vibe ? root.vibe.text : "#F5F3F7")
                }
                HoverHandler { id: clearAllHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (root.notifPopups) root.notifPopups.clearHistory() }
            }
        }
    }

    // Empty state placeholder
    Rectangle {
        visible: notifMenuRoot.history.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(180 / notifMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / notifMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.03)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Math.round(8 / notifMenuRoot.screenScale)
            Icon {
                Layout.alignment: Qt.AlignHCenter
                icon: "notifications_none"
                font.pixelSize: Math.round(32 / notifMenuRoot.screenScale)
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                opacity: 0.65
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "All caught up — no notifications"
                font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }
        }
    }

    // Notification history items
    ColumnLayout {
        visible: notifMenuRoot.history.length > 0
        Layout.fillWidth: true
        spacing: Math.round(6 / notifMenuRoot.screenScale)

        Repeater {
            model: notifMenuRoot.history

            delegate: Rectangle {
                id: itemCard
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: cardCol.implicitHeight + Math.round(16 / notifMenuRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(10 / notifMenuRoot.screenScale)
                color: Qt.rgba(1, 1, 1, 0.045)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.08)

                ColumnLayout {
                    id: cardCol
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top
                        margins: Math.round(10 / notifMenuRoot.screenScale)
                    }
                    spacing: Math.round(3 / notifMenuRoot.screenScale)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(6 / notifMenuRoot.screenScale)

                        Text {
                            text: itemCard.modelData.appName || "System"
                            font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                            font.bold: true
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                        }

                        Text {
                            text: notifMenuRoot.relativeTime(itemCard.modelData.time, notifMenuRoot.relabelTick)
                            font.pixelSize: Math.round(10 / notifMenuRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.round(20 / notifMenuRoot.screenScale)
                            Layout.preferredHeight: Math.round(20 / notifMenuRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(6 / notifMenuRoot.screenScale)
                            color: rmHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                            Icon {
                                anchors.centerIn: parent
                                icon: "close"
                                font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                                color: rmHov.hovered
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            HoverHandler { id: rmHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: if (root.notifPopups) root.notifPopups.removeHistoryEntry(itemCard.modelData.key) }
                        }
                    }

                    Text {
                        text: (itemCard.modelData.count > 1 ? "[" + itemCard.modelData.count + "] " : "") + (itemCard.modelData.summary || "")
                        font.pixelSize: Math.round(12 / notifMenuRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        visible: (itemCard.modelData.body || "") !== ""
                        text: itemCard.modelData.body || ""
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(11 / notifMenuRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        maximumLineCount: 3
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
