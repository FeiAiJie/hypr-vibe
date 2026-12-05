import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../Widgets"

// Renders a full-screen power action confirmation modal across all monitors.
Item {
    id: confirmRoot

    Process {
        id: confirmProc
        command: []
        property string pendingLabel: ""
        stderr: StdioCollector { id: confirmErr }
        onExited: (code) => {
            if (code !== 0) {
                const msg = (confirmErr.text || "").trim() || ("Exited with code " + code);
                notifyProc.running = false;
                notifyProc.command = ["notify-send", "-u", "critical", (confirmProc.pendingLabel || "Power Action") + " Failed", msg];
                notifyProc.running = true;
            }
        }
    }
    Process { id: notifyProc; command: [] }

    // Runs the pending power action command and dismisses the modal.
    function execPending() {
        if (!root.powerConfirmPending) return
        const cmd = root.powerConfirmPending.cmd
        const label = root.powerConfirmPending.label || "Power Action"
        root.powerConfirmOpen    = false
        root.powerConfirmPending = null
        confirmProc.running = false
        confirmProc.pendingLabel = label
        confirmProc.command = cmd
        confirmProc.running = true
    }

    // Instantiates one confirmation overlay per connected screen.
    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: confirmWin
            required property var modelData
            readonly property bool isPrimary: modelData === root.mainScreen
            readonly property real screenScale: root.screenScaleFor(modelData)

            visible: root.powerConfirmOpen && root.isHyprland
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-powerdim"
            WlrLayershell.keyboardFocus: isPrimary ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            screen: modelData

            // Backdrop scrim that dims the screen and cancels on click.
            Rectangle {
                id: dimScrim
                anchors.fill: parent
                z: 0
                color: Qt.rgba(0, 0, 0, 0.60)
                opacity: 0
                NumberAnimation { id: dimAnim; target: dimScrim; property: "opacity"; to: 1.0; duration: 260; easing.type: Easing.OutCubic }
                Timer           { id: dimTimer; interval: 90; onTriggered: dimAnim.start() }
                Connections {
                    target: root
                    function onPowerConfirmOpenChanged() {
                        if (root.powerConfirmOpen) {
                            dimScrim.opacity = 0
                            dimTimer.restart()
                        } else {
                            dimTimer.stop()
                            dimAnim.stop()
                            dimScrim.opacity = 0
                        }
                    }
                }
                MouseArea { anchors.fill: parent; onClicked: root.powerConfirmOpen = false }
            }

            // Centered glass dialog card with primary-screen shortcuts.
            Rectangle {
                id: card
                anchors.centerIn: parent
                z: 1
                width: Math.round(320 / confirmWin.screenScale)
                height: cardCol.implicitHeight + Math.round(56 / confirmWin.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(20 / confirmWin.screenScale)
                color: root.vibe ? root.vibe.surfaceVariant : Qt.rgba(0.1, 0.1, 0.15, 0.88)
                border.width: 0
                focus: confirmWin.isPrimary
                scale: 0.01
                opacity: 0
                NumberAnimation { id: scaleAnim; target: card; property: "scale";   to: 1.0; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
                NumberAnimation { id: opacAnim;  target: card; property: "opacity"; to: 1.0; duration: 180 }

                // Swallows clicks on the card so dimScrim underneath does not dismiss it.
                MouseArea {
                    anchors.fill: parent
                    onClicked: (event) => event.accepted = true
                }

                GlassSheen {
                    highlight: root.vibe ? root.vibe.sheenHighlight : Qt.rgba(1, 1, 1, 0.10)
                    shadow: root.vibe ? root.vibe.sheenShadow : Qt.rgba(0, 0, 0, 0.10)
                }

                Connections {
                    target: root
                    function onPowerConfirmOpenChanged() {
                        if (root.powerConfirmOpen) {
                            card.scale = 0.01
                            card.opacity = 0
                            scaleAnim.start()
                            opacAnim.start()
                            if (confirmWin.isPrimary) card.forceActiveFocus()
                        } else {
                            scaleAnim.stop()
                            opacAnim.stop()
                            card.scale = 0.01
                            card.opacity = 0
                        }
                    }
                }

                Keys.onEscapePressed: root.powerConfirmOpen = false
                Keys.onReturnPressed: confirmRoot.execPending()

                ColumnLayout {
                    id: cardCol
                    anchors {
                        left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                        margins: Math.round(28 / confirmWin.screenScale)
                    }
                    spacing: Math.round(14 / confirmWin.screenScale)

                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        icon: root.powerConfirmPending ? root.powerConfirmPending.icon : ""
                        font.pixelSize: Math.round(44 / confirmWin.screenScale)
                        color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.powerConfirmPending ? root.powerConfirmPending.label : ""
                        font.pixelSize: Math.round(18 / confirmWin.screenScale)
                        font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Are you sure?"
                        font.pixelSize: Math.round(11 / confirmWin.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        bottomPadding: Math.round(4 / confirmWin.screenScale)
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(10 / confirmWin.screenScale)
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(40 / confirmWin.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(12 / confirmWin.screenScale)
                            color: cancelHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                            Behavior on color { ColorAnimation { duration: 100 } }
                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                font.pixelSize: Math.round(12 / confirmWin.screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                            HoverHandler { id: cancelHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.powerConfirmOpen = false }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(40 / confirmWin.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(12 / confirmWin.screenScale)
                            color: confirmHov.hovered
                                ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55, root.vibe ? root.vibe.accent.g : 0.65, root.vibe ? root.vibe.accent.b : 1.0, 0.32)
                                : Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55, root.vibe ? root.vibe.accent.g : 0.65, root.vibe ? root.vibe.accent.b : 1.0, 0.18)
                            Behavior on color { ColorAnimation { duration: 100 } }
                            Text {
                                anchors.centerIn: parent
                                text: "Confirm"
                                font.pixelSize: Math.round(12 / confirmWin.screenScale)
                                font.bold: true
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: root.vibe ? root.vibe.accent : "#8EA6FF"
                            }
                            HoverHandler { id: confirmHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: confirmRoot.execPending() }
                        }
                    }
                }
            }
        }
    }
}
