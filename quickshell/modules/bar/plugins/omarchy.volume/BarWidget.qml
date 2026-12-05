import QtQuick
import "../../"

// Wraps HoverVolume.qml unchanged (barScale is already its own
// property), re-emitting panelRequested() as activated().
HoverVolume {
    id: widgetRoot

    signal activated()

    onPanelRequested: widgetRoot.activated()
}
