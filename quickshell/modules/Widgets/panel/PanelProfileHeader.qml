import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Single-line header row showing username, hostname, and active vibe state.
RowLayout {
    id: header
    property real screenScale: 1.0
    implicitHeight: Math.round(24 / screenScale)
    spacing: Math.round(6 / screenScale)

    property string hostname: ""
    readonly property bool hasVibeState: Boolean(root.vibe && root.vibe.state !== "")

    FileView {
        id: hostFile
        path: "/proc/sys/kernel/hostname"
        preload: true
        blockLoading: false
        onLoaded: {
            const h = (hostFile.text() || "").trim()
            if (h !== "") header.hostname = h
        }
    }

    Text {
        text: (root.profile && root.profile.displayName) ? root.profile.displayName : (Quickshell.env("USER") || "user")
        font.pixelSize: Math.round(12 / header.screenScale); font.bold: true
        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
        color: root.vibe ? root.vibe.text : "#F5F3F7"
    }
    Text {
        text: "·"
        font.pixelSize: Math.round(12 / header.screenScale)
        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    }
    Text {
        text: header.hostname !== "" ? header.hostname : "localhost"
        font.pixelSize: Math.round(12 / header.screenScale)
        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    }
    Text {
        text: "·"
        visible: header.hasVibeState
        font.pixelSize: Math.round(12 / header.screenScale)
        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    }
    Text {
        visible: header.hasVibeState
        text: root.vibe ? root.vibe.state.replace(/-/g, " · ") : ""
        font.pixelSize: Math.round(12 / header.screenScale)
        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
        color: root.vibe ? root.vibe.accent : "#8EA6FF"
    }

    Item { Layout.fillWidth: true }
}
