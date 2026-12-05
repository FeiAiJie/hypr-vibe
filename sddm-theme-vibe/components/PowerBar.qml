// Top-right SDDM status and power action bar.
import QtQuick

Row {
    id: powerBarRoot
    spacing: 12
    height: 32

    property color textColor: "white"
    property string iconFontFamily: "Symbols Nerd Font"

    // Tracks which PowerAction (if any) is currently armed, so arming one
    // disarms any other and a stray click elsewhere always disarms.
    property Item armedAction: null

    // Reusable 32x32 hover-highlighted power icon button. Requires two
    // clicks within armTimeout to fire: a destructive action (suspend,
    // reboot, power off) must never go off on a single accidental click,
    // e.g. a stray click landing on the greeter right after an unexpected
    // session teardown.
    component PowerAction: Item {
        id: action
        required property string glyph
        property bool armed: powerBarRoot.armedAction === action
        signal triggered()
        width: 32
        height: 32
        anchors.verticalCenter: parent.verticalCenter

        Timer {
            id: armTimer
            interval: 2500
            onTriggered: if (powerBarRoot.armedAction === action) powerBarRoot.armedAction = null
        }

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: action.armed ? "#e05c4d" : powerBarRoot.textColor
            opacity: action.armed ? 0.85 : (area.pressed ? 0.25 : (area.containsMouse ? 0.12 : 0.0))
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Text {
            anchors.centerIn: parent
            text: action.armed ? "?" : action.glyph
            color: action.armed ? "white" : powerBarRoot.textColor
            font.pixelSize: 20
            font.family: powerBarRoot.iconFontFamily
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (action.armed) {
                    armTimer.stop();
                    powerBarRoot.armedAction = null;
                    action.triggered();
                } else {
                    powerBarRoot.armedAction = action;
                    armTimer.restart();
                }
            }
        }
    }

    // Battery indicator shown only when a battery context object is exposed.
    Row {
        id: batteryRow
        spacing: 5
        visible: typeof battery !== "undefined" && !!battery.present
        anchors.verticalCenter: parent.verticalCenter

        Text {
            text: (typeof battery !== "undefined" ? battery.percent : 0) + "%"
            color: powerBarRoot.textColor
            font.pixelSize: 14
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            text: (typeof battery !== "undefined" && battery.charging) ? "󱐋" : "󰁹"
            color: powerBarRoot.textColor
            font.pixelSize: 18
            font.family: powerBarRoot.iconFontFamily
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // Keyboard layout switcher when multiple XKB layouts exist.
    Text {
        readonly property bool hasLayouts: typeof keyboard !== "undefined" && keyboard.layouts && keyboard.layouts.length > 1
        text: (hasLayouts && keyboard.layouts[keyboard.currentLayout])
            ? keyboard.layouts[keyboard.currentLayout].shortName : "US"
        color: powerBarRoot.textColor
        font.pixelSize: 14
        font.capitalization: Font.AllUppercase
        visible: hasLayouts
        anchors.verticalCenter: parent.verticalCenter

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (parent.hasLayouts) keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
        }
    }

    PowerAction {
        glyph: "󰤄"
        visible: typeof sddm === "undefined" || sddm.canSuspend
        onTriggered: sddm.suspend()
    }
    PowerAction {
        glyph: "󰑐"
        visible: typeof sddm === "undefined" || sddm.canReboot
        onTriggered: sddm.reboot()
    }
    PowerAction {
        glyph: "󰐥"
        visible: typeof sddm === "undefined" || sddm.canPowerOff
        onTriggered: sddm.powerOff()
    }
}
