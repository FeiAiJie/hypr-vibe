import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../../../Widgets"

// Compact end-4 style Now Playing bar pill: circular album art + title + play/pause + scroll skip.
Item {
    id: mediaRoot

    property real barScale: 1.0
    property bool vertical: false

    signal activated()

    property string status: "Stopped"
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    readonly property bool isPlaying: status === "Playing"
    readonly property bool hasTrack: title !== "" && status !== "Stopped"

    visible: hasTrack
    implicitWidth: hasTrack
        ? (vertical ? Math.round(24 * barScale) : Math.min(Math.round(170 * barScale), mediaRow.implicitWidth))
        : 0
    implicitHeight: hasTrack ? Math.round(26 * barScale) : 0

    Process {
        id: mediaPoll
        command: ["playerctl", "metadata", "--format", "{{status}}\t{{artist}}\t{{title}}\t{{mpris:artUrl}}"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    mediaRoot.status = "Stopped";
                    mediaRoot.title = "";
                    return;
                }
                const p = raw.split("\t");
                if (p.length >= 3) {
                    mediaRoot.status = p[0] || "Stopped";
                    mediaRoot.artist = p[1] || "";
                    mediaRoot.title = p[2] || "";
                    mediaRoot.artUrl = p.length >= 4 ? (p[3] || "") : "";
                }
            }
        }
    }

    Process { id: mediaCtl; command: [] }
    function runCtl(arg) {
        mediaCtl.running = false;
        mediaCtl.command = ["playerctl", arg];
        mediaCtl.running = true;
        Qt.callLater(() => { if (!mediaPoll.running) mediaPoll.running = true; });
    }

    Timer {
        interval: 2500
        running: !root.anyScreenFullscreen
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!mediaPoll.running) mediaPoll.running = true
    }

    RowLayout {
        id: mediaRow
        visible: !mediaRoot.vertical
        anchors.centerIn: parent
        spacing: Math.round(6 * mediaRoot.barScale)

        // Circular album art badge (or accent music note fallback)
        Rectangle {
            Layout.preferredWidth: Math.round(18 * mediaRoot.barScale)
            Layout.preferredHeight: Math.round(18 * mediaRoot.barScale)
            radius: width / 2
            color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1, 0.24)
            border.width: 1
            border.color: mediaRoot.isPlaying ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.16)

            Item {
                id: artMask; anchors.fill: parent; anchors.margins: 1; visible: false; layer.enabled: true
                Rectangle { anchors.fill: parent; radius: width / 2; color: "white" }
            }
            Image {
                id: artImg
                anchors.fill: parent; anchors.margins: 1
                source: mediaRoot.artUrl
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(36, 36)
                asynchronous: true; smooth: true
                visible: status === Image.Ready
                layer.enabled: visible
                layer.effect: MultiEffect { maskEnabled: true; maskSource: artMask }
            }
            Icon {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                icon: "music_note"
                font.pixelSize: Math.round(11 * mediaRoot.barScale)
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }
        }

        // Compact track title
        Text {
            text: mediaRoot.title
            Layout.maximumWidth: Math.round(105 * mediaRoot.barScale)
            elide: Text.ElideRight
            font.pixelSize: Math.round(11 * mediaRoot.barScale)
            font.weight: Font.Medium
            font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
            color: root.vibe ? root.vibe.text : "#F5F3F7"
        }

        // Inline play/pause glyph
        Icon {
            icon: mediaRoot.isPlaying ? "pause" : "play_arrow"
            font.pixelSize: Math.round(14 * mediaRoot.barScale)
            color: root.vibe ? root.vibe.accent : "#8EA6FF"
        }
    }

    // Vertical compact icon
    Icon {
        visible: mediaRoot.vertical
        anchors.centerIn: parent
        icon: mediaRoot.isPlaying ? "music_note" : "pause"
        font.pixelSize: Math.round(14 * mediaRoot.barScale)
        color: root.vibe ? root.vibe.accent : "#8EA6FF"
    }

    MouseArea {
        id: mediaMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (ev) => {
            if (ev.button === Qt.RightButton) {
                mediaRoot.runCtl("next");
            } else if (ev.button === Qt.MiddleButton) {
                mediaRoot.runCtl("previous");
            } else {
                mediaRoot.runCtl("play-pause");
            }
        }
        onWheel: (ev) => {
            if (ev.angleDelta.y > 0) mediaRoot.runCtl("previous");
            else if (ev.angleDelta.y < 0) mediaRoot.runCtl("next");
        }
    }

    ToolTip.visible: mediaMouse.containsMouse && mediaRoot.hasTrack
    ToolTip.delay: 400
    ToolTip.text: (mediaRoot.artist ? (mediaRoot.artist + " — ") : "") + mediaRoot.title + "\nLeft: Play/Pause · Right/Scroll: Next/Prev"
    ToolTip.toolTip.popupType: Popup.Window
}
