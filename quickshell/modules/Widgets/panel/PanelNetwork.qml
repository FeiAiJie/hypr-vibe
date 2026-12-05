import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"

// Wi-Fi status card and dropdown network picker with stdin password entry.
Item {
    id: netPanel
    property real screenScale: 1.0
    implicitHeight: cardLayout.implicitHeight + Math.round(16 / screenScale)

    readonly property bool anyPopupOpen: netListPopup.visible
    function closeAllPopups() { netListPopup.close(); }

    readonly property string ssid:      root.net ? root.net.ssid : ""
    readonly property int    signalPct: root.net ? root.net.signalPct : 0
    readonly property string ipAddr:    root.net ? root.net.ipAddr : ""
    readonly property string iface:     root.net ? root.net.iface : ""
    readonly property bool   connected: root.net ? root.net.connected : false
    property bool   scanning:  false

    property string pendingSsid:  ""
    property bool   showPassword: false
    onShowPasswordChanged: if (showPassword) Qt.callLater(() => pwInput.forceActiveFocus())

    ListModel { id: networksModel }

    // Maps Wi-Fi signal strength percentage to a Material Symbols icon.
    function signalIcon(pct) {
        if (!connected)  return "wifi_off"
        if (pct >= 75)   return "wifi"
        if (pct >= 50)   return "network_wifi_3_bar"
        if (pct >= 25)   return "network_wifi_2_bar"
        return "network_wifi_1_bar"
    }

    // Initiates nmcli connection, passing any passphrase as a "password" argument.
    // Note: "nmcli --ask" reads via getpass() directly from /dev/tty, not stdin,
    // so piping the password over stdin to that form silently never reaches nmcli.
    function startConnect(targetSsid, pwd) {
        if (!targetSsid) return;
        connectProc.running = false;
        connectProc.stdinEnabled = false;
        if (pwd) {
            connectProc.command = ["nmcli", "dev", "wifi", "connect", targetSsid, "password", pwd];
        } else {
            connectProc.command = ["nmcli", "dev", "wifi", "connect", targetSsid];
        }
        connectProc.running = true;
    }

    // Submits pending SSID and password, then immediately wipes the input.
    function doConnect() {
        const pwd = pwInput.text;
        pwInput.text = "";
        showPassword = false;
        netPanel.startConnect(pendingSsid, pwd);
    }

    // Scans available Wi-Fi networks via ricectl.
    Process {
        id: scanProc
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/ricectl", "misc", "wifi-list"]
        onRunningChanged: {
            if (running) { networksModel.clear(); scanning = true }
            else         { scanning = false }
        }
        stdout: SplitParser {
            onRead: (line) => {
                const p = line.trim().split("|")
                if (p.length < 4) return
                const ssid = p.slice(1, p.length - 2).join("|")
                if (ssid !== "") {
                    networksModel.append({
                        inUse: p[0] === "1",
                        ssid: ssid,
                        signal: parseInt(p[p.length - 2], 10) || 0,
                        secured: p[p.length - 1] === "1"
                    })
                }
            }
        }
    }

    Component.onCompleted: scanProc.running = true

    // Connects to a Wi-Fi SSID; the passphrase (if any) is passed as a one-shot
    // nmcli argument and never retained beyond doConnect()'s immediate call.
    Process {
        id: connectProc
        command: []
        onExited: {
            if (root.net) root.net.refresh();
            scanProc.running = false;
            scanProc.running = true;
        }
    }

    Process {
        id: disconnectProc
        command: ["nmcli", "dev", "disconnect", "--", iface !== "" ? iface : "wlan0"]
        onExited: if (root.net) root.net.refresh()
    }

    Rectangle {
        anchors.fill: parent
        radius: Math.round(10 / netPanel.screenScale)
        color: root.vibe ? root.vibe.surfaceVariant : "#181B24"
        border.width: 0

        ColumnLayout {
            id: cardLayout
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: Math.round(8 / netPanel.screenScale)
            }
            spacing: Math.round(5 / netPanel.screenScale)

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "NETWORK"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    font.pixelSize: Math.round(9 / netPanel.screenScale); font.bold: true; font.letterSpacing: 1.5
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    Layout.fillWidth: true
                }
                Item {
                    implicitWidth: Math.round(22 / netPanel.screenScale)
                    implicitHeight: Math.round(22 / netPanel.screenScale)
                    Icon {
                        anchors.centerIn: parent
                        icon: "refresh"; font.pixelSize: Math.round(12 / netPanel.screenScale)
                        color: scanning ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => { mouse.accepted = true; if (!scanning) scanProc.running = true }
                    }
                }
            }

            // Compact connection status row showing signal, SSID, and IP.
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 / netPanel.screenScale)
                Icon {
                    icon: signalIcon(signalPct); font.pixelSize: Math.round(18 / netPanel.screenScale)
                    color: connected ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 0
                    Text {
                        text: connected ? ssid : "Disconnected"
                        font.pixelSize: Math.round(11 / netPanel.screenScale); font.bold: true
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.text : "#F5F3F7"
                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    }
                    Text {
                        visible: connected && ipAddr !== ""
                        text: ipAddr
                        font.pixelSize: Math.round(9 / netPanel.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                }
                Text {
                    visible: connected
                    text: signalPct + "%"
                    font.pixelSize: Math.round(12 / netPanel.screenScale); font.bold: true
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                }
            }

            // Collapsible networks dropdown and credential prompt popup.
            Rectangle {
                id: netListHdr
                z: netListPopup.visible ? 1000 : 9
                Layout.fillWidth: true
                implicitHeight: Math.round(26 / netPanel.screenScale); radius: Math.round(8 / netPanel.screenScale)
                color: netListHdrHov.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.05)
                border.width: 0
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: Math.round(10 / netPanel.screenScale)
                        rightMargin: Math.round(10 / netPanel.screenScale)
                    }
                    spacing: Math.round(5 / netPanel.screenScale)
                    Text {
                        text: "Networks (" + networksModel.count + ")"
                        font.pixelSize: Math.round(10 / netPanel.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                    }
                    Icon {
                        icon: "expand_more"; font.pixelSize: Math.round(14 / netPanel.screenScale)
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                        rotation: netListPopup.visible ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                }

                HoverHandler { id: netListHdrHov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (netListPopup.visible) { netListPopup.close(); return }
                        if (!scanning) scanProc.running = true
                        netListPopup.open()
                    }
                }

                Popup {
                    popupType: Popup.Window
                    id: netListPopup
                    y: parent.height + 4
                    z: 1000
                    width: parent.width
                    padding: 6
                    modal: true
                    dim: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
                    onClosed: {
                        pwInput.text = "";
                        showPassword = false;
                    }

                    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 110 } }

                    background: Rectangle {
                        radius: 8
                        color: root.vibe ? root.vibe.surfaceOpaque : "#181B24"
                        border.width: 0
                    }

                    contentItem: ColumnLayout {
                        spacing: 6
                        width: netListPopup.availableWidth

                        // Disconnect action for the active Wi-Fi interface.
                        Rectangle {
                            visible: connected && !showPassword
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 8
                            color: Qt.rgba(1, 0.2, 0.2, 0.10)
                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                Icon { icon: "wifi_off"; font.pixelSize: 10; color: root.vibe ? root.vibe.danger : "#f38ba8" }
                                Text { text: "Disconnect"; font.pixelSize: 10; font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"; color: root.vibe ? root.vibe.danger : "#f38ba8" }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true;
                                    disconnectProc.running = false;
                                    disconnectProc.running = true;
                                }
                            }
                        }

                        // Passphrase input view for secured networks.
                        ColumnLayout {
                            visible: showPassword
                            Layout.fillWidth: true; spacing: 6

                            Text {
                                text: pendingSsid; font.pixelSize: 10; font.bold: true
                                color: root.vibe ? root.vibe.text : "#F5F3F7"
                                Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                radius: 8
                                color: Qt.rgba(1, 1, 1, 0.05)
                                border.color: pwInput.activeFocus
                                              ? (root.vibe ? root.vibe.accent : "#8EA6FF")
                                              : (root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.12))
                                border.width: 1

                                Text {
                                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                                    visible: pwInput.text === "" && !pwInput.activeFocus
                                    text: "leave blank if saved"
                                    font.pixelSize: 10
                                    color: Qt.rgba(1, 1, 1, 0.25)
                                }

                                TextInput {
                                    id: pwInput
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                                    font.pixelSize: 10
                                    echoMode: TextInput.Password
                                    focus: showPassword
                                    Keys.onReturnPressed: doConnect()
                                    Keys.onEscapePressed: { text = ""; showPassword = false }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Rectangle {
                                    Layout.preferredHeight: 22
                                    radius: 8; Layout.fillWidth: true
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    Text { anchors.centerIn: parent; text: "Cancel"; font.pixelSize: 10; font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"; color: root.vibe ? root.vibe.textMuted : "#9E9DB3" }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: (mouse) => { mouse.accepted = true; pwInput.text = ""; showPassword = false }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredHeight: 22
                                    radius: 8; Layout.fillWidth: true
                                    color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.18) : Qt.rgba(0.5, 0.6, 1.0, 0.15)
                                    Text { anchors.centerIn: parent; text: "Connect"; font.pixelSize: 10; font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"; color: root.vibe ? root.vibe.accent : "#8EA6FF" }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: (mouse) => { mouse.accepted = true; doConnect() }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: !showPassword && networksModel.count === 0
                            text: scanning ? "Scanning…" : "No networks found"
                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                            font.pixelSize: 10; Layout.fillWidth: true
                            font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                            horizontalAlignment: Text.AlignHCenter
                            topPadding: 4; bottomPadding: 4
                        }

                        // Scrollable list of discovered Wi-Fi networks.
                        ListView {
                            id: netListView
                            visible: !showPassword && networksModel.count > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(networksModel.count * 26, 8 * 26)
                            model: networksModel
                            spacing: 2
                            clip: true
                            interactive: networksModel.count * 26 > Layout.preferredHeight
                            ScrollBar.vertical: ScrollBar { policy: netListView.interactive ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }

                            delegate: Rectangle {
                                id: netItem
                                required property bool inUse
                                required property string ssid
                                required property int signal
                                required property bool secured
                                width: ListView.view ? ListView.view.width : 0; height: 24; radius: 6
                                property bool hov: false
                                color: netItem.inUse
                                       ? Qt.rgba(0.4, 0.6, 1.0, 0.18)
                                       : (hov ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                                Behavior on color { ColorAnimation { duration: 80 } }

                                RowLayout {
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                                    spacing: 6
                                    Icon {
                                        icon: netItem.signal >= 75 ? "wifi" : netItem.signal >= 50 ? "network_wifi_3_bar" : netItem.signal >= 25 ? "network_wifi_2_bar" : "network_wifi_1_bar"
                                        font.pixelSize: 10
                                        color: netItem.inUse ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                                    }
                                    Text {
                                        text: netItem.ssid; font.pixelSize: 10
                                        color: netItem.inUse ? (root.vibe ? root.vibe.accent : "#8EA6FF") : (root.vibe ? root.vibe.text : "#F5F3F7")
                                        Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                                    }
                                    Icon {
                                        visible: netItem.secured; icon: "lock"; font.pixelSize: 10
                                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: netItem.hov = true
                                    onExited:  netItem.hov = false
                                    onClicked: (mouse) => {
                                        mouse.accepted = true
                                        if (netItem.inUse) return
                                        if (netItem.secured) {
                                            pendingSsid  = netItem.ssid
                                            showPassword = true
                                        } else {
                                            netPanel.startConnect(netItem.ssid, "")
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
}
