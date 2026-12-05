import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Center Clipboard History tab backed by cliphist + wl-copy.
ColumnLayout {
    id: clipRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    property var entries: []
    property string searchQuery: ""
    property string copiedId: ""

    readonly property var filteredEntries: {
        const q = searchQuery.trim().toLowerCase();
        if (!q) return entries;
        return entries.filter(e => (e.preview || "").toLowerCase().indexOf(q) !== -1);
    }

    function refreshList() {
        listProc.running = false;
        listProc.running = true;
    }

    Component.onCompleted: refreshList()

    Process {
        id: listProc
        command: ["bash", "-c", "cliphist list 2>/dev/null | head -n 60"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const ln = lines[i];
                    if (!ln) continue;
                    const tab = ln.indexOf("\t");
                    if (tab <= 0) continue;
                    const id = ln.slice(0, tab);
                    const preview = ln.slice(tab + 1);
                    const isImg = preview.indexOf("[[ binary data ") === 0;
                    out.push({ id: id, rawLine: ln, preview: preview, isImage: isImg });
                }
                clipRoot.entries = out;
            }
        }
    }

    Process {
        id: copyProc
        command: []
    }

    Process {
        id: deleteProc
        command: []
        onExited: clipRoot.refreshList()
    }

    Process {
        id: wipeProc
        command: ["cliphist", "wipe"]
        onExited: clipRoot.refreshList()
    }

    Timer {
        id: copiedReset
        interval: 1200
        onTriggered: clipRoot.copiedId = ""
    }

    function copyEntry(entry) {
        if (!entry || !entry.id) return;
        copyProc.running = false;
        copyProc.command = ["bash", "-c", "cliphist decode \"$1\" | wl-copy", "_", entry.id];
        copyProc.running = true;
        clipRoot.copiedId = entry.id;
        copiedReset.restart();
    }

    function deleteEntry(entry) {
        if (!entry || !entry.rawLine) return;
        deleteProc.running = false;
        deleteProc.command = ["bash", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "_", entry.rawLine];
        deleteProc.running = true;
    }

    // Search + Refresh + Clear All row
    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(6 / clipRoot.screenScale)

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(32 / clipRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(8 / clipRoot.screenScale)
            color: Qt.rgba(0, 0, 0, 0.25)
            border.width: 1
            border.color: searchIn.activeFocus ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.10)

            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                spacing: 6
                Icon {
                    icon: "search"
                    font.pixelSize: Math.round(14 / clipRoot.screenScale)
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: searchIn.text === "" && !searchIn.activeFocus
                        text: "Filter clipboard history…"
                        font.pixelSize: Math.round(11 / clipRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: Qt.rgba(1, 1, 1, 0.35)
                    }
                    TextInput {
                        id: searchIn
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        font.pixelSize: Math.round(11 / clipRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        clip: true
                        onTextChanged: clipRoot.searchQuery = text
                    }
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: Math.round(32 / clipRoot.screenScale)
            Layout.preferredHeight: Math.round(32 / clipRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(8 / clipRoot.screenScale)
            color: refHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
            Icon {
                anchors.centerIn: parent
                icon: "refresh"
                font.pixelSize: Math.round(15 / clipRoot.screenScale)
                color: root.vibe ? root.vibe.text : "#F5F3F7"
            }
            HoverHandler { id: refHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: clipRoot.refreshList() }
        }

        Rectangle {
            visible: clipRoot.entries.length > 0
            Layout.preferredHeight: Math.round(32 / clipRoot.screenScale)
            implicitWidth: wipeTxt.implicitWidth + Math.round(16 / clipRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(8 / clipRoot.screenScale)
            color: wipeHov.hovered ? Qt.rgba(0.95, 0.30, 0.40, 0.28) : Qt.rgba(1, 1, 1, 0.07)
            border.width: 1
            border.color: wipeHov.hovered ? Qt.rgba(0.95, 0.30, 0.40, 0.55) : Qt.rgba(1, 1, 1, 0.09)
            Text {
                id: wipeTxt
                anchors.centerIn: parent
                text: "Clear"
                font.pixelSize: Math.round(10 / clipRoot.screenScale)
                font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                color: wipeHov.hovered ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.text : "#F5F3F7")
            }
            HoverHandler { id: wipeHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: { wipeProc.running = false; wipeProc.running = true; } }
        }
    }

    // Empty state
    Rectangle {
        visible: clipRoot.filteredEntries.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(180 / clipRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / clipRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.03)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Math.round(6 / clipRoot.screenScale)
            Icon {
                Layout.alignment: Qt.AlignHCenter
                icon: "content_paste"
                font.pixelSize: Math.round(28 / clipRoot.screenScale)
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                opacity: 0.65
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: clipRoot.entries.length === 0 ? "Clipboard history is empty" : "No matching clipboard entries"
                font.pixelSize: Math.round(11 / clipRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }
        }
    }

    // Entries list
    ColumnLayout {
        visible: clipRoot.filteredEntries.length > 0
        Layout.fillWidth: true
        spacing: Math.round(5 / clipRoot.screenScale)

        Repeater {
            model: clipRoot.filteredEntries
            delegate: Rectangle {
                id: clipRow
                required property var modelData
                readonly property bool justCopied: clipRoot.copiedId === modelData.id

                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(36 / clipRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(8 / clipRoot.screenScale)
                color: justCopied
                    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1, 0.24))
                    : (rowHov.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.045))
                border.width: 1
                border.color: justCopied
                    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                    : Qt.rgba(1, 1, 1, 0.07)
                Behavior on color { ColorAnimation { duration: 110 } }

                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                    spacing: 8

                    Icon {
                        icon: clipRow.justCopied ? "check" : (clipRow.modelData.isImage ? "image" : "content_copy")
                        font.pixelSize: Math.round(14 / clipRoot.screenScale)
                        color: clipRow.justCopied
                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                            : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: clipRow.justCopied ? "Copied to clipboard!" : clipRow.modelData.preview
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.pixelSize: Math.round(11 / clipRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontBody : "Inter"
                        color: clipRow.justCopied
                            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                            : (root.vibe ? root.vibe.text : "#F5F3F7")
                    }

                    Rectangle {
                        Layout.preferredWidth: Math.round(22 / clipRoot.screenScale)
                        Layout.preferredHeight: Math.round(22 / clipRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(6 / clipRoot.screenScale)
                        color: delHov.hovered ? Qt.rgba(0.95, 0.30, 0.40, 0.24) : "transparent"
                        Icon {
                            anchors.centerIn: parent
                            icon: "delete"
                            font.pixelSize: Math.round(13 / clipRoot.screenScale)
                            color: delHov.hovered ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        HoverHandler { id: delHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: clipRoot.deleteEntry(clipRow.modelData) }
                    }
                }

                HoverHandler { id: rowHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: clipRoot.copyEntry(clipRow.modelData) }
            }
        }
    }
}
