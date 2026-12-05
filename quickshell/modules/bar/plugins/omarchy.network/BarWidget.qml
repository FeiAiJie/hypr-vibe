import QtQuick
import "../../"

// Wraps NetworkIndicator.qml unchanged, re-emitting panelRequested()
// as activated().
NetworkIndicator {
    id: widgetRoot

    signal activated()

    onPanelRequested: widgetRoot.activated()
}
