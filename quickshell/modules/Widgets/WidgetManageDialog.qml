import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "base"

// Floating management dialog positioned beside the selected desktop widget.
PanelWindow {
    id: dialogWindow

    property var modelData
    screen: modelData

    readonly property bool onThisScreen: root.selectedWidgetScreen === dialogWindow.screen
    readonly property string widgetId: onThisScreen ? root.selectedWidgetId : ""
    readonly property bool shown: widgetId !== ""

    readonly property var rowWidgetIds: ["system-usage", "system-temps", "system-storage"]
    readonly property bool hasRows: rowWidgetIds.indexOf(widgetId) >= 0
    readonly property var labels: ({
        "system-usage": "Usage", "system-temps": "Temps", "system-storage": "Storage",
        "now-playing": "Now Playing", "time": "Time", "calendar": "Calendar",
        "weather": "Weather", "archnote": "ArchNote", "app-usage": "App Usage",
        "calculator": "Calculator", "coffee-timer": "Coffee",
        "network-status": "Network", "flashcard": "Flashcards",
        "lyrics": "Synced Lyrics", "quick-toggles": "Quick Toggles"
    })
    readonly property var defaultRows: ({ "system-usage": 4, "system-temps": 4, "system-storage": 2 })

    property int pendingRows: 4
    onWidgetIdChanged: if (hasRows && root.widgetLayout) pendingRows = root.widgetLayout.columnsFor(widgetId, defaultRows[widgetId] || 4)

    visible: root.isHyprland && dialogWindow.shown
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-widget-manage"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    anchors { top: true; left: true }

    // Click-through mask when hidden so closed dialog never blocks input.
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
    mask: dialogWindow.shown ? null : emptyMaskRegion

    // Resolves screen-scoped position and size of the selected widget.
    readonly property var widgetPos: (root.widgetLayout && shown) ? root.widgetLayout.positionEntryFor(widgetId, dialogWindow.screen) : null
    readonly property var widgetSize: (root.widgetLayout && shown) ? root.widgetLayout.sizeEntryFor(widgetId, dialogWindow.screen) : null
    readonly property real screenW: dialogWindow.screen ? dialogWindow.screen.width : 1920
    readonly property real screenH: dialogWindow.screen ? dialogWindow.screen.height : 1080

    readonly property string barEdge: (root.barEdgeFor && dialogWindow.screen) ? root.barEdgeFor(dialogWindow.screen) : "top"
    readonly property real barThickness: (root.barHeightFor && dialogWindow.screen) ? root.barHeightFor(dialogWindow.screen) : 34
    readonly property real gap: 12
    readonly property point popupPos: {
        if (!widgetPos || !widgetSize) return Qt.point(screenW / 2, screenH / 2);
        const minX = (barEdge === "left" ? barThickness : 0) + 8;
        const maxX = Math.max(minX, screenW - card.implicitWidth - (barEdge === "right" ? barThickness : 0) - 8);
        const minY = (barEdge === "top" ? barThickness : 0) + 8;
        const maxY = Math.max(minY, screenH - card.implicitHeight - (barEdge === "bottom" ? barThickness : 0) - 8);
        let x = widgetPos.cx + widgetSize.w / 2 + gap;
        if (x + card.implicitWidth + gap > screenW) x = widgetPos.cx - widgetSize.w / 2 - gap - card.implicitWidth;
        const y = widgetPos.cy - card.implicitHeight / 2;
        return Qt.point(
            Math.round(Math.max(minX, Math.min(maxX, x))),
            Math.round(Math.max(minY, Math.min(maxY, y))));
    }
    margins.left: popupPos.x
    margins.top: popupPos.y

    implicitWidth: dialogWindow.shown ? card.implicitWidth : 1
    implicitHeight: dialogWindow.shown ? card.implicitHeight : 1

    Rectangle {
        id: card
        radius: root.sharpCorners ? 0 : 12
        color: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.95)
        border.width: 1
        border.color: root.vibe ? root.vibe.danger : "#F38BA8"

        implicitWidth: dialogWindow.shown ? 180 : 0
        implicitHeight: dialogWindow.shown ? (col.implicitHeight + 24) : 0
        visible: dialogWindow.shown
        clip: true

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 10

            Text {
                text: dialogWindow.labels[dialogWindow.widgetId] || dialogWindow.widgetId
                font.pixelSize: 12
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
            }

            RowLayout {
                visible: dialogWindow.hasRows
                Layout.fillWidth: true
                Text {
                    text: "Columns"
                    font.pixelSize: 11
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                    Layout.fillWidth: true
                }
                ColumnStepper {
                    value: dialogWindow.pendingRows
                    min: 1
                    max: 8
                    onChanged: (n) => dialogWindow.pendingRows = n
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    visible: dialogWindow.hasRows
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: root.sharpCorners ? 0 : 6
                    color: applyHov.hovered
                        ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55, root.vibe ? root.vibe.accent.g : 0.65, root.vibe ? root.vibe.accent.b : 1.0, 0.35)
                        : Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55, root.vibe ? root.vibe.accent.g : 0.65, root.vibe ? root.vibe.accent.b : 1.0, 0.20)
                    Text {
                        anchors.centerIn: parent
                        text: "Apply"
                        font.pixelSize: 10
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    HoverHandler { id: applyHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: if (dialogWindow.hasRows && root.widgetLayout) root.widgetLayout.setColumns(dialogWindow.widgetId, dialogWindow.pendingRows)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: root.sharpCorners ? 0 : 6
                    color: deleteHov.hovered ? Qt.rgba(0.95, 0.22, 0.28, 0.85) : Qt.rgba(0.95, 0.22, 0.28, 0.55)
                    Text {
                        anchors.centerIn: parent
                        text: "Delete"
                        font.pixelSize: 10
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: "#FFFFFF"
                    }
                    HoverHandler { id: deleteHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (root.widgetLayout) root.widgetLayout.removeFromCurrentWorkspace(dialogWindow.widgetId, dialogWindow.screen);
                            root.selectedWidgetId = "";
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: root.sharpCorners ? 0 : 6
                    color: closeHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        anchors.centerIn: parent
                        text: "Close"
                        font.pixelSize: 10
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    HoverHandler { id: closeHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.selectedWidgetId = "" }
                }
            }
        }
    }
}
