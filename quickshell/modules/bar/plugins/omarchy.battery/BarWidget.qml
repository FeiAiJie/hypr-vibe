import QtQuick
import "../../"

// Wraps DeviceBatteryPill.qml unchanged — purely a status display, no
// interaction. Declares activated() anyway (never emitted) so every
// bar-widget satisfies the same plugin contract shape and a generic
// host delegate (PluginPill.qml) can wire a Connections to it
// unconditionally without a "no signal of that name" warning.
DeviceBatteryPill {
    id: widgetRoot

    signal activated()
}
