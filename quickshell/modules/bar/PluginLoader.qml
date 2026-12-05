import QtQuick

// Resolves a plugin ID via root.plugins and loads its bar-widget entry point.
Item {
    id: pluginLoaderRoot

    property string pluginId: ""
    readonly property var plugin: {
        const widgets = root.plugins ? root.plugins.barWidgets : [];
        for (let i = 0; i < widgets.length; i++) {
            if (widgets[i].id === pluginId) return widgets[i];
        }
        return null;
    }
    readonly property alias item: loader.item

    implicitWidth: loader.item ? loader.item.implicitWidth : loader.implicitWidth
    implicitHeight: loader.item ? loader.item.implicitHeight : loader.implicitHeight

    readonly property string entryPath: (pluginLoaderRoot.plugin && root.plugins)
        ? root.plugins.entryPointPath(pluginLoaderRoot.plugin, "barWidget")
        : ""

    Loader {
        id: loader
        anchors.fill: parent
        source: pluginLoaderRoot.entryPath !== "" ? ("file://" + pluginLoaderRoot.entryPath) : ""
    }
}
