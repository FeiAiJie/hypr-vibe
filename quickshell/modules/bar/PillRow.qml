import QtQuick

// Renders one bar section's plugin pills in a Row or Column positioner.
Item {
    id: pillRoot

    required property string sectionName
    property bool vertical: false
    property real spacing: 0

    readonly property var pills: root.barLayout.sectionFor(sectionName)

    implicitWidth: loader.implicitWidth
    implicitHeight: loader.implicitHeight

    Loader {
        id: loader
        sourceComponent: pillRoot.vertical ? colComponent : rowComponent
    }

    Component {
        id: pillDelegate
        PluginPill {
            required property var modelData
            anchors.verticalCenter: (!pillRoot.vertical && parent) ? parent.verticalCenter : undefined
            anchors.horizontalCenter: (pillRoot.vertical && parent) ? parent.horizontalCenter : undefined
            pluginId: modelData.id
            barScale: barRoot.barScale
            isSecondarySlot: !barRoot.isFull
            screen: barRoot.screen
            barHeight: barRoot.barHeight
            screenScale: barRoot.screenScale
            vertical: barRoot.vertical
            drawerOpen: root.trayPopupId === modelData.id && root.trayPopupScreen === barRoot.screen
            onActivated: (id, x, y) => barRoot.handlePillActivated(id, x, y)
        }
    }

    Component {
        id: rowComponent
        Row {
            spacing: pillRoot.spacing
            Repeater {
                model: pillRoot.pills
                delegate: pillDelegate
            }
        }
    }

    Component {
        id: colComponent
        Column {
            spacing: pillRoot.spacing
            Repeater {
                model: pillRoot.pills
                delegate: pillDelegate
            }
        }
    }
}
