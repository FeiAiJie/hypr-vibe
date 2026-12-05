import QtQuick
import QtQuick.Layouts

// Compact +/- stepper for configuring desktop widget grid column counts.
RowLayout {
    id: stepper

    property int value: 1
    property int min: 1
    property int max: 6
    signal changed(int n)

    spacing: 4

    Rectangle {
        implicitWidth: 18
        implicitHeight: 18
        radius: root.sharpCorners ? 0 : 4
        color: minusHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
        opacity: stepper.value > stepper.min ? 1.0 : 0.35
        Text {
            anchors.centerIn: parent
            text: "−"
            font.pixelSize: 12
            color: root.vibe ? root.vibe.text : "#F5F3F7"
        }
        HoverHandler {
            id: minusHov
            enabled: stepper.value > stepper.min
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: stepper.value > stepper.min
            onTapped: stepper.changed(stepper.value - 1)
        }
    }

    Text {
        text: stepper.value
        font.pixelSize: 11
        font.bold: true
        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
        color: root.vibe ? root.vibe.accent : "#8EA6FF"
        Layout.preferredWidth: 14
        horizontalAlignment: Text.AlignHCenter
    }

    Rectangle {
        implicitWidth: 18
        implicitHeight: 18
        radius: root.sharpCorners ? 0 : 4
        color: plusHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
        opacity: stepper.value < stepper.max ? 1.0 : 0.35
        Text {
            anchors.centerIn: parent
            text: "+"
            font.pixelSize: 12
            color: root.vibe ? root.vibe.text : "#F5F3F7"
        }
        HoverHandler {
            id: plusHov
            enabled: stepper.value < stepper.max
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: stepper.value < stepper.max
            onTapped: stepper.changed(stepper.value + 1)
        }
    }
}
