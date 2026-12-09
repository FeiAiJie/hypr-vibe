import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Control Panel Connections menu: Wi-Fi / Ethernet management and Bluetooth pairing/connections.
ColumnLayout {
    id: connRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    readonly property bool isActiveMenu: connRoot.visible && (connRoot.panel ? connRoot.panel.panelOpen : false)

    // Network state
    readonly property string ssid: root.net ? root.net.ssid : ""
    readonly property int    signalPct: root.net ? root.net.signalPct : 0
    readonly property string ipAddr: root.net ? root.net.ipAddr : ""
    readonly property string iface: root.net ? root.net.iface : ""
    readonly property bool   wired: root.net ? root.net.wired : false
    readonly property bool   netConnected: root.net ? root.net.connected : false
    property bool   wifiEnabled: true
    property bool   wifiScanning: false
    property string pendingSsid: ""
    property bool   showPassword: false
    ListModel { id: wifiModel }

    // Bluetooth state
    readonly property bool btPowered: root.bt ? root.bt.powered : false
    readonly property string btBusyMac: root.bt ? root.bt.busyMac : ""
    readonly property string btBusyAction: root.bt ? root.bt.busyAction : ""
    readonly property string btStatusMsg: root.bt ? root.bt.statusMessage : ""
    readonly property string btStatusKind: root.bt ? root.bt.statusKind : ""
    property bool btScanning: false
    property int  _btRev: 0
    ListModel { id: btModel }

    // Maps Bluetooth status kind to its theme color token.
    function btStatusColor(kind) {
        if (kind === "success") return root.vibe ? root.vibe.success : "#a6e3a1";
        if (kind === "error")   return root.vibe ? root.vibe.danger  : "#f38ba8";
        return root.vibe ? root.vibe.accent : "#8EA6FF";
    }

    // Maps Bluetooth status kind to a Material Symbols icon name.
    function btStatusIcon(kind) {
        if (kind === "success") return "check_circle";
        if (kind === "error")   return "error";
        return "sync";
    }

    // VPN state (NetworkManager VPN / WireGuard profiles)
    property var vpnProfiles: []
    property string vpnStatusMsg: ""

    function signalIcon(pct, isConn) {
        if (!isConn) return "wifi_off";
        if (pct >= 75) return "wifi";
        if (pct >= 50) return "network_wifi_3_bar";
        if (pct >= 25) return "network_wifi_2_bar";
        return "network_wifi_1_bar";
    }

    function startWifiConnect(targetSsid, pwd) {
        if (!targetSsid) return;
        wifiConnectProc.running = false;
        wifiConnectProc.command = pwd
            ? ["nmcli", "dev", "wifi", "connect", targetSsid, "password", pwd]
            : ["nmcli", "dev", "wifi", "connect", targetSsid];
        wifiConnectProc.running = true;
    }

    function submitWifiPassword() {
        const pwd = pwInput.text;
        pwInput.text = "";
        connRoot.showPassword = false;
        connRoot.startWifiConnect(connRoot.pendingSsid, pwd);
    }

    function stopBtScan() {
        btScanTimer.stop();
        if (btScanProc.running) btScanProc.running = false;
        connRoot.btScanning = false;
    }

    // Delegates pair/connect/disconnect to persistent root.bt runner.
    function runBtAction(mac, name, doPair, doConnect) {
        if (root.bt) root.bt.runDeviceAction(mac, name, doPair, doConnect);
    }

    Connections {
        target: root.bt
        function onActionCompleted() {
            btDevPoller.running = false;
            btDevPoller.running = true;
        }
    }

    onIsActiveMenuChanged: {
        if (isActiveMenu) {
            if (root.net) root.net.refresh();
            if (root.bt) root.bt.refresh();
            wifiRadioQuery.running = false; wifiRadioQuery.running = true;
            if (!wifiScanProc.running) wifiScanProc.running = true;
            if (!btDevPoller.running) btDevPoller.running = true;
            vpnListProc.running = false; vpnListProc.running = true;
        } else {
            if (connRoot.btScanning) stopBtScan();
            connRoot.showPassword = false;
            pwInput.text = "";
        }
    }
    Component.onDestruction: if (btScanning) stopBtScan()

    // Wi-Fi Processes
    Process {
        id: wifiRadioQuery
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector { onStreamFinished: connRoot.wifiEnabled = text.trim().toLowerCase() === "enabled" }
    }
    Process {
        id: wifiRadioToggle
        property bool turnOn: true
        command: ["nmcli", "radio", "wifi", wifiRadioToggle.turnOn ? "on" : "off"]
        onExited: {
            wifiRadioQuery.running = false; wifiRadioQuery.running = true;
            if (root.net) root.net.refresh();
            if (wifiRadioToggle.turnOn) { wifiScanProc.running = false; wifiScanProc.running = true; }
            else wifiModel.clear();
        }
    }
    Process {
        id: wifiScanProc
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "misc", "wifi-list"]
        onRunningChanged: {
            if (running) { wifiModel.clear(); connRoot.wifiScanning = true; }
            else connRoot.wifiScanning = false;
        }
        stdout: SplitParser {
            onRead: (line) => {
                const p = line.trim().split("|");
                if (p.length < 4) return;
                const s = p.slice(1, p.length - 2).join("|");
                if (s !== "") {
                    wifiModel.append({
                        inUse: p[0] === "1",
                        ssid: s,
                        signal: parseInt(p[p.length - 2], 10) || 0,
                        secured: p[p.length - 1] === "1"
                    });
                }
            }
        }
    }
    Process {
        id: wifiConnectProc
        command: []
        onExited: {
            if (root.net) root.net.refresh();
            wifiScanProc.running = false; wifiScanProc.running = true;
        }
    }
    Process {
        id: wifiDisconnectProc
        command: ["nmcli", "dev", "disconnect", "--", connRoot.iface !== "" ? connRoot.iface : "wlan0"]
        onExited: {
            if (root.net) root.net.refresh();
            wifiScanProc.running = false; wifiScanProc.running = true;
        }
    }

    // Bluetooth Processes
    Process {
        id: btDevPoller
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "bt", "devices"]
        onRunningChanged: if (running && !connRoot.btScanning) { btModel.clear(); connRoot._btRev++; }
        stdout: SplitParser {
            onRead: (line) => {
                const p = line.trim().split("|");
                if (p.length < 4 || p[0] === "") return;
                const mac = p[0];
                const name = p.slice(1, p.length - 2).join("|");
                const entry = { mac: mac, name: name, connected: p[p.length - 2] === "1", paired: p[p.length - 1] === "1" };
                for (let i = 0; i < btModel.count; i++) {
                    const ex = btModel.get(i);
                    if (ex.mac === mac || ex.name === name) {
                        if (entry.connected || (entry.paired && !ex.connected) || ex.mac === mac) {
                            btModel.set(i, entry);
                            connRoot._btRev++;
                        }
                        return;
                    }
                }
                btModel.append(entry);
                connRoot._btRev++;
            }
        }
    }
    Process {
        id: btPowerProc
        property bool turnOn: true
        command: ["bluetoothctl", "power", btPowerProc.turnOn ? "on" : "off"]
        onExited: {
            if (root.bt) root.bt.refresh();
            btDevPoller.running = false; btDevPoller.running = true;
        }
    }
    Process {
        id: btScanProc
        command: ["bash", "-c", "(echo 'scan on'; sleep 17) | bluetoothctl"]
        onExited: { connRoot.btScanning = false; btScanOffProc.running = true; }
    }
    Process {
        id: btScanOffProc
        command: ["bluetoothctl", "scan", "off"]
        onExited: { btDevPoller.running = false; btDevPoller.running = true; }
    }
    Timer { id: btScanTimer; interval: 15000; onTriggered: btScanProc.running = false }
    Timer {
        interval: 2000; running: connRoot.btScanning; repeat: true
        onTriggered: if (!btDevPoller.running) btDevPoller.running = true
    }

    // VPN Processes (NetworkManager OpenVPN + WireGuard + import)
    Process {
        id: vpnListProc
        command: ["bash", "-c", "nmcli -t -f NAME,TYPE,ACTIVE con show 2>/dev/null | awk -F: '$2==\"vpn\" || $2==\"wireguard\" {print $1 \"\\x1f\" $2 \"\\x1f\" $3}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(Boolean);
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("\x1f");
                    if (p.length >= 3) {
                        out.push({ name: p[0], kind: p[1], active: p[2] === "yes" });
                    }
                }
                connRoot.vpnProfiles = out;
            }
        }
    }
    Process {
        id: vpnToggleProc
        command: []
        onExited: {
            vpnListProc.running = false;
            vpnListProc.running = true;
            if (root.net) root.net.refresh();
        }
    }
    Process {
        id: vpnImportProc
        command: [
            "bash", "-c",
            "f=$(zenity --file-selection --title='Import VPN Profile (.ovpn / .conf)' --file-filter='VPN Profiles | *.ovpn *.conf' 2>/dev/null); " +
            "[ -n \"$f\" ] || exit 0; " +
            "case \"$f\" in *.ovpn) nmcli connection import type openvpn file \"$f\" ;; *.conf) nmcli connection import type wireguard file \"$f\" ;; esac"
        ]
        onExited: (code) => {
            connRoot.vpnStatusMsg = code === 0 ? "Profile list refreshed" : "Import failed (check nmcli VPN plugin)";
            vpnListProc.running = false;
            vpnListProc.running = true;
        }
    }

    // ── Card 1: Network (Ethernet + Wi-Fi) ─────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: netCol.implicitHeight + Math.round(22 / connRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / connRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: netCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / connRoot.screenScale) }
            spacing: Math.round(8 / connRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / connRoot.screenScale)

                Text {
                    text: "NETWORK"
                    font.pixelSize: Math.round(10 / connRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }

                // Wi-Fi scan button
                Rectangle {
                    visible: connRoot.wifiEnabled
                    Layout.preferredHeight: Math.round(22 / connRoot.screenScale)
                    implicitWidth: scanRow.implicitWidth + Math.round(12 / connRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / connRoot.screenScale)
                    color: wScanHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                    RowLayout {
                        id: scanRow; anchors.centerIn: parent; spacing: Math.round(4 / connRoot.screenScale)
                        Icon { icon: "refresh"; font.pixelSize: Math.round(12 / connRoot.screenScale); color: connRoot.wifiScanning ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3") }
                        Text { text: connRoot.wifiScanning ? "Scanning…" : "Scan"; font.pixelSize: Math.round(10 / connRoot.screenScale); font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"; color: root.vibe ? root.vibe.text : "#F5F3F7" }
                    }
                    HoverHandler { id: wScanHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (!connRoot.wifiScanning) wifiScanProc.running = true }
                }

                // Wi-Fi power switch
                Rectangle {
                    Layout.preferredWidth: Math.round(36 / connRoot.screenScale)
                    Layout.preferredHeight: Math.round(20 / connRoot.screenScale)
                    radius: Math.round(10 / connRoot.screenScale)
                    color: connRoot.wifiEnabled
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.34) : Qt.rgba(0.55, 0.65, 1.0, 0.34))
                        : Qt.rgba(1, 1, 1, 0.10)
                    Rectangle {
                        x: connRoot.wifiEnabled ? parent.width - width - Math.round(3 / connRoot.screenScale) : Math.round(3 / connRoot.screenScale)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(14 / connRoot.screenScale); height: width; radius: width / 2
                        color: connRoot.wifiEnabled ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.45)
                        Behavior on x { NumberAnimation { duration: 140 } }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            wifiRadioToggle.running = false;
                            wifiRadioToggle.turnOn = !connRoot.wifiEnabled;
                            wifiRadioToggle.running = true;
                        }
                    }
                }
            }

            // Active connection summary row
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / connRoot.screenScale)

                Icon {
                    icon: connRoot.wired ? "lan" : connRoot.signalIcon(connRoot.signalPct, connRoot.netConnected)
                    font.pixelSize: Math.round(18 / connRoot.screenScale)
                    color: connRoot.netConnected ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }

                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 1
                    Text {
                        text: connRoot.wired
                            ? ("Ethernet" + (connRoot.ssid ? (" · " + connRoot.ssid) : ""))
                            : (connRoot.ssid ? connRoot.ssid : "Disconnected")
                        font.pixelSize: Math.round(12 / connRoot.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true; elide: Text.ElideRight
                    }
                    Text {
                        visible: connRoot.ipAddr !== "" || connRoot.iface !== ""
                        text: [connRoot.iface, connRoot.ipAddr, connRoot.ssid ? (connRoot.signalPct + "%") : ""].filter(s => s !== "").join("  ·  ")
                        font.pixelSize: Math.round(10 / connRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }

                Rectangle {
                    visible: connRoot.ssid !== ""
                    Layout.preferredHeight: Math.round(24 / connRoot.screenScale)
                    implicitWidth: discTxt.implicitWidth + Math.round(14 / connRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                    color: discHov.hovered ? Qt.rgba(1, 0.25, 0.30, 0.28) : Qt.rgba(1, 0.25, 0.30, 0.14)
                    Text {
                        id: discTxt; anchors.centerIn: parent; text: "Disconnect"
                        font.pixelSize: Math.round(10 / connRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                        color: root.vibe ? root.vibe.danger : "#f38ba8"
                    }
                    HoverHandler { id: discHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { wifiDisconnectProc.running = false; wifiDisconnectProc.running = true; } }
                }
            }

            // Inline passphrase prompt for secured Wi-Fi networks
            ColumnLayout {
                visible: connRoot.showPassword
                Layout.fillWidth: true
                spacing: Math.round(6 / connRoot.screenScale)

                Text {
                    text: "Password for " + connRoot.pendingSsid
                    font.pixelSize: Math.round(10 / connRoot.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }

                RowLayout {
                    Layout.fillWidth: true; spacing: Math.round(6 / connRoot.screenScale)
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: Math.round(28 / connRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                        color: Qt.rgba(0, 0, 0, 0.26); border.width: 1
                        border.color: pwInput.activeFocus ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.12)
                        Text {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                            visible: pwInput.text === "" && !pwInput.activeFocus
                            text: "Leave blank if saved…"
                            font.pixelSize: Math.round(10 / connRoot.screenScale)
                            color: Qt.rgba(1, 1, 1, 0.32)
                        }
                        TextInput {
                            id: pwInput
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            color: root.vibe ? root.vibe.text : "#F5F3F7"
                            font.pixelSize: Math.round(11 / connRoot.screenScale)
                            Keys.onReturnPressed: connRoot.submitWifiPassword()
                            Keys.onEscapePressed: { text = ""; connRoot.showPassword = false; }
                        }
                    }
                    Rectangle {
                        Layout.preferredHeight: Math.round(28 / connRoot.screenScale); Layout.preferredWidth: Math.round(64 / connRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                        color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.26) : Qt.rgba(0.55, 0.65, 1.0, 0.26)
                        Text { anchors.centerIn: parent; text: "Join"; font.pixelSize: Math.round(10 / connRoot.screenScale); font.bold: true; color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: connRoot.submitWifiPassword() }
                    }
                    Rectangle {
                        Layout.preferredHeight: Math.round(28 / connRoot.screenScale); Layout.preferredWidth: Math.round(58 / connRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Text { anchors.centerIn: parent; text: "Cancel"; font.pixelSize: Math.round(10 / connRoot.screenScale); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { pwInput.text = ""; connRoot.showPassword = false; } }
                    }
                }
            }

            // Discovered Wi-Fi networks list
            // Inline Bluetooth connection status banner.
            RowLayout {
                visible: connRoot.btStatusMsg !== ""
                Layout.fillWidth: true
                spacing: Math.round(6 / connRoot.screenScale)
                Icon {
                    icon: connRoot.btStatusIcon(connRoot.btStatusKind)
                    font.pixelSize: Math.round(13 / connRoot.screenScale)
                    color: connRoot.btStatusColor(connRoot.btStatusKind)
                }
                Text {
                    text: connRoot.btStatusMsg
                    font.pixelSize: Math.round(10 / connRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: connRoot.btStatusColor(connRoot.btStatusKind)
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    wrapMode: Text.WordWrap
                }
            }

            ListView {
                visible: connRoot.wifiEnabled && !connRoot.showPassword && wifiModel.count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(wifiModel.count * Math.round(30 / connRoot.screenScale), Math.round(150 / connRoot.screenScale))
                model: wifiModel
                clip: true
                spacing: Math.round(3 / connRoot.screenScale)
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: wRow
                    required property bool inUse
                    required property string ssid
                    required property int signal
                    required property bool secured
                    width: ListView.view ? ListView.view.width : 0
                    height: Math.round(27 / connRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                    color: inUse
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.20) : Qt.rgba(0.55, 0.65, 1.0, 0.20))
                        : (wrHov.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.03))

                    RowLayout {
                        anchors { fill: parent; leftMargin: Math.round(8 / connRoot.screenScale); rightMargin: Math.round(8 / connRoot.screenScale) }
                        spacing: Math.round(6 / connRoot.screenScale)
                        Icon {
                            icon: connRoot.signalIcon(wRow.signal, true)
                            font.pixelSize: Math.round(13 / connRoot.screenScale)
                            color: wRow.inUse ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: wRow.ssid; elide: Text.ElideRight
                            font.pixelSize: Math.round(11 / connRoot.screenScale)
                            font.weight: wRow.inUse ? Font.DemiBold : Font.Normal
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: wRow.inUse ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Icon { visible: wRow.secured; icon: "lock"; font.pixelSize: Math.round(11 / connRoot.screenScale); color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                        Text {
                            text: wRow.signal + "%"
                            font.pixelSize: Math.round(10 / connRoot.screenScale)
                            font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        }
                    }
                    HoverHandler { id: wrHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (wRow.inUse) return;
                            if (wRow.secured) {
                                connRoot.pendingSsid = wRow.ssid;
                                connRoot.showPassword = true;
                                Qt.callLater(() => pwInput.forceActiveFocus());
                            } else {
                                connRoot.startWifiConnect(wRow.ssid, "");
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Card 2: Bluetooth ──────────────────────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: btCol.implicitHeight + Math.round(22 / connRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / connRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: btCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / connRoot.screenScale) }
            spacing: Math.round(8 / connRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / connRoot.screenScale)

                Text {
                    text: "BLUETOOTH"
                    font.pixelSize: Math.round(10 / connRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }

                // Scan button
                Rectangle {
                    visible: connRoot.btPowered
                    Layout.preferredHeight: Math.round(22 / connRoot.screenScale)
                    implicitWidth: btScanRow.implicitWidth + Math.round(12 / connRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / connRoot.screenScale)
                    color: connRoot.btScanning
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                        : (bScanHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                    RowLayout {
                        id: btScanRow; anchors.centerIn: parent; spacing: Math.round(4 / connRoot.screenScale)
                        Icon { icon: "bluetooth_searching"; font.pixelSize: Math.round(12 / connRoot.screenScale); color: connRoot.btScanning ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3") }
                        Text { text: connRoot.btScanning ? "Scanning…" : "Scan"; font.pixelSize: Math.round(10 / connRoot.screenScale); font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"; color: root.vibe ? root.vibe.text : "#F5F3F7" }
                    }
                    HoverHandler { id: bScanHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (connRoot.btScanning) {
                                connRoot.stopBtScan();
                            } else {
                                connRoot.btScanning = true;
                                btScanProc.running = true;
                                btScanTimer.restart();
                                btDevPoller.running = true;
                            }
                        }
                    }
                }

                // Bluetooth power switch
                Rectangle {
                    Layout.preferredWidth: Math.round(36 / connRoot.screenScale)
                    Layout.preferredHeight: Math.round(20 / connRoot.screenScale)
                    radius: Math.round(10 / connRoot.screenScale)
                    color: connRoot.btPowered
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.34) : Qt.rgba(0.55, 0.65, 1.0, 0.34))
                        : Qt.rgba(1, 1, 1, 0.10)
                    Rectangle {
                        x: connRoot.btPowered ? parent.width - width - Math.round(3 / connRoot.screenScale) : Math.round(3 / connRoot.screenScale)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(14 / connRoot.screenScale); height: width; radius: width / 2
                        color: connRoot.btPowered ? (root.vibe ? root.vibe.accent : "#8EA6FF") : Qt.rgba(1, 1, 1, 0.45)
                        Behavior on x { NumberAnimation { duration: 140 } }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            btPowerProc.running = false;
                            btPowerProc.turnOn = !connRoot.btPowered;
                            btPowerProc.running = true;
                        }
                    }
                }
            }

            Text {
                visible: !connRoot.btPowered
                text: "Bluetooth is turned off"
                font.pixelSize: Math.round(11 / connRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }

            Text {
                visible: connRoot.btPowered && btModel.count === 0
                text: connRoot.btScanning ? "Searching for nearby devices…" : "No Bluetooth devices found"
                font.pixelSize: Math.round(11 / connRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }

            // Inline Bluetooth connection status banner.
            RowLayout {
                visible: connRoot.btStatusMsg !== ""
                Layout.fillWidth: true
                spacing: Math.round(6 / connRoot.screenScale)
                Icon {
                    icon: connRoot.btStatusIcon(connRoot.btStatusKind)
                    font.pixelSize: Math.round(13 / connRoot.screenScale)
                    color: connRoot.btStatusColor(connRoot.btStatusKind)
                }
                Text {
                    text: connRoot.btStatusMsg
                    font.pixelSize: Math.round(10 / connRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: connRoot.btStatusColor(connRoot.btStatusKind)
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    wrapMode: Text.WordWrap
                }
            }

            ListView {
                visible: connRoot.btPowered && btModel.count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(btModel.count * Math.round(32 / connRoot.screenScale), Math.round(160 / connRoot.screenScale))
                model: btModel
                clip: true
                spacing: Math.round(4 / connRoot.screenScale)
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: bRow
                    required property string mac
                    required property string name
                    required property bool connected
                    required property bool paired
                    readonly property bool isBusy: connRoot.btBusyMac === mac
                    width: ListView.view ? ListView.view.width : 0
                    height: Math.round(28 / connRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                    color: connected
                        ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.18) : Qt.rgba(0.55, 0.65, 1.0, 0.18))
                        : Qt.rgba(1, 1, 1, 0.03)

                    RowLayout {
                        anchors { fill: parent; leftMargin: Math.round(8 / connRoot.screenScale); rightMargin: Math.round(6 / connRoot.screenScale) }
                        spacing: Math.round(8 / connRoot.screenScale)
                        Icon {
                            icon: bRow.connected ? "bluetooth_connected" : "bluetooth"
                            font.pixelSize: Math.round(14 / connRoot.screenScale)
                            color: bRow.connected ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: bRow.name; elide: Text.ElideRight
                            font.pixelSize: Math.round(11 / connRoot.screenScale)
                            font.weight: bRow.connected ? Font.DemiBold : Font.Normal
                            font.family: root.vibe ? root.vibe.fontBody : "Inter"
                            color: bRow.connected ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                        }
                        Rectangle {
                            Layout.preferredWidth: Math.round(80 / connRoot.screenScale)
                            Layout.preferredHeight: Math.round(22 / connRoot.screenScale)
                            radius: root.sharpCorners ? 0 : Math.round(6 / connRoot.screenScale)
                            opacity: bRow.isBusy ? 0.72 : 1.0
                            color: bRow.isBusy    ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.24) : Qt.rgba(0.55, 0.65, 1.0, 0.24))
                                 : bRow.connected ? Qt.rgba(1, 0.25, 0.30, 0.16)
                                 : !bRow.paired   ? Qt.rgba(0.25, 0.82, 0.45, 0.16)
                                 :                  (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.20) : Qt.rgba(0.55, 0.65, 1.0, 0.20))
                            Text {
                                anchors.centerIn: parent
                                text: bRow.isBusy
                                    ? (connRoot.btBusyAction === "pair" ? "Pairing…"
                                      : connRoot.btBusyAction === "disconnect" ? "Closing…"
                                      : "Connecting…")
                                    : (bRow.connected ? "Disconnect" : (!bRow.paired ? "Pair" : "Connect"))
                                font.pixelSize: Math.round(9 / connRoot.screenScale); font.bold: true
                                font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                color: bRow.isBusy    ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                     : bRow.connected ? (root.vibe ? root.vibe.danger : "#f38ba8")
                                     : !bRow.paired   ? (root.vibe ? root.vibe.success : "#a6e3a1")
                                     :                  (root.vibe ? root.vibe.accent : "#8EA6FF")
                            }
                            HoverHandler { cursorShape: bRow.isBusy ? Qt.BusyCursor : Qt.PointingHandCursor }
                            TapHandler {
                                enabled: !bRow.isBusy
                                onTapped: connRoot.runBtAction(bRow.mac, bRow.name, !bRow.paired, !bRow.connected)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Card 3: VPN (NetworkManager OpenVPN & WireGuard) ───────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: vpnCol.implicitHeight + Math.round(22 / connRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(12 / connRoot.screenScale)
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)

        ColumnLayout {
            id: vpnCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(11 / connRoot.screenScale) }
            spacing: Math.round(8 / connRoot.screenScale)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / connRoot.screenScale)

                Text {
                    text: "VPN"
                    font.pixelSize: Math.round(10 / connRoot.screenScale); font.bold: true; font.letterSpacing: 1.4
                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.preferredHeight: Math.round(22 / connRoot.screenScale)
                    implicitWidth: impRow.implicitWidth + Math.round(12 / connRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(6 / connRoot.screenScale)
                    color: impHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                    RowLayout {
                        id: impRow; anchors.centerIn: parent; spacing: Math.round(4 / connRoot.screenScale)
                        Icon { icon: "add"; font.pixelSize: Math.round(12 / connRoot.screenScale); color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                        Text { text: "Import .ovpn/.conf"; font.pixelSize: Math.round(10 / connRoot.screenScale); font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"; color: root.vibe ? root.vibe.text : "#F5F3F7" }
                    }
                    HoverHandler { id: impHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { vpnImportProc.running = false; vpnImportProc.running = true; } }
                }
            }

            Text {
                visible: connRoot.vpnProfiles.length === 0
                text: "No VPN / WireGuard profiles configured yet. Import an .ovpn or .conf file to add one."
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                font.pixelSize: Math.round(10 / connRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
            }

            ColumnLayout {
                visible: connRoot.vpnProfiles.length > 0
                Layout.fillWidth: true
                spacing: Math.round(4 / connRoot.screenScale)

                Repeater {
                    model: connRoot.vpnProfiles
                    delegate: Rectangle {
                        id: vRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(30 / connRoot.screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(7 / connRoot.screenScale)
                        color: modelData.active
                            ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.20) : Qt.rgba(0.55, 0.65, 1.0, 0.20))
                            : Qt.rgba(1, 1, 1, 0.03)

                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                            spacing: 8
                            Icon {
                                icon: vRow.modelData.active ? "vpn_lock" : "vpn_key"
                                font.pixelSize: Math.round(14 / connRoot.screenScale)
                                color: vRow.modelData.active ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: vRow.modelData.name + " (" + vRow.modelData.kind + ")"
                                font.pixelSize: Math.round(11 / connRoot.screenScale)
                                font.family: root.vibe ? root.vibe.fontBody : "Inter"
                                color: vRow.modelData.active ? (root.vibe ? root.vibe.text : "#F5F3F7") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                            }
                            Rectangle {
                                Layout.preferredWidth: Math.round(76 / connRoot.screenScale)
                                Layout.preferredHeight: Math.round(22 / connRoot.screenScale)
                                radius: root.sharpCorners ? 0 : Math.round(6 / connRoot.screenScale)
                                color: vRow.modelData.active
                                    ? Qt.rgba(1, 0.25, 0.30, 0.18)
                                    : (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                                Text {
                                    anchors.centerIn: parent
                                    text: vRow.modelData.active ? "Disconnect" : "Connect"
                                    font.pixelSize: Math.round(9 / connRoot.screenScale); font.bold: true
                                    font.family: root.vibe ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
                                    color: vRow.modelData.active ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: {
                                        vpnToggleProc.running = false;
                                        vpnToggleProc.command = ["nmcli", "con", vRow.modelData.active ? "down" : "up", vRow.modelData.name];
                                        vpnToggleProc.running = true;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
