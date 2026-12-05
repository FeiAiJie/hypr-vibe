import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "base"

// Tabbed sticky-note widget with JSON persistence and file import/export.
WidgetBase {
    id: widgetRoot

    widgetId: "archnote"
    showBorder: true
    interactive: true
    acceptsKeyboardInput: true

    readonly property int contentMargin: widgetRoot.s(14)
    readonly property int cardWidth: widgetRoot.s(325)
    readonly property int cardHeight: widgetRoot.s(360)
    implicitWidth: cardWidth
    implicitHeight: cardHeight

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
    readonly property color accentColor: root.vibe ? root.vibe.accent : "#8EA6FF"

    readonly property string notesPath: Quickshell.env("HOME") + "/.config/quickshell/archnotes.json"
    readonly property string defaultNotesDir: Quickshell.env("HOME") + "/Documents/Notes"
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property var defaultState: ({ activeIndex: 0, notes: [] })
    property var state: defaultState
    property bool hasLoadedRealState: false
    property string _lastWrittenJson: ""
    property string _pendingExportPath: ""
    property string _pendingExportText: ""

    readonly property var extOptions: ["md", "txt", "json", "ini", "yaml", "lua", "sh"]

    // Checks whether at least one note tab exists.
    function hasNotes() {
        return !!(widgetRoot.state && widgetRoot.state.notes && widgetRoot.state.notes.length);
    }

    // Returns the active note metadata and content object.
    function currentNoteObj() {
        if (!widgetRoot.hasNotes()) return null;
        var notes = widgetRoot.state.notes;
        var idx = Math.max(0, Math.min(notes.length - 1, widgetRoot.state.activeIndex || 0));
        return notes[idx];
    }

    // Returns the text body of the active note.
    function currentNote() {
        var n = widgetRoot.currentNoteObj();
        return n ? (n.text || "") : "";
    }

    // Strips path separators and traversal tokens from filename segments.
    function sanitizeSegment(raw, fallback) {
        var cleaned = String(raw || "")
            .replace(/[\/\\\0]/g, "_")
            .replace(/\.\.+/g, "_")
            .replace(/^\.+/, "")
            .trim();
        return cleaned || fallback;
    }

    // Atomically writes the serialized note state via FileView.
    function persist() {
        saveDebounce.stop();
        const json = JSON.stringify(widgetRoot.state, null, 4);
        widgetRoot._lastWrittenJson = json.trim();
        notesFile.setText(json);
    }

    // Mutates the active note body in place and schedules persistence.
    function setNoteText(text) {
        const note = widgetRoot.currentNoteObj();
        if (!note) return;
        note.text = text;
        widgetRoot.hasLoadedRealState = true;
        saveDebounce.restart();
    }

    // Syncs the editor buffer after tab switches or external state changes.
    function _syncNoteArea() {
        var target = widgetRoot.currentNote();
        if (noteArea.text !== target) noteArea.text = target;
    }

    // Appends a new blank note tab and selects it.
    function createNote(title, ext) {
        var copy = JSON.parse(JSON.stringify(widgetRoot.state));
        copy.notes.push({ title: title || "Untitled", ext: ext || "md", path: null, text: "" });
        copy.activeIndex = copy.notes.length - 1;
        widgetRoot.state = copy;
        widgetRoot.hasLoadedRealState = true;
        widgetRoot._syncNoteArea();
        widgetRoot.persist();
    }

    // Opens a loaded disk file as a new note tab.
    function loadNoteFromFile(path, text) {
        var name = path.split("/").pop();
        var dot = name.lastIndexOf(".");
        var title = dot > 0 ? name.slice(0, dot) : name;
        var ext = dot > 0 ? name.slice(dot + 1) : "txt";
        var copy = JSON.parse(JSON.stringify(widgetRoot.state));
        copy.notes.push({ title: title, ext: ext, path: path, text: text });
        copy.activeIndex = copy.notes.length - 1;
        widgetRoot.state = copy;
        widgetRoot.hasLoadedRealState = true;
        widgetRoot._syncNoteArea();
        widgetRoot.persist();
    }

    // Removes the active note tab and updates selection.
    function deleteNote() {
        if (!widgetRoot.hasNotes()) return;
        var copy = JSON.parse(JSON.stringify(widgetRoot.state));
        copy.notes.splice(copy.activeIndex, 1);
        copy.activeIndex = Math.max(0, Math.min(copy.notes.length - 1, copy.activeIndex));
        widgetRoot.state = copy;
        widgetRoot.hasLoadedRealState = true;
        widgetRoot._syncNoteArea();
        widgetRoot.persist();
    }

    // Cycles the active note tab by the given offset.
    function gotoPage(delta) {
        if (!widgetRoot.hasNotes()) return;
        var copy = JSON.parse(JSON.stringify(widgetRoot.state));
        var n = copy.notes.length;
        copy.activeIndex = ((copy.activeIndex + delta) % n + n) % n;
        widgetRoot.state = copy;
        widgetRoot._syncNoteArea();
        widgetRoot.persist();
    }

    // Activates the note tab at the given index.
    function selectTab(index) {
        if (!widgetRoot.hasNotes()) return;
        var copy = JSON.parse(JSON.stringify(widgetRoot.state));
        copy.activeIndex = Math.max(0, Math.min(copy.notes.length - 1, index));
        widgetRoot.state = copy;
        widgetRoot._syncNoteArea();
        widgetRoot.persist();
    }

    // Exports the active note atomically to its linked path or defaultNotesDir.
    function exportNote() {
        var note = widgetRoot.currentNoteObj();
        if (!note) return;
        var dir = note.path
            ? note.path.split("/").slice(0, -1).join("/")
            : widgetRoot.defaultNotesDir;
        var safeTitle = widgetRoot.sanitizeSegment(note.title, "Untitled");
        var safeExt = String(note.ext || "md").replace(/[^A-Za-z0-9_-]/g, "") || "md";
        var filename = note.path ? note.path.split("/").pop() : (safeTitle + "." + safeExt);
        var path = dir + "/" + filename;

        widgetRoot._pendingExportPath = path;
        widgetRoot._pendingExportText = note.text || "";
        exportDirProc.running = false;
        exportDirProc.command = ["mkdir", "-p", dir];
        exportDirProc.running = true;

        if (!note.path) {
            var copy = JSON.parse(JSON.stringify(widgetRoot.state));
            copy.notes[copy.activeIndex].path = path;
            widgetRoot.state = copy;
            widgetRoot.persist();
        }
    }

    // Ensures the export target directory exists before FileView writes.
    Process {
        id: exportDirProc
        onExited: (code) => {
            if (code !== 0 || !widgetRoot._pendingExportPath) return;
            exportFile.path = widgetRoot._pendingExportPath;
            exportFile.setText(widgetRoot._pendingExportText);
            exportFlash.show(widgetRoot._pendingExportPath);
        }
    }
    FileView {
        id: exportFile
        atomicWrites: true
        printErrors: true
    }

    // Launches a yazi file chooser rooted at defaultNotesDir.
    function openFolder() {
        folderChooser.running = false;
        folderChooser.command = [
            "sh", "-c",
            "mkdir -p \"$1\" && rm -f \"$2\" && kitty --class archnote-picker -e yazi --chooser-file=\"$2\" \"$1\"",
            "_", widgetRoot.defaultNotesDir, folderChooser.outFile
        ];
        folderChooser.running = true;
    }

    Process {
        id: folderChooser
        readonly property string outFile: widgetRoot.runtimeDir + "/archnote-pick.txt"
        onExited: {
            folderReader.running = false;
            folderReader.running = true;
        }
    }
    Process {
        id: folderReader
        command: ["cat", folderChooser.outFile]
        stdout: StdioCollector {
            onStreamFinished: {
                var path = text.trim();
                if (!path) return;
                fileLoader.running = false;
                fileLoader.command = ["cat", path];
                fileLoader.pendingPath = path;
                fileLoader.running = true;
            }
        }
    }
    Process {
        id: fileLoader
        property string pendingPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                widgetRoot.loadNoteFromFile(fileLoader.pendingPath, text);
            }
        }
    }

    // Debounces disk writes while the user is typing.
    Timer {
        id: saveDebounce
        interval: 600
        onTriggered: widgetRoot.persist()
    }

    // Parses external JSON updates while ignoring echoes of self-writes.
    function _applyLoadedJson(rawText) {
        var raw = (rawText || "").trim();
        if (!raw) {
            if (!widgetRoot.hasLoadedRealState) widgetRoot.state = widgetRoot.defaultState;
            return;
        }
        if (raw === widgetRoot._lastWrittenJson) return;
        if (saveDebounce.running) return;
        try {
            var parsed = JSON.parse(raw);
            if (!parsed.notes) parsed.notes = [];
            for (var i = 0; i < parsed.notes.length; i++) {
                if (typeof parsed.notes[i] === "string") {
                    parsed.notes[i] = { title: "Note " + (i + 1), ext: "md", path: null, text: parsed.notes[i] };
                }
            }
            widgetRoot.state = parsed;
            widgetRoot.hasLoadedRealState = true;
            widgetRoot._syncNoteArea();
        } catch (e) {
            if (!widgetRoot.hasLoadedRealState) widgetRoot.state = widgetRoot.defaultState;
        }
    }

    // Watches and atomically persists ~/.config/quickshell/archnotes.json.
    FileView {
        id: notesFile
        path: widgetRoot.notesPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: widgetRoot._applyLoadedJson(notesFile.text())
        onLoadFailed: {
            if (!widgetRoot.hasLoadedRealState) widgetRoot.state = widgetRoot.defaultState;
        }
    }

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(6)

        // Header toolbar shown when at least one note exists.
        RowLayout {
            Layout.fillWidth: true
            visible: widgetRoot.hasNotes()

            Text {
                text: "NOTES"
                font.pixelSize: widgetRoot.s(13)
                font.bold: true
                font.letterSpacing: 1.5
                font.family: widgetRoot.labelFont
                color: widgetRoot.labelColor
            }

            Item { Layout.fillWidth: true }

            Icon {
                icon: "folder_open"
                font.pixelSize: widgetRoot.s(16)
                color: widgetRoot.labelColor
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.openFolder() }
            }
            Icon {
                icon: "chevron_left"
                font.pixelSize: widgetRoot.s(16)
                color: widgetRoot.labelColor
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.gotoPage(-1) }
            }
            Icon {
                icon: "chevron_right"
                font.pixelSize: widgetRoot.s(16)
                color: widgetRoot.labelColor
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.gotoPage(1) }
            }
            Icon {
                icon: "add"
                font.pixelSize: widgetRoot.s(16)
                color: widgetRoot.accentColor
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: createDialog.open() }
            }
            Icon {
                icon: "delete"
                font.pixelSize: widgetRoot.s(16)
                color: root.vibe ? root.vibe.danger : "#F38BA8"
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.deleteNote() }
            }
            Icon {
                icon: "download"
                font.pixelSize: widgetRoot.s(16)
                color: widgetRoot.labelColor
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.exportNote() }
            }
        }

        // Minimal header with folder loader shown in the zero-notes state.
        RowLayout {
            Layout.fillWidth: true
            visible: !widgetRoot.hasNotes()

            Item { Layout.fillWidth: true }
            Icon {
                icon: "folder_open"
                font.pixelSize: widgetRoot.s(16)
                color: widgetRoot.labelColor
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.openFolder() }
            }
        }

        // Horizontally scrollable note tab strip.
        Flickable {
            id: tabStrip
            visible: widgetRoot.hasNotes()
            Layout.fillWidth: true
            Layout.preferredHeight: widgetRoot.s(24)
            contentWidth: tabRow.width
            flickableDirection: Flickable.HorizontalFlick
            clip: true

            Row {
                id: tabRow
                spacing: widgetRoot.s(4)
                Repeater {
                    model: widgetRoot.hasNotes() ? widgetRoot.state.notes : []
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                        color: index === widgetRoot.state.activeIndex ? widgetRoot.accentColor : Qt.rgba(1, 1, 1, 0.06)
                        width: tabLabel.implicitWidth + widgetRoot.s(16)
                        height: widgetRoot.s(22)

                        Text {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: modelData.title
                            font.pixelSize: widgetRoot.s(10)
                            font.family: widgetRoot.labelFont
                            color: index === widgetRoot.state.activeIndex ? "#1A1A22" : widgetRoot.labelColor
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: widgetRoot.selectTab(index) }
                    }
                }
            }
        }

        // Transient save confirmation banner after export.
        Text {
            id: exportFlash
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            font.pixelSize: widgetRoot.s(10)
            font.family: widgetRoot.labelFont
            color: widgetRoot.accentColor
            text: ""
            opacity: 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            function show(path) {
                var name = path.split("/").pop();
                exportFlash.text = "Saved " + name;
                exportFlash.opacity = 1;
                exportFlashTimer.restart();
            }
            Timer {
                id: exportFlashTimer
                interval: 2200
                onTriggered: exportFlash.opacity = 0
            }
        }

        // Scrollable multi-line note editor.
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: root.sharpCorners ? 0 : widgetRoot.s(8)
            color: Qt.rgba(1, 1, 1, 0.04)
            visible: widgetRoot.hasNotes()

            ScrollView {
                anchors.fill: parent
                anchors.margins: widgetRoot.s(6)
                clip: true

                TextArea {
                    id: noteArea
                    text: widgetRoot.currentNote()
                    wrapMode: TextArea.Wrap
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.labelColor
                    selectionColor: widgetRoot.accentColor
                    background: null
                    onTextChanged: if (text !== widgetRoot.currentNote()) widgetRoot.setNoteText(text)
                }
            }
        }

        // Clickable empty-state prompt when no notes are open.
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: root.sharpCorners ? 0 : widgetRoot.s(8)
            color: Qt.rgba(1, 1, 1, 0.04)
            visible: !widgetRoot.hasNotes()

            Column {
                anchors.centerIn: parent
                spacing: widgetRoot.s(8)
                Text {
                    text: "Click here to start taking notes."
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                Icon {
                    icon: "add"
                    font.pixelSize: widgetRoot.s(22)
                    color: widgetRoot.accentColor
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: createDialog.open() }
        }
    }

    // Modal overlay for naming and creating a new note tab.
    Item {
        id: createDialog
        anchors.fill: parent
        visible: false
        z: 100

        function open() {
            titleField.text = "";
            extCombo.currentIndex = 0;
            createDialog.visible = true;
            titleField.forceActiveFocus();
        }
        function close() {
            createDialog.visible = false;
        }
        function confirm() {
            var title = titleField.text.trim() || "Untitled";
            var ext = extCombo.editable ? extCombo.editText.trim() : extCombo.currentText;
            widgetRoot.createNote(title, ext || "md");
            createDialog.close();
        }

        MouseArea {
            anchors.fill: parent
            onClicked: createDialog.close()
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.55)
        }

        Rectangle {
            width: parent.width - widgetRoot.s(40)
            height: createDialogCol.implicitHeight + widgetRoot.s(28)
            anchors.centerIn: parent
            radius: root.sharpCorners ? 0 : widgetRoot.s(10)
            color: widgetRoot.surfaceColor
            border.width: 1
            border.color: widgetRoot.accentColor
            Keys.onEscapePressed: createDialog.close()

            // Blocks clicks inside the dialog card from hitting the backdrop.
            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            Column {
                id: createDialogCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: widgetRoot.s(14) }
                spacing: widgetRoot.s(10)

                Text {
                    text: "NEW NOTE"
                    font.pixelSize: widgetRoot.s(11)
                    font.bold: true
                    font.letterSpacing: 1.5
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.labelColor
                }

                TextField {
                    id: titleField
                    width: parent.width
                    placeholderText: "Title"
                    font.pixelSize: widgetRoot.s(13)
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.labelColor
                    Keys.onReturnPressed: createDialog.confirm()
                    Keys.onEscapePressed: createDialog.close()
                }

                ComboBox {
                    id: extCombo
                    width: parent.width
                    editable: true
                    model: widgetRoot.extOptions
                    font.pixelSize: widgetRoot.s(12)
                    font.family: widgetRoot.labelFont
                    Keys.onEscapePressed: createDialog.close()
                }

                Row {
                    spacing: widgetRoot.s(10)
                    anchors.right: parent.right

                    Rectangle {
                        width: widgetRoot.s(60)
                        height: widgetRoot.s(26)
                        radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Text { anchors.centerIn: parent; text: "Cancel"; font.pixelSize: widgetRoot.s(11); color: widgetRoot.labelColor; font.family: widgetRoot.labelFont }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: createDialog.close() }
                    }
                    Rectangle {
                        width: widgetRoot.s(60)
                        height: widgetRoot.s(26)
                        radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                        color: widgetRoot.accentColor
                        Text { anchors.centerIn: parent; text: "Create"; font.pixelSize: widgetRoot.s(11); color: "#1A1A22"; font.family: widgetRoot.labelFont }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: createDialog.confirm() }
                    }
                }
            }
        }
    }
}
