import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Display(s) submenu staging scale, rotation, and gaming monitor until Accept.
ColumnLayout {
    id: displayRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property var screensList: root.normalScreens || []
    readonly property bool multiDisplay: screensList.length > 1
    readonly property var scaleOptions: [1.0, 1.25, 1.5]
    readonly property var rotationOptions: [0, 1, 2, 3]
    readonly property string selectedGamingMon: displayRoot.panel
        ? (displayRoot.panel.draftGamingMonitor || "")
        : (root.mainScreenName || "")

    Text {
        text: displayRoot.multiDisplay ? "DISPLAYS" : "DISPLAY"
        font.pixelSize: Math.round(10 / displayRoot.screenScale)
        font.bold: true
        font.letterSpacing: 1.5
        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
        color: root.vibe ? root.vibe.accent : "#8EA6FF"
    }

    // Per-monitor gaming designation, scale, and rotation cards bound to staged draft changes.
    Repeater {
        model: displayRoot.screensList
        delegate: Rectangle {
            id: screenCard
            required property var modelData
            readonly property string monName: modelData.name
            readonly property bool isGaming: displayRoot.selectedGamingMon === monName
            readonly property var staged: (displayRoot.panel && displayRoot.panel.draftDisplayChanges && displayRoot.panel.draftDisplayChanges[monName]) || ({})

            Layout.fillWidth: true
            implicitHeight: cardCol.implicitHeight + Math.round(20 / displayRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(10 / displayRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: screenCard.isGaming
                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.45) : Qt.rgba(0.55, 0.65, 1.0, 0.45))
                : Qt.rgba(1, 1, 1, 0.08)

            ColumnLayout {
                id: cardCol
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    margins: Math.round(10 / displayRoot.screenScale)
                }
                spacing: Math.round(8 / displayRoot.screenScale)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8 / displayRoot.screenScale)

                    Text {
                        text: screenCard.monName
                        font.pixelSize: Math.round(12 / displayRoot.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }

                    Text {
                        text: screenCard.modelData.width + "×" + screenCard.modelData.height
                        font.pixelSize: Math.round(10 / displayRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }

                    Item { Layout.fillWidth: true }

                    // Per-monitor Status Bar visibility toggle (staged until Accept)
                    Rectangle {
                        readonly property bool barOn: displayRoot.panel
                            ? displayRoot.panel.isDraftBarEnabled(screenCard.monName)
                            : (root.barLayout ? root.barLayout.isBarEnabledFor(screenCard.monName) : true)
                        Layout.preferredHeight: Math.round(24 / displayRoot.screenScale)
                        implicitWidth: barPillRow.implicitWidth + Math.round(12 / displayRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / displayRoot.screenScale)
                        color: barOn
                            ? (barBtnHov.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                            : (barBtnHov.hovered ? Qt.rgba(0.95, 0.35, 0.45, 0.25) : Qt.rgba(0.95, 0.35, 0.45, 0.14))
                        border.width: 1
                        border.color: barOn ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.95, 0.35, 0.45, 0.45)

                        RowLayout {
                            id: barPillRow
                            anchors.centerIn: parent
                            spacing: Math.round(4 / displayRoot.screenScale)
                            Icon {
                                icon: parent.parent.barOn ? "web_asset" : "web_asset_off"
                                font.pixelSize: Math.round(12 / displayRoot.screenScale)
                                color: parent.parent.barOn
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : (root.vibe ? root.vibe.danger : "#f38ba8")
                            }
                            Text {
                                text: parent.parent.barOn ? "Bar On" : "Bar Off"
                                font.pixelSize: Math.round(10 / displayRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                        }
                        HoverHandler { id: barBtnHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (displayRoot.panel) {
                                    displayRoot.panel.stageBarEnabled(screenCard.monName, !parent.barOn);
                                }
                            }
                        }
                    }

                    // Gaming Monitor selector pill (staged until Accept)
                    Rectangle {
                        Layout.preferredHeight: Math.round(24 / displayRoot.screenScale)
                        implicitWidth: gamingPillRow.implicitWidth + Math.round(14 / displayRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / displayRoot.screenScale)
                        color: screenCard.isGaming
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.28) : Qt.rgba(0.55, 0.65, 1.0, 0.28))
                            : (gamingHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: screenCard.isGaming
                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                            : Qt.rgba(1, 1, 1, 0.10)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            id: gamingPillRow
                            anchors.centerIn: parent
                            spacing: Math.round(5 / displayRoot.screenScale)
                            Icon {
                                icon: "sports_esports"
                                font.pixelSize: Math.round(13 / displayRoot.screenScale)
                                color: screenCard.isGaming
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            Text {
                                text: screenCard.isGaming ? "Gaming Monitor" : "Set Gaming"
                                font.pixelSize: Math.round(10 / displayRoot.screenScale)
                                font.bold: screenCard.isGaming
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: screenCard.isGaming
                                    ? (root.vibe ? root.vibe.text : "#F5F3F7")
                                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                        }
                        HoverHandler { id: gamingHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (displayRoot.panel) displayRoot.panel.draftGamingMonitor = screenCard.monName;
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / displayRoot.screenScale)
                    Text {
                        Layout.fillWidth: true
                        text: "Scale"
                        font.pixelSize: Math.round(11 / displayRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    Repeater {
                        model: displayRoot.scaleOptions
                        delegate: Rectangle {
                            id: scaleBtn
                            required property real modelData
                            readonly property bool selected: screenCard.staged.scale !== undefined
                                && Math.abs(screenCard.staged.scale - modelData) < 0.01

                            Layout.preferredWidth: Math.round(48 / displayRoot.screenScale)
                            Layout.preferredHeight: Math.round(26 / displayRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(6 / displayRoot.screenScale)
                            color: selected
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                                : (scaleHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                            border.width: selected ? 1 : 0
                            border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            Text {
                                anchors.centerIn: parent
                                text: Math.round(scaleBtn.modelData * 100) + "%"
                                font.pixelSize: Math.round(10 / displayRoot.screenScale)
                                font.bold: scaleBtn.selected
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                            HoverHandler { id: scaleHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: if (displayRoot.panel) displayRoot.panel.stageDisplayChange(screenCard.monName, "scale", scaleBtn.modelData)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(6 / displayRoot.screenScale)
                    Text {
                        Layout.fillWidth: true
                        text: "Rotation"
                        font.pixelSize: Math.round(11 / displayRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    Repeater {
                        model: displayRoot.rotationOptions
                        delegate: Rectangle {
                            id: rotBtn
                            required property int modelData
                            readonly property bool selected: screenCard.staged.transform !== undefined
                                && screenCard.staged.transform === modelData

                            Layout.preferredWidth: Math.round(44 / displayRoot.screenScale)
                            Layout.preferredHeight: Math.round(26 / displayRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(6 / displayRoot.screenScale)
                            color: selected
                                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.30) : Qt.rgba(0.55, 0.65, 1.0, 0.30))
                                : (rotHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                            border.width: selected ? 1 : 0
                            border.color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            Text {
                                anchors.centerIn: parent
                                text: (rotBtn.modelData * 90) + "°"
                                font.pixelSize: Math.round(10 / displayRoot.screenScale)
                                font.bold: rotBtn.selected
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                            }
                            HoverHandler { id: rotHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: if (displayRoot.panel) displayRoot.panel.stageDisplayChange(screenCard.monName, "transform", rotBtn.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: "Gaming Monitor sets the XWayland primary display, Gamescope output, and Workspace 1 on Accept."
        font.pixelSize: Math.round(10 / displayRoot.screenScale)
        font.family: root.vibe ? root.vibe.fontBody : "Inter"
        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    }
}
