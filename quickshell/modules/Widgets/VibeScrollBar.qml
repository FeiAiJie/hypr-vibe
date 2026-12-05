import QtQuick
import QtQuick.Controls

// Vibe-themed minimal scrollbar handle hiding automatically when unused.
ScrollBar {
    id: control
    policy: ScrollBar.AsNeeded

    contentItem: Rectangle {
        implicitWidth: 4
        implicitHeight: 4
        radius: 2
        color: control.pressed
            ? (root.vibe ? root.vibe.text : "#EEEEF2")
            : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
        opacity: (control.size < 1.0 && (control.policy === ScrollBar.AlwaysOn || control.active)) ? 0.6 : 0.0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    background: Item {}
}
