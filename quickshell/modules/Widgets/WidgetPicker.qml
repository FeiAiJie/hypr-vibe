import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Draggable unlock-mode picker for adding desktop widgets to a workspace.
PanelWindow {
    id: pickerWindow

    property var modelData
    screen: modelData

    readonly property int currentWs: (root.ws && pickerWindow.screen && root.ws.byScreen[pickerWindow.screen.name] !== undefined)
        ? root.ws.byScreen[pickerWindow.screen.name] : -1
    readonly property bool shown: root.isWorkspaceUnlocked(currentWs)

    visible: root.isHyprland && (pickerWindow.shown || card.opacity > 0)
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-widget-picker"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors { top: true; left: true }

    // Click-through mask when hidden so closed picker never blocks input.
    Item {
        id: emptyMask
        visible: false
        width: 0
        height: 0
    }
    Region {
        id: emptyMaskRegion
        item: emptyMask
    }
    mask: pickerWindow.shown ? null : emptyMaskRegion

    readonly property string barEdge: (root.barEdgeFor && pickerWindow.screen) ? root.barEdgeFor(pickerWindow.screen) : "top"
    readonly property real barThickness: (root.barHeightFor && pickerWindow.screen) ? root.barHeightFor(pickerWindow.screen) : 34
    readonly property real minX: (barEdge === "left" ? barThickness : 0) + 8
    readonly property real maxX: Math.max(minX, (pickerWindow.screen ? pickerWindow.screen.width : 1920) - card.width - (barEdge === "right" ? barThickness : 0) - 8)
    readonly property real minY: (barEdge === "top" ? barThickness : 0) + 8
    readonly property real maxY: Math.max(minY, (pickerWindow.screen ? pickerWindow.screen.height : 1080) - card.height - (barEdge === "bottom" ? barThickness : 0) - 8)

    property point popupPos: Qt.point(
        (pickerWindow.screen ? pickerWindow.screen.width : 1920) - 220 - 12,
        barThickness + 12)
    margins.top: Math.round(Math.max(minY, Math.min(maxY, popupPos.y)))
    margins.left: Math.round(Math.max(minX, Math.min(maxX, popupPos.x)))

    implicitWidth: card.visible ? 220 : 1
    implicitHeight: card.visible ? (contentCol.implicitHeight + 24) : 1

    readonly property var allWidgets: [
        { id: "system-usage", label: "Usage", icon: "speed" },
        { id: "system-temps", label: "Temps", icon: "thermostat" },
        { id: "system-storage", label: "Storage", icon: "sd_storage" },
        { id: "now-playing", label: "Now Playing", icon: "music_note" },
        { id: "time", label: "Time", icon: "schedule" },
        { id: "calendar", label: "Calendar", icon: "calendar_month" },
        { id: "weather", label: "Weather", icon: "cloud" },
        { id: "archnote", label: "ArchNote", icon: "edit_note" },
        { id: "app-usage", label: "App Usage", icon: "insights" },
        { id: "calculator", label: "Calculator", icon: "calculate" },
        { id: "coffee-timer", label: "Coffee", icon: "coffee" },
        { id: "network-status", label: "Network", icon: "wifi" },
        { id: "flashcard", label: "Flashcards", icon: "style" },
        { id: "lyrics", label: "Lyrics", icon: "lyrics" },
        { id: "quick-toggles", label: "Toggles", icon: "tune" }
    ]

    readonly property var candidates: allWidgets.filter(function(a) {
        return !root.widgetLayout || !root.widgetLayout.isEnabledForWorkspace(a.id, pickerWindow.screen);
    })

    Rectangle {
        id: card
        width: 220
        height: contentCol.implicitHeight + 24
        radius: root.sharpCorners ? 0 : 12
        color: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.92)
        border.width: 1
        border.color: root.vibe ? root.vibe.accent : "#8EA6FF"

        scale: pickerWindow.shown ? 1.0 : 0.94
        opacity: pickerWindow.shown ? 1.0 : 0.0
        visible: opacity > 0
        clip: true
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 140 } }

        ColumnLayout {
            id: contentCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 8

            // Draggable header bar repositioning the picker via cursorpos.
            Item {
                Layout.fillWidth: true
                implicitHeight: headerLabel.implicitHeight

                Text {
                    id: headerLabel
                    text: "ADD WIDGET — drag to move"
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.5
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }

                DragHandler {
                    id: headerDrag
                    target: null
                    grabPermissions: PointerHandler.TakeOverForbidden
                    property point startMargin
                    property point startCursor

                    onActiveChanged: {
                        if (active) {
                            startMargin = pickerWindow.popupPos;
                            dragCursorStart.running = false;
                            dragCursorStart.running = true;
                        } else {
                            dragPoll.stop();
                        }
                    }
                }
                Process {
                    id: dragCursorStart
                    command: ["hyprctl", "cursorpos"]
                    running: false
                    stdout: StdioCollector {
                        onStreamFinished: {
                            const parts = text.trim().split(",");
                            if (parts.length < 2) return;
                            const sx = parseInt(parts[0], 10);
                            const sy = parseInt(parts[1], 10);
                            if (isNaN(sx) || isNaN(sy)) return;
                            headerDrag.startCursor = Qt.point(sx, sy);
                            if (headerDrag.active) dragPoll.start();
                        }
                    }
                }
                Timer {
                    id: dragPoll
                    interval: 16
                    repeat: true
                    running: false
                    onTriggered: if (headerDrag.active) dragCursorQuery.running = true
                }
                Process {
                    id: dragCursorQuery
                    command: ["hyprctl", "cursorpos"]
                    running: false
                    stdout: StdioCollector {
                        onStreamFinished: {
                            if (!headerDrag.active) return;
                            const parts = text.trim().split(",");
                            if (parts.length < 2) return;
                            const curX = parseInt(parts[0], 10);
                            const curY = parseInt(parts[1], 10);
                            if (isNaN(curX) || isNaN(curY)) return;
                            let newX = Math.round(headerDrag.startMargin.x + (curX - headerDrag.startCursor.x));
                            let newY = Math.round(headerDrag.startMargin.y + (curY - headerDrag.startCursor.y));
                            newX = Math.max(pickerWindow.minX, Math.min(pickerWindow.maxX, newX));
                            newY = Math.max(pickerWindow.minY, Math.min(pickerWindow.maxY, newY));
                            pickerWindow.popupPos = Qt.point(newX, newY);
                        }
                    }
                }
            }

            Text {
                visible: pickerWindow.candidates.length === 0
                text: "All added to this workspace"
                font.pixelSize: 10
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                wrapMode: Text.WordWrap
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: pickerWindow.candidates
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        width: 60; height: 54; radius: root.sharpCorners ? 0 : 8
                        color: tileHov.hovered
                            ? Qt.rgba(1, 1, 1, 0.10)
                            : Qt.rgba(1, 1, 1, 0.05)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        ColumnLayout {
                            anchors { fill: parent; margins: 4 }
                            spacing: 2
                            Icon {
                                Layout.alignment: Qt.AlignHCenter
                                icon: tile.modelData.icon
                                font.pixelSize: 18
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.label
                                font.pixelSize: 9
                                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }
                        HoverHandler { id: tileHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: if (root.widgetLayout) root.widgetLayout.addToCurrentWorkspace(tile.modelData.id, pickerWindow.screen)
                        }
                    }
                }
            }
        }
    }
}
