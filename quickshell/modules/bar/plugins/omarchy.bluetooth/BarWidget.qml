import QtQuick
import "../../"

// Wraps BluetoothIndicator.qml unchanged, re-emitting panelRequested()
// as activated().
BluetoothIndicator {
    id: widgetRoot

    signal activated()

    onPanelRequested: widgetRoot.activated()
}
