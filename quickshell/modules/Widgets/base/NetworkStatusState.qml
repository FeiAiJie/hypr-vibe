import QtQuick
import Quickshell.Io

// Polls default gateway and public host ICMP latency for network widgets.
Item {
    id: netStatusRoot

    readonly property string internetHost: "1.1.1.1"
    property bool active: true

    property string gatewayIp: ""
    property real gatewayPingMs: -1
    property real internetPingMs: -1

    // Triggers a single gateway route check and ICMP ping pair.
    function refresh() {
        gatewayLookup.running = false;
        gatewayLookup.running = true;
        internetPing.running = false;
        internetPing.running = true;
    }

    Timer {
        interval: 5000
        running: netStatusRoot.active
        repeat: true
        triggeredOnStart: true
        onTriggered: netStatusRoot.refresh()
    }

    // Queries IPv4 default gateway address via JSON ip-route output.
    Process {
        id: gatewayLookup
        command: ["ip", "-j", "-4", "route", "show", "default"]
        stdout: StdioCollector {
            onStreamFinished: {
                let gw = "";
                try {
                    const routes = JSON.parse(text);
                    if (Array.isArray(routes) && routes.length > 0 && routes[0].gateway) {
                        gw = String(routes[0].gateway);
                    }
                } catch (e) {}
                netStatusRoot.gatewayIp = gw;
                gatewayPing.running = false;
                if (gw) {
                    gatewayPing.command = ["ping", "-n", "-c", "1", "-W", "1", gw];
                    gatewayPing.running = true;
                } else {
                    netStatusRoot.gatewayPingMs = -1;
                }
            }
        }
    }

    // Extracts RTT milliseconds from ping stdout or returns -1 on failure.
    function parsePingMs(output) {
        const m = output.match(/time=([0-9.]+)/);
        return m ? parseFloat(m[1]) : -1;
    }

    Process {
        id: gatewayPing
        running: false
        stdout: StdioCollector {
            onStreamFinished: netStatusRoot.gatewayPingMs = netStatusRoot.parsePingMs(text)
        }
    }

    Process {
        id: internetPing
        command: ["ping", "-n", "-c", "1", "-W", "1", netStatusRoot.internetHost]
        stdout: StdioCollector {
            onStreamFinished: netStatusRoot.internetPingMs = netStatusRoot.parsePingMs(text)
        }
    }
}
