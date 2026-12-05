import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Center Input Method (IME) selector replacing the floating bar dropdown.
ColumnLayout {
    id: imeMenuRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(12 / screenScale)

    readonly property string currentIm: root.ime ? root.ime.currentIm : "keyboard-us"
    readonly property string activeImName: {
        if (currentIm === "mozc") return "mozc";
        if (currentIm === "pinyin") return "pinyin";
        return "keyboard-us";
    }

    readonly property var languages: [
        { label: "English (US)", nativeLabel: "English", badge: "EN", langArg: "english", imName: "keyboard-us", desc: "Standard US QWERTY layout" },
        { label: "Japanese (Mozc)", nativeLabel: "日本語", badge: "JP", langArg: "japanese", imName: "mozc", desc: "Hiragana, Katakana & Kanji input via fcitx5-mozc" },
        { label: "Chinese (Pinyin)", nativeLabel: "中文", badge: "ZH", langArg: "chinese", imName: "pinyin", desc: "Simplified Chinese Pinyin input via fcitx5" }
    ]

    Process {
        id: imeSwitcher
        property string targetArg: "english"
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "ime", "set", targetArg]
        onExited: if (root.ime) root.ime.refresh()
    }

    Component.onCompleted: {
        if (root.ime) root.ime.refresh();
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: langCardCol.implicitHeight + Math.round(24 / imeMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / imeMenuRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: langCardCol
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(12 / imeMenuRoot.screenScale)
            }
            spacing: Math.round(8 / imeMenuRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "INPUT METHOD (FCITX5)"
                    font.pixelSize: Math.round(10 / imeMenuRoot.screenScale)
                    font.bold: true
                    font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }
                Text {
                    text: "Active: " + imeMenuRoot.currentIm
                    font.pixelSize: Math.round(10 / imeMenuRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            Repeater {
                model: imeMenuRoot.languages
                delegate: Rectangle {
                    id: langRow
                    required property var modelData
                    readonly property bool selected: imeMenuRoot.activeImName === modelData.imName

                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(54 / imeMenuRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(10 / imeMenuRoot.screenScale)
                    color: selected
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                        : (rowHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.04))
                    border.width: 1
                    border.color: selected
                        ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                        : Qt.rgba(1, 1, 1, 0.07)
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: Math.round(12 / imeMenuRoot.screenScale)
                            rightMargin: Math.round(12 / imeMenuRoot.screenScale)
                        }
                        spacing: Math.round(12 / imeMenuRoot.screenScale)

                        Rectangle {
                            Layout.preferredWidth: Math.round(34 / imeMenuRoot.screenScale)
                            Layout.preferredHeight: Math.round(28 / imeMenuRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(7 / imeMenuRoot.screenScale)
                            color: langRow.selected
                                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                : Qt.rgba(1, 1, 1, 0.08)

                            Text {
                                anchors.centerIn: parent
                                text: langRow.modelData.badge
                                font.pixelSize: Math.round(11 / imeMenuRoot.screenScale)
                                font.bold: true
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: langRow.selected
                                    ? (root.vibe ? root.vibe.background : "#0B1020")
                                    : (root.vibe ? root.vibe.text : "#F5F3F7")
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            RowLayout {
                                spacing: Math.round(8 / imeMenuRoot.screenScale)
                                Text {
                                    text: langRow.modelData.nativeLabel
                                    font.pixelSize: Math.round(13 / imeMenuRoot.screenScale)
                                    font.bold: true
                                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                                }
                                Text {
                                    visible: langRow.modelData.nativeLabel !== langRow.modelData.label
                                    text: langRow.modelData.label
                                    font.pixelSize: Math.round(10 / imeMenuRoot.screenScale)
                                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                }
                            }
                            Text {
                                text: langRow.modelData.desc
                                font.pixelSize: Math.round(10 / imeMenuRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Icon {
                            icon: langRow.selected ? "check_circle" : "radio_button_unchecked"
                            font.pixelSize: Math.round(18 / imeMenuRoot.screenScale)
                            color: langRow.selected
                                ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            opacity: langRow.selected ? 1.0 : 0.45
                        }
                    }

                    HoverHandler { id: rowHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            imeSwitcher.running = false;
                            imeSwitcher.targetArg = langRow.modelData.langArg;
                            imeSwitcher.running = true;
                        }
                    }
                }
            }
        }
    }
}
