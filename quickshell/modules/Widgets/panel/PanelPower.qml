import QtQuick
import QtQuick.Layouts
import "../"

// Power action grid triggering the full-screen confirmation modal.
Item {
    id: powerPanel
    property real screenScale: 1.0
    implicitHeight: cardLayout.implicitHeight + Math.round(16 / screenScale)

    Rectangle {
        anchors.fill: parent
        radius: Math.round(10 / powerPanel.screenScale)
        color: root.vibe ? root.vibe.surfaceVariant : "#181B24"
        border.width: 0

        ColumnLayout {
            id: cardLayout
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(8 / powerPanel.screenScale)
            }
            spacing: Math.round(6 / powerPanel.screenScale)

            Text {
                text: "POWER"
                font.pixelSize: Math.round(9 / powerPanel.screenScale)
                font.bold: true; font.letterSpacing: 1.5
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                uniformCellWidths: true
                rowSpacing: Math.round(8 / powerPanel.screenScale)
                columnSpacing: Math.round(8 / powerPanel.screenScale)

                Repeater {
                    model: [
                        { icon: "lock",               label: "Lock",      cmd: ["bash", "-c", "\"$HOME/.config/hypr/scripts/lock.sh\""] },
                        { icon: "bedtime",            label: "Suspend",   cmd: ["bash", "-c", "systemctl suspend || systemctl suspend -i"] },
                        { icon: "snooze",             label: "Hibernate", cmd: ["bash", "-c", "systemctl hibernate || systemctl hibernate -i"] },
                        { icon: "logout",             label: "Log Out",   cmd: ["bash", "-c", "uwsm check is-active >/dev/null 2>&1 && uwsm stop || hyprctl dispatch 'hl.dsp.exit()'"] },
                        { icon: "restart_alt",        label: "Reboot",    cmd: ["bash", "-c", "systemctl reboot || systemctl reboot -i"] },
                        { icon: "power_settings_new", label: "Shutdown",  cmd: ["bash", "-c", "systemctl poweroff || systemctl poweroff -i"] }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(60 / powerPanel.screenScale)
                        radius: Math.round(8 / powerPanel.screenScale)
                        color: hovHandler.hovered
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.18) : Qt.rgba(1, 1, 1, 0.12))
                            : Qt.rgba(1, 1, 1, 0.04)
                        border.color: root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.10)
                        border.width: hovHandler.hovered ? 1 : 0
                        Behavior on color { ColorAnimation { duration: 120 } }

                        ColumnLayout {
                            id: innerCol
                            anchors.centerIn: parent
                            spacing: Math.round(5 / powerPanel.screenScale)
                            property real liftY: hovHandler.hovered ? -4 : 0
                            Behavior on liftY { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            transform: Translate { y: innerCol.liftY }

                            Icon {
                                Layout.alignment: Qt.AlignHCenter
                                icon: modelData.icon
                                font.pixelSize: Math.round(20 / powerPanel.screenScale)
                                color: hovHandler.hovered
                                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                    : (root.vibe ? root.vibe.text : "#F5F3F7")
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.label
                                font.pixelSize: Math.round(9 / powerPanel.screenScale)
                                font.letterSpacing: 0.5
                                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            }
                        }

                        HoverHandler { id: hovHandler; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                root.powerConfirmPending = {
                                    icon:  modelData.icon,
                                    label: modelData.label,
                                    cmd:   modelData.cmd
                                }
                                root.powerConfirmOpen = true
                            }
                        }
                    }
                }
            }
        }
    }
}
