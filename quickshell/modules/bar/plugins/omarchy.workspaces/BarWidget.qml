import QtQuick
import "../../"

// Wraps the existing CenterWorkspaces.qml unchanged (barScale and
// isSecondarySlot are already its own properties — not redeclared
// here), re-emitting its panelRequested() as the plugin system's
// generic activated() so the host wires it up the same way as every
// other migrated pill.
CenterWorkspaces {
    id: widgetRoot

    signal activated()

    onPanelRequested: widgetRoot.activated()
}
