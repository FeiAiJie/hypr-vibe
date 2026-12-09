import QtQuick
import Quickshell
import Quickshell.Io

// Shared Bluetooth status poller and persistent device action runner.
Scope {
    id: btState

    property bool powered: false
    property bool connected: false
    property bool _pendingRefresh: false

    // Shared in-flight and result feedback across bar popup and Control Panel.
    property string busyMac: ""
    property string busyAction: ""
    property string busyName: ""
    property string statusMessage: ""
    property string statusKind: ""
    property int _actionSeq: 0

    signal actionCompleted(string mac, bool ok, string action)

    // Triggers an immediate status poll or queues one if already running.
    function refresh() {
        if (statusPoller.running) {
            _pendingRefresh = true
            return
        }
        statusPoller.running = true
    }

    // Strips ANSI escapes and maps BlueZ errors to concise user messages.
    function _formatError(rawText, exitCode) {
        const clean = String(rawText || "")
            .replace(/\x1b\[[0-9;?]*[ -/]*[@-~]/g, "")
            .replace(/\r/g, "")
            .trim()
        const lines = clean.split("\n").map(l => l.trim()).filter(Boolean)
        let picked = ""
        for (let i = lines.length - 1; i >= 0; i--) {
            if (/failed to|not available|org\.bluez\.error|error/i.test(lines[i])) {
                picked = lines[i]
                break
            }
        }
        if (!picked && lines.length > 0) picked = lines[lines.length - 1]
        const lower = picked.toLowerCase()
        if (lower.indexOf("page-timeout") !== -1) return "device off or out of range"
        if (lower.indexOf("connection-refused") !== -1 || lower.indexOf("authenticationfailed") !== -1) return "connection refused"
        if (lower.indexOf("connection-canceled") !== -1) return "connection canceled"
        if (lower.indexOf("create-socket") !== -1) return "adapter busy or unreachable"
        if (lower.indexOf("profile-unavailable") !== -1) return "no supported profile available"
        if (lower.indexOf("notready") !== -1) return "Bluetooth adapter is not ready"
        if (lower.indexOf("not available") !== -1 || lower.indexOf("notavailable") !== -1) return "device not available"
        if (lower.indexOf("inprogress") !== -1) return "already in progress"
        if (lower.indexOf("alreadyconnected") !== -1) return "already connected"
        const stripped = picked
            .replace(/^Failed to (connect|disconnect|pair):\s*/i, "")
            .replace(/^org\.bluez\.Error\.[A-Za-z0-9_]+\s*/i, "")
            .trim()
        if (stripped) return stripped
        return "exit code " + exitCode
    }

    // Dispatches a desktop toast so feedback survives popup dismissal.
    function _notify(summary, body, isError) {
        notifyProc.running = false
        notifyProc.command = [
            "notify-send",
            "-a", "Bluetooth",
            "-i", isError ? "bluetooth-disabled" : "bluetooth",
            "-u", isError ? "critical" : "normal",
            summary,
            body
        ]
        notifyProc.running = true
    }

    // Finalizes an active Bluetooth device action once exit and output arrive.
    function _maybeFinalizeAction(force) {
        if (actionProc.runSeq === 0 || actionProc.runSeq !== btState._actionSeq) return
        if (!actionProc.hasExited) return
        if (!actionProc.hasStream && !force) return

        actionFinalizeTimer.stop()
        const mac = actionProc.targetMac
        const label = actionProc.targetName || mac
        const action = actionProc.targetAction
        const code = actionProc.exitCode
        const raw = actionProc.capturedText
        actionProc.runSeq = 0

        const cleanOut = String(raw || "").replace(/\x1b\[[0-9;?]*[ -/]*[@-~]/g, "")
        const ok = (action === "pair")
            ? (code === 0)
            : (code === 0 && !/\bFailed to (connect|disconnect)\b/i.test(cleanOut))

        btState.busyMac = ""
        btState.busyAction = ""
        btState.busyName = ""

        if (ok) {
            btState.statusKind = "success"
            if (action === "connect") {
                btState.statusMessage = "Connected to " + label
                btState._notify("Bluetooth Connected", label, false)
            } else if (action === "disconnect") {
                btState.statusMessage = "Disconnected " + label
                btState._notify("Bluetooth Disconnected", label, false)
            } else {
                btState.statusMessage = "Paired & connected " + label
                btState._notify("Bluetooth Paired", label, false)
            }
        } else {
            const reason = btState._formatError(raw, code)
            btState.statusKind = "error"
            if (action === "connect") {
                btState.statusMessage = "Failed to connect to " + label + " (" + reason + ")"
                btState._notify("Bluetooth Connection Failed", label + ": " + reason, true)
            } else if (action === "disconnect") {
                btState.statusMessage = "Failed to disconnect " + label + " (" + reason + ")"
                btState._notify("Bluetooth Disconnect Failed", label + ": " + reason, true)
            } else {
                btState.statusMessage = "Failed to pair " + label + " (" + reason + ")"
                btState._notify("Bluetooth Pairing Failed", label + ": " + reason, true)
            }
        }

        statusClearTimer.restart()
        btState.refresh()
        btState.actionCompleted(mac, ok, action)
    }

    // Runs pair/connect/disconnect persistently across popup lifecycles.
    function runDeviceAction(mac, name, doPair, doConnect) {
        if (!/^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(mac || "")) return
        if (actionProc.running && btState.busyMac === mac) return

        const action = doPair ? "pair" : (doConnect ? "connect" : "disconnect")
        const label = (name && String(name).trim() !== "") ? String(name).trim() : mac

        actionFinalizeTimer.stop()
        statusClearTimer.stop()
        actionProc.runSeq = 0
        actionProc.running = false

        btState._actionSeq += 1
        btState.busyMac = mac
        btState.busyAction = action
        btState.busyName = label
        btState.statusKind = "info"
        btState.statusMessage = (action === "pair" ? "Pairing " : (action === "connect" ? "Connecting to " : "Disconnecting ")) + label + "…"

        actionProc.runSeq = btState._actionSeq
        actionProc.targetMac = mac
        actionProc.targetName = label
        actionProc.targetAction = action
        actionProc.hasExited = false
        actionProc.hasStream = false
        actionProc.exitCode = 0
        actionProc.capturedText = ""
        actionProc.command = doPair
            ? ["bash", "-c",
               "(printf 'agent NoInputNoOutput\\ndefault-agent\\npair %s\\ntrust %s\\nconnect %s\\n' \"$1\" \"$1\" \"$1\"; sleep 18; echo quit) | bluetoothctl 2>&1; bluetoothctl info \"$1\" 2>/dev/null | grep -q 'Connected: yes'",
               "_", mac]
            : ["bash", "-c", "bluetoothctl \"$1\" \"$2\" 2>&1", "_", doConnect ? "connect" : "disconnect", mac]
        actionProc.running = true
    }

    Timer {
        id: statusClearTimer
        interval: 6000
        onTriggered: {
            if (btState.busyMac === "") {
                btState.statusMessage = ""
                btState.statusKind = ""
            }
        }
    }

    Timer {
        id: actionFinalizeTimer
        interval: 150
        onTriggered: btState._maybeFinalizeAction(true)
    }

    Timer {
        interval: 4000
        running: !root.anyScreenFullscreen
        repeat: true
        triggeredOnStart: true
        onTriggered: btState.refresh()
    }

    Process {
        id: actionProc
        property int    runSeq: 0
        property string targetMac: ""
        property string targetName: ""
        property string targetAction: ""
        property bool   hasExited: false
        property bool   hasStream: false
        property int    exitCode: 0
        property string capturedText: ""
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                actionProc.capturedText = text
                actionProc.hasStream = true
                btState._maybeFinalizeAction(false)
            }
        }
        onExited: (code) => {
            actionProc.exitCode = code
            actionProc.hasExited = true
            actionFinalizeTimer.restart()
            btState._maybeFinalizeAction(false)
        }
    }

    Process {
        id: notifyProc
        command: []
    }

    Process {
        id: statusPoller
        command: ["bash", "-c", [
            "powered=$(bluetoothctl show 2>/dev/null | grep -c 'Powered: yes' || true)",
            "devcount=$(bluetoothctl devices Connected 2>/dev/null | grep -c Device || true)",
            "echo \"${powered:-0}|${devcount:-0}\""
        ].join("; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|")
                if (p.length >= 2) {
                    btState.powered   = (parseInt(p[0], 10) || 0) > 0
                    btState.connected = (parseInt(p[1], 10) || 0) > 0
                }
            }
        }
        onExited: {
            if (btState._pendingRefresh) {
                btState._pendingRefresh = false
                statusPoller.running = true
            }
        }
    }
}
