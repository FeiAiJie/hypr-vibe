import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../"

// Control Panel submenu showing workspace pods, window list, and close actions.
ColumnLayout {
    id: wmMenuRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(8 / screenScale)

    // Active workspace filter (-1 shows windows across all workspaces).
    property int filterWorkspace: -1

    readonly property var kanjiNumbers: root.workspaceWheelData.kanjiNumbers
    readonly property string occupiedWsStr: root.workspaceWheelData.occupiedWsStr
    readonly property var wsIcons: root.workspaceWheelData.wsIcons
    readonly property bool isActiveMenu: wmMenuRoot.visible && (wmMenuRoot.panel ? wmMenuRoot.panel.panelOpen : false)

    function refreshGrid() { root.workspaceWheelData.refreshGrid(); }
    function refreshIcons() { root.workspaceWheelData.refreshIcons(); }

    property var windowList: []
    property var selected: ({})
    readonly property int selectedCount: Object.keys(selected).filter(k => selected[k]).length
    property var _clients: []
    property var _cpuMap: ({})

    // Refreshes Hyprland client list and per-PID CPU usage snapshots.
    function refreshWindows() {
        clientsProc.running = false; clientsProc.running = true;
        cpuProc.running = false; cpuProc.running = true;
    }

    // Joins clients with CPU stats, filters, sorts, and prunes selection.
    function join() {
        const cpuMap = wmMenuRoot._cpuMap;
        const list = wmMenuRoot._clients
            .filter(function(c) {
                return c && (wmMenuRoot.filterWorkspace === -1
                    || (c.workspace && c.workspace.id === wmMenuRoot.filterWorkspace));
            })
            .map(function(c) {
                return { address: c.address, pid: c.pid, cls: c.class, title: c.title, cpu: cpuMap[c.pid] || 0 };
            });
        list.sort(function(a, b) { return b.cpu - a.cpu; });
        wmMenuRoot.windowList = list;

        const live = {};
        for (let i = 0; i < list.length; i++) live[list[i].address] = true;
        const pruned = {};
        let changed = false;
        for (const k in wmMenuRoot.selected) {
            if (wmMenuRoot.selected[k] && live[k]) pruned[k] = true;
            else if (wmMenuRoot.selected[k]) changed = true;
        }
        if (changed) wmMenuRoot.selected = pruned;
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { wmMenuRoot._clients = JSON.parse(text); } catch(e) { wmMenuRoot._clients = []; }
                wmMenuRoot.join();
            }
        }
    }

    Process {
        id: cpuProc
        command: ["ps", "-eo", "pid,pcpu", "--no-headers"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].trim().split(/\s+/);
                    if (parts.length >= 2) {
                        const pid = parseInt(parts[0], 10);
                        if (!isNaN(pid)) map[pid] = parseFloat(parts[1]) || 0;
                    }
                }
                wmMenuRoot._cpuMap = map;
                wmMenuRoot.join();
            }
        }
    }

    // Resolves a desktop entry icon name for a window class.
    function iconFor(cls) {
        const entry = DesktopEntries.heuristicLookup(cls);
        return entry ? entry.icon : cls;
    }

    // Maps CPU usage percentage to a status accent color.
    function levelColor(pct) {
        if (pct >= 90) return root.vibe ? root.vibe.danger : "#f38ba8";
        if (pct >= 70) return root.vibe ? root.vibe.warning : "#f9e2af";
        return root.vibe ? root.vibe.accent : "#8EA6FF";
    }

    Process { id: closeWindowsProc; command: [] }

    // Closes validated window addresses via hl.dsp.window.close.
    function _closeAddresses(addrs) {
        const valid = addrs.filter(a => /^0x[0-9a-fA-F]+$/.test(a));
        if (valid.length === 0) return;
        const luaList = valid.map(a => "\"" + a + "\"").join(",");
        const lua = "for _,a in ipairs({" + luaList + "}) do hl.dispatch(hl.dsp.window.close({window=\"address:\"..a})) end";
        closeWindowsProc.running = false;
        closeWindowsProc.command = ["hyprctl", "eval", lua];
        closeWindowsProc.running = true;
        wmMenuRoot.selected = ({});
        refreshDelayTimer.restart();
    }

    // Closes all currently checked windows.
    function killSelected() {
        const addrs = Object.keys(wmMenuRoot.selected).filter(k => wmMenuRoot.selected[k]);
        wmMenuRoot._closeAddresses(addrs);
    }

    // Closes all windows in the active list view.
    function killAll() {
        const addrs = wmMenuRoot.windowList.map(w => w.address);
        wmMenuRoot._closeAddresses(addrs);
    }

    Timer { id: refreshDelayTimer; interval: 250; onTriggered: wmMenuRoot.refreshWindows() }

    onIsActiveMenuChanged: {
        if (isActiveMenu) {
            wmMenuRoot.refreshGrid();
            wmMenuRoot.refreshIcons();
            wmMenuRoot.refreshWindows();
        }
    }

    // Polls workspaces and windows while this submenu is visible.
    Timer {
        interval: 2000
        running: wmMenuRoot.isActiveMenu
        repeat: true
        onTriggered: {
            wmMenuRoot.refreshGrid();
            wmMenuRoot.refreshIcons();
            wmMenuRoot.refreshWindows();
        }
    }

    onFilterWorkspaceChanged: join()

    // 10-workspace pod grid with click-to-filter toggle.
    GridLayout {
        Layout.fillWidth: true
        columns: 5
        rowSpacing: Math.round(6 / wmMenuRoot.screenScale)
        columnSpacing: Math.round(6 / wmMenuRoot.screenScale)
        Repeater {
            model: 10
            delegate: Rectangle {
                id: tileRoot
                required property int index
                readonly property int wsId: index + 1
                readonly property bool isOccupied: wmMenuRoot.occupiedWsStr.indexOf("," + wsId + ",") !== -1
                readonly property bool isFiltered: wmMenuRoot.filterWorkspace === wsId
                readonly property var podWindows: {
                    const out = [];
                    const list = wmMenuRoot._clients || [];
                    for (let i = 0; i < list.length; i++) {
                        const c = list[i];
                        if (c && c.workspace && c.workspace.id === tileRoot.wsId && c.mapped !== false && c.hidden !== true) {
                            out.push(c);
                        }
                    }
                    return out;
                }
                readonly property var visiblePodWindows: podWindows.slice(0, 4)
                readonly property int extraPodCount: Math.max(0, podWindows.length - 4)
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(46 / wmMenuRoot.screenScale)
                radius: root.sharpCorners ? 0 : Math.round(7 / wmMenuRoot.screenScale)
                color: tileRoot.isFiltered ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.surfaceContainerHigh : Qt.rgba(0.07, 0.08, 0.12, 0.88))
                border.width: tileRoot.isFiltered ? 0 : 1
                border.color: root.vibe ? root.vibe.accentBorder : Qt.rgba(0.56, 0.65, 1.0, 0.45)

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Math.round(2 / wmMenuRoot.screenScale)
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: wmMenuRoot.kanjiNumbers[tileRoot.index]
                        font.pixelSize: Math.round(12 / wmMenuRoot.screenScale)
                        color: tileRoot.isFiltered ? (root.vibe ? root.vibe.background : "#0B1020") : (tileRoot.isOccupied ? (root.vibe ? root.vibe.text : "#fff") : (root.vibe ? root.vibe.textMuted : "#8a829e"))
                    }
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: Math.round(3 / wmMenuRoot.screenScale)
                        visible: tileRoot.visiblePodWindows.length > 0
                        Repeater {
                            model: tileRoot.visiblePodWindows
                            delegate: IconImage {
                                id: podIcon
                                required property var modelData
                                implicitSize: Math.round(12 / wmMenuRoot.screenScale)
                                source: Quickshell.iconPath(wmMenuRoot.iconFor(podIcon.modelData.class || podIcon.modelData.initialClass), true)
                            }
                        }
                        Text {
                            visible: tileRoot.extraPodCount > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+" + tileRoot.extraPodCount
                            font.pixelSize: Math.round(8 / wmMenuRoot.screenScale)
                            font.bold: true
                            color: tileRoot.isFiltered ? (root.vibe ? root.vibe.background : "#0B1020") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: wmMenuRoot.filterWorkspace = (wmMenuRoot.filterWorkspace === tileRoot.wsId) ? -1 : tileRoot.wsId
                }
            }
        }
    }

    // Window list header and Kill All button.
    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: "WINDOWS (" + wmMenuRoot.windowList.length + ")" + (wmMenuRoot.filterWorkspace >= 0 ? " — WS " + wmMenuRoot.filterWorkspace : "")
            font.pixelSize: Math.round(11 / wmMenuRoot.screenScale)
            font.bold: true
            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
            color: root.vibe ? root.vibe.accent : "#8EA6FF"
        }
        Rectangle {
            Layout.preferredWidth: Math.round(76 / wmMenuRoot.screenScale)
            Layout.preferredHeight: Math.round(24 / wmMenuRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(6 / wmMenuRoot.screenScale)
            enabled: wmMenuRoot.windowList.length > 0
            opacity: enabled ? 1.0 : 0.4
            color: killAllHov.hovered ? Qt.rgba(1, 0.2, 0.2, 0.30) : Qt.rgba(1, 0.2, 0.2, 0.18)
            Text { anchors.centerIn: parent; text: "Kill All"; font.pixelSize: Math.round(10 / wmMenuRoot.screenScale); color: root.vibe ? root.vibe.danger : "#f38ba8" }
            HoverHandler { id: killAllHov; enabled: parent.enabled; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: parent.enabled; onTapped: wmMenuRoot.killAll() }
        }
    }

    // Scrollable list of running windows sorted by CPU usage.
    ListView {
        Layout.fillWidth: true
        implicitHeight: Math.round(236 / wmMenuRoot.screenScale)
        clip: true
        spacing: Math.round(3 / wmMenuRoot.screenScale)
        model: wmMenuRoot.windowList
        delegate: Rectangle {
            id: winRow
            required property var modelData
            width: ListView.view ? ListView.view.width : 0
            implicitHeight: Math.round(30 / wmMenuRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(7 / wmMenuRoot.screenScale)
            color: Qt.rgba(1, 1, 1, 0.05)
            RowLayout {
                anchors { fill: parent; leftMargin: Math.round(8 / wmMenuRoot.screenScale); rightMargin: Math.round(8 / wmMenuRoot.screenScale) }
                Rectangle {
                    Layout.preferredWidth: Math.round(14 / wmMenuRoot.screenScale)
                    Layout.preferredHeight: Math.round(14 / wmMenuRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(3 / wmMenuRoot.screenScale)
                    color: wmMenuRoot.selected[winRow.modelData.address] ? (root.vibe ? root.vibe.accent : "#8EA6FF") : "transparent"
                    border.width: 1
                    border.color: root.vibe ? root.vibe.border : Qt.rgba(0.56, 0.65, 1.0, 0.35)
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            const next = Object.assign({}, wmMenuRoot.selected);
                            next[winRow.modelData.address] = !wmMenuRoot.selected[winRow.modelData.address];
                            wmMenuRoot.selected = next;
                        }
                    }
                }
                IconImage { source: Quickshell.iconPath(wmMenuRoot.iconFor(winRow.modelData.cls), true); implicitSize: Math.round(16 / wmMenuRoot.screenScale) }
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: winRow.modelData.title || winRow.modelData.cls
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(11 / wmMenuRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                }
                Text {
                    text: Math.round(winRow.modelData.cpu) + "%"
                    font.pixelSize: Math.round(11 / wmMenuRoot.screenScale)
                    color: wmMenuRoot.levelColor(winRow.modelData.cpu)
                }
            }
        }
    }

    // Action button closing all checked windows.
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(30 / wmMenuRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(7 / wmMenuRoot.screenScale)
        enabled: wmMenuRoot.selectedCount > 0
        opacity: enabled ? 1.0 : 0.4
        color: killSelHov.hovered ? Qt.rgba(1, 0.2, 0.2, 0.30) : Qt.rgba(1, 0.2, 0.2, 0.18)
        Text {
            anchors.centerIn: parent
            text: "Kill Selected" + (wmMenuRoot.selectedCount > 0 ? " (" + wmMenuRoot.selectedCount + ")" : "")
            font.pixelSize: Math.round(11 / wmMenuRoot.screenScale)
            font.bold: true
            color: root.vibe ? root.vibe.danger : "#f38ba8"
        }
        HoverHandler { id: killSelHov; enabled: parent.enabled; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: parent.enabled; onTapped: wmMenuRoot.killSelected() }
    }
}
