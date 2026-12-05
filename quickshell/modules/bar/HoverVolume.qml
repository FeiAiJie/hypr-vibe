import QtQuick
import QtQuick.Layouts
import "../Widgets"

// Compact bar volume pill supporting scroll adjustment and popup activation.
Item {
    id: volumeRoot
    property real barScale: 1.0
    property bool drawerOpen: false
    implicitWidth: Math.max(Math.round(48 * barScale), volRow.implicitWidth + Math.round(4 * barScale))
    implicitHeight: Math.round(26 * barScale)

    signal panelRequested()

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor

        onWheel: (wheel) => {
            if (!root.audioSink || !root.audioSink.audio || wheel.angleDelta.y === 0) return;
            const step = 0.05;
            if (wheel.angleDelta.y > 0) {
                if (root.audioSink.audio.muted) root.audioSink.audio.muted = false;
                root.audioSink.audio.volume = Math.min(1.0, root.audioSink.audio.volume + step);
            } else {
                root.audioSink.audio.volume = Math.max(0.0, root.audioSink.audio.volume - step);
            }
        }

        onClicked: volumeRoot.panelRequested()

        RowLayout {
            id: volRow
            anchors.centerIn: parent
            spacing: Math.round(5 * volumeRoot.barScale)
            Icon {
                icon: (!root.audioSink || !root.audioSink.audio) ? "no_sound"
                    : root.audioSink.audio.muted ? "volume_off" : "volume_up"
                color: (!root.audioSink || !root.audioSink.audio) ? Qt.rgba(1, 1, 1, 0.3)
                    : root.audioSink.audio.muted ? (root.vibe ? root.vibe.danger : "#f38ba8")
                    : volumeRoot.drawerOpen ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : (root.vibe ? root.vibe.text : "#F5F3F7")
                font.pixelSize: Math.round(12 * volumeRoot.barScale)
            }
            Text {
                text: (root.audioSink && root.audioSink.audio && !root.audioSink.audio.muted)
                    ? Math.round(root.audioSink.audio.volume * 100) + "%" : "0%"
                color: volumeRoot.drawerOpen
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                font.pixelSize: Math.round(10 * volumeRoot.barScale)
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
            }
        }
    }
}
