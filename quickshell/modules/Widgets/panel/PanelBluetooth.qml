import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"

// Bluetooth status card and dropdown popup for scanning and pairing devices.
Item {
    id: btPanel
    property real screenScale: 1.0
    implicitHeight: cardLayout.implicitHeight + Math.round(16 / screenScale)

    readonly property bool anyPopupOpen: devListPopup.visible
    function closeAllPopups() { devListPopup.close(); }

    readonly property bool powered: root.bt ? root.bt.powered : false
    property bool scanning: false
    property int _modelRev: 0

    ListModel { id: devicesModel }

    readonly property string connectedName: {
        const _rev = btPanel._modelRev
        for (let i = 0; i < devicesModel.count; i++)
            if (devicesModel.get(i).connected) return devicesModel.get(i).name
        return ""
    }
    readonly property int connectedCount: {
        const _rev = btPanel._modelRev
        let n = 0
        for (let i = 0; i < devicesModel.count; i++)
            if (devicesModel.get(i).connected) n++
        return n
    }

    // Stops active Bluetooth discovery when the panel hides or destroys.
    function stopScan() {
        scanTimer.stop()
        if (scanProc.running) scanProc.running = false
        scanning = false
    }
    onVisibleChanged: if (!visible && scanning) stopScan()
    Component.onDestruction: if (scanning) stopScan()

    // Validates a Bluetooth MAC address and launches pair/connect/disconnect.
    function runDeviceAction(mac, doPair, doConnect) {
        if (!/^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(mac || "")) return;
        actionProc.running = false;
        actionProc.command = doPair
            ? ["bash", "-c",
               "(printf 'agent NoInputNoOutput\\ndefault-agent\\npair %s\\ntrust %s\\nconnect %s\\n' \"$1\" \"$1\" \"$1\"; sleep 18; echo quit) | bluetoothctl",
               "_", mac]
            : ["bluetoothctl", doConnect ? "connect" : "disconnect", mac];
        actionProc.running = true;
    }

    // Polls known and discovered Bluetooth devices, deduplicating by MAC/name.
    Process {
        id: devPoller
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "bt", "devices"]
        onRunningChanged: if (running && !scanning) { devicesModel.clear(); btPanel._modelRev++ }
        stdout: SplitParser {
            onRead: (line) => {
                const p = line.trim().split("|")
                if (p.length < 4 || p[0] === "") return
                const mac = p[0]
                const name = p.slice(1, p.length - 2).join("|")
                const entry = { mac: mac, name: name, connected: p[p.length - 2] === "1", paired: p[p.length - 1] === "1" }
                for (let i = 0; i < devicesModel.count; i++) {
                    const existing = devicesModel.get(i)
                    if (existing.mac === mac || existing.name === name) {
                        if (entry.connected || (entry.paired && !existing.connected) ||
                            existing.mac === mac) {
                            devicesModel.set(i, entry)
                            btPanel._modelRev++
                        }
                        return
                    }
                }
                devicesModel.append(entry)
                btPanel._modelRev++
            }
        }
    }

    Component.onCompleted: devPoller.running = true

    // Toggles Bluetooth controller power state.
    Process {
        id: powerProc
        property bool turnOn: true
        command: ["bluetoothctl", "power", powerProc.turnOn ? "on" : "off"]
        onExited: {
            if (root.bt) root.bt.refresh();
            devPoller.running = false;
            devPoller.running = true;
        }
    }

    // Runs validated pair/trust/connect or connect/disconnect commands.
    Process {
        id: actionProc
        command: []
        onExited: {
            if (root.bt) root.bt.refresh();
            devPoller.running = false;
            devPoller.running = true;
        }
    }

    // Holds an interactive bluetoothctl discovery session open for 17s.
    Process {
        id: scanProc
        command: ["bash", "-c", "(echo 'scan on'; sleep 17) | bluetoothctl"]
        onExited: { scanning = false; scanOffProc.running = true }
    }

    Process {
        id: scanOffProc
        command: ["bluetoothctl", "scan", "off"]
        onExited: { devPoller.running = false; devPoller.running = true }
    }

    Timer { id: scanTimer; interval: 15000; onTriggered: scanProc.running = false }

    Timer {
        interval: 2000; running: scanning; repeat: true
        onTriggered: if (!devPoller.running) devPoller.running = true
    }

    Rectangle {
        anchors.fill: parent
        radius: Math.round(10 / btPanel.screenScale)
        color: root.vibe ? root.vibe.surfaceVariant : "#181B24"
        border.width: 0

        ColumnLayout {
            id: cardLayout
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(8 / btPanel.screenScale)
            }
            spacing: Math.round(5 / btPanel.screenScale)

            // Header with Bluetooth power switch.
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "BLUETOOTH"
                    font.pixelSize: Math.round(9 / btPanel.screenScale); font.bold: true; font.letterSpacing: 1.5
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }
                Rectangle {
                    Layout.preferredWidth: Math.round(34 / btPanel.screenScale)
                    Layout.preferredHeight: Math.round(18 / btPanel.screenScale)
                    radius: Math.round(9 / btPanel.screenScale)
                    color: powered
                           ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.5,
                                     root.vibe ? root.vibe.accent.g : 0.6,
                                     root.vibe ? root.vibe.accent.b : 1.0, 0.30)
                           : Qt.rgba(1, 1, 1, 0.08)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Rectangle {
                        x: powered ? parent.width - width - Math.round(3 / btPanel.screenScale) : Math.round(3 / btPanel.screenScale)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(12 / btPanel.screenScale); height: width; radius: width / 2
                        color: powered ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.4)
                        Behavior on x     { NumberAnimation { duration: 150 } }
                        Behavior on color { ColorAnimation  { duration: 150 } }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            powerProc.running = false;
                            powerProc.turnOn = !powered;
                            powerProc.running = true;
                        }
                    }
                }
            }

            // Compact connection summary row.
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / btPanel.screenScale)
                Icon {
                    icon: !powered ? "bluetooth_disabled" : connectedCount > 0 ? "bluetooth_connected" : "bluetooth"
                    font.pixelSize: Math.round(18 / btPanel.screenScale)
                    color: !powered ? (root.vibe ? root.vibe.textMuted : "#606070")
                         : connectedCount > 0 ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                         : (root.vibe ? root.vibe.text : "#F5F3F7")
                }
                Text {
                    text: !powered ? "Off" : connectedCount > 0 ? connectedName : "No device connected"
                    font.pixelSize: Math.round(11 / btPanel.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                    Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                }
                Text {
                    visible: connectedCount > 1
                    text: "+" + (connectedCount - 1)
                    font.pixelSize: Math.round(10 / btPanel.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
            }

            // Collapsible Bluetooth devices dropdown and scan controls.
            Rectangle {
                id: devListHdr
                visible: powered
                z: devListPopup.visible ? 1000 : 9
                Layout.fillWidth: true
                implicitHeight: Math.round(26 / btPanel.screenScale); radius: Math.round(8 / btPanel.screenScale)
                color: devListHdrHov.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.05)
                border.width: 0
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: Math.round(10 / btPanel.screenScale)
                        rightMargin: Math.round(10 / btPanel.screenScale)
                    }
                    spacing: Math.round(5 / btPanel.screenScale)
                    Text {
                        text: "Devices (" + devicesModel.count + ")"
                        font.pixelSize: Math.round(10 / btPanel.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                    }
                    Icon {
                        icon: "expand_more"; font.pixelSize: Math.round(14 / btPanel.screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        rotation: devListPopup.visible ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                }

                HoverHandler { id: devListHdrHov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (devListPopup.visible) { devListPopup.close(); return }
                        if (!devPoller.running) devPoller.running = true
                        devListPopup.open()
                    }
                }

                Popup {
                    popupType: Popup.Window
                    id: devListPopup
                    y: parent.height + 4
                    z: 1000
                    width: parent.width
                    padding: Math.round(6 / screenScale)
                    modal: true
                    dim: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding

                    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 110 } }

                    background: Rectangle {
                        radius: 8
                        color: root.vibe ? root.vibe.surfaceOpaque : "#181B24"
                        border.width: 0
                    }

                    contentItem: ColumnLayout {
                        spacing: Math.round(6 / screenScale)
                        width: devListPopup.availableWidth

                        Text {
                            visible: devicesModel.count === 0
                            text: scanning ? "Scanning…" : "No devices found"
                            font.pixelSize: Math.round(10 / screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: Math.round(4 / screenScale); bottomPadding: Math.round(4 / screenScale)
                        }

                        // Scrollable list of paired and discovered devices.
                        ListView {
                            id: devListView
                            readonly property real rowH: Math.round(26 / screenScale)
                            readonly property real rowSpacing: Math.round(3 / screenScale)
                            readonly property real rowUnit: rowH + rowSpacing
                            visible: devicesModel.count > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(devicesModel.count * rowUnit, 5 * rowUnit)
                            model: devicesModel
                            spacing: rowSpacing
                            clip: true
                            interactive: devicesModel.count * rowUnit > Layout.preferredHeight
                            ScrollBar.vertical: ScrollBar { policy: devListView.interactive ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }

                            delegate: Rectangle {
                                id: btItem
                                required property string mac
                                required property string name
                                required property bool connected
                                required property bool paired
                                width: ListView.view ? ListView.view.width : 0; height: devListView.rowH; radius: 6
                                property bool hov: false
                                color: hov ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                                Behavior on color { ColorAnimation { duration: 80 } }

                                RowLayout {
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                                    spacing: 5

                                    Icon {
                                        icon: btItem.connected ? "bluetooth_connected" : "bluetooth"; font.pixelSize: 14
                                        color: btItem.connected ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.3)
                                    }
                                    Text {
                                        text: btItem.name; font.pixelSize: 10
                                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 64
                                        Layout.preferredHeight: 22
                                        radius: 8
                                        color: btItem.connected  ? Qt.rgba(1, 0.2, 0.2, 0.12)
                                             : !btItem.paired    ? Qt.rgba(0.2, 0.8, 0.4, 0.12)
                                             :                     Qt.rgba(0.4, 0.6, 1.0, 0.12)
                                        Text {
                                            anchors.centerIn: parent
                                            text: btItem.connected ? "Disconnect" : !btItem.paired ? "Pair" : "Connect"
                                            font.pixelSize: 9
                                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                            color: btItem.connected ? (root.vibe ? root.vibe.danger : "#f38ba8")
                                                 : !btItem.paired   ? (root.vibe ? root.vibe.success : "#a6e3a1")
                                                 :                    (root.vibe ? root.vibe.accent : "#8EA6FF")
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: (mouse) => {
                                                mouse.accepted = true;
                                                btPanel.runDeviceAction(btItem.mac, !btItem.paired, !btItem.connected);
                                            }
                                        }
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent; hoverEnabled: true; z: -1
                                    onEntered: btItem.hov = true
                                    onExited:  btItem.hov = false
                                }
                            }
                        }

                        // Discovery scan button.
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(24 / screenScale)
                            radius: 8
                            color: scanning ? Qt.rgba(0.4, 0.6, 1.0, 0.10) : Qt.rgba(1, 1, 1, 0.05)
                            Behavior on color { ColorAnimation { duration: 150 } }

                            RowLayout {
                                anchors.centerIn: parent; spacing: 6
                                Icon {
                                    icon: "bluetooth_searching"; font.pixelSize: 10
                                    color: scanning ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                                Text {
                                    text: scanning ? "Scanning…" : "Scan for devices"
                                    font.pixelSize: 10
                                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                    color: scanning ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!scanning) {
                                        scanning = true
                                        scanProc.running = true
                                        scanTimer.restart()
                                        devPoller.running = true
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: !powered
                text: "Turn on Bluetooth to see devices"
                font.pixelSize: 10
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                Layout.alignment: Qt.AlignHCenter
                topPadding: 2; bottomPadding: 2
            }
        }
    }
}
