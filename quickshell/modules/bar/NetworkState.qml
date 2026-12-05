import QtQuick
import Quickshell
import Quickshell.Io

// Shared network status poller tracking active Wi-Fi and Ethernet state.
Scope {
    id: netState

    property string ssid: ""
    property int signalPct: 0
    property string ipAddr: ""
    property string iface: ""
    property bool wired: false
    readonly property bool connected: ssid !== "" || wired

    // Triggers an immediate network status refresh.
    function refresh() {
        statusProc.running = false;
        statusProc.running = true;
    }

    Timer {
        interval: 10000; running: !root.anyScreenFullscreen; repeat: true; triggeredOnStart: true
        onTriggered: netState.refresh()
    }

    // Queries Wi-Fi and Ethernet state using unit-separator delimited output.
    Process {
        id: statusProc
        command: ["bash", "-c", [
            "wifi=$(nmcli -t -f IN-USE,SIGNAL,DEVICE,SSID dev wifi list --rescan no 2>/dev/null | awk -F: '$1==\"*\" { sig=$2; dev=$3; $1=$2=$3=\"\"; sub(/^:::/,\"\"); gsub(/\\\\:/,\":\"); printf \"%s\\x1f%s\\x1f%s\", sig, dev, $0; exit }')",
            "eth=$(nmcli -t -f TYPE,STATE,DEVICE dev status 2>/dev/null | awk -F: '$1==\"ethernet\" && $2==\"connected\" { print $3; exit }')",
            "sig=0; dev=''; ssid=''; wired=0",
            "if [ -n \"$wifi\" ]; then IFS=$'\\x1f' read -r sig dev ssid <<< \"$wifi\"; fi",
            "if [ -n \"$eth\" ]; then wired=1; [ -z \"$dev\" ] && dev=\"$eth\"; fi",
            "ip=''",
            "if [ -n \"$dev\" ]; then ip=$(ip -4 addr show dev \"$dev\" scope global 2>/dev/null | awk '/inet /{split($2,a,\"/\"); print a[1]; exit}'); fi",
            "if [ -z \"$ip\" ]; then ip=$(ip -4 addr show scope global 2>/dev/null | awk '/inet /{split($2,a,\"/\"); print a[1]; exit}'); fi",
            "printf '%s\\x1f%s\\x1f%s\\x1f%s\\x1f%s\\n' \"$wired\" \"${sig:-0}\" \"${ip:-}\" \"${dev:-}\" \"${ssid:-}\""
        ].join("\n")]
        stdout: SplitParser {
            onRead: (line) => {
                const p = line.replace(/\r?\n$/, "").split("\x1f");
                if (p.length >= 5) {
                    netState.wired     = p[0] === "1";
                    netState.signalPct = parseInt(p[1], 10) || 0;
                    netState.ipAddr    = p[2];
                    netState.iface     = p[3];
                    netState.ssid      = p[4];
                }
            }
        }
    }
}
