import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// Full-screen overlay launcher for filtering and starting desktop applications.
PanelWindow {
    id: launcherWindow

    // Keeps surface mapped so Hyprland skips window mapping animations.
    visible: root.isHyprland

    anchors { top: true; bottom: true; left: true; right: true; }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Screen injected by Variants per monitor.
    required property var modelData
    screen: modelData

    // Physical-pixel-density scaling factor for this monitor.
    property real screenScale: 1.0

    color: "transparent"

    property bool launcherOpen: false
    property string filterText: ""
    property bool showCursor: true
    signal dismissRequested()

    // Enables full-screen input capture only while the launcher is open.
    Item {
        id: inputMask
        visible: false
        width: launcherOpen ? parent.width : 0
        height: launcherOpen ? parent.height : 0
    }
    mask: Region { item: inputMask }

    focusable: launcherOpen

    Timer {
        interval: 500
        running: launcherOpen
        repeat: true
        onTriggered: launcherWindow.showCursor = !launcherWindow.showCursor
    }

    MouseArea {
        anchors.fill: parent
        enabled: launcherOpen
        onClicked: {
            launcherWindow.dismissRequested();
            launcherWindow.filterText = "";
        }
    }

    // Filters and sorts visible desktop entries while the launcher is open.
    readonly property var filteredApps: launcherWindow.launcherOpen
        ? DesktopEntries.applications.values
            .filter(entry => !entry.noDisplay && entry.name.toLowerCase().includes(launcherWindow.filterText.toLowerCase()))
            .sort((a, b) => a.name.localeCompare(b.name))
        : []

    Rectangle {
        id: launcherBox
        visible: launcherWindow.launcherOpen || launcherOpacAnim.running
        anchors.centerIn: parent
        implicitWidth: Math.round(420 / screenScale)
        implicitHeight: launcherColumn.implicitHeight + Math.round(30 / screenScale)
        color: root.vibe ? root.vibe.surface : "#1e1e2e"
        border.width: 0
        radius: root.sharpCorners ? 0 : Math.round(12 / screenScale)
        scale: 0.01; opacity: 0

        GlassSheen {
            highlight: root.vibe ? root.vibe.sheenHighlight : Qt.rgba(1, 1, 1, 0.10)
            shadow: root.vibe ? root.vibe.sheenShadow : Qt.rgba(0, 0, 0, 0.10)
        }

        NumberAnimation {
            id: launcherScaleAnim; target: launcherBox; property: "scale"
            to: 1.0; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.8
        }
        NumberAnimation {
            id: launcherOpacAnim; target: launcherBox; property: "opacity"
            to: 1.0; duration: 180
        }
        Connections {
            target: launcherWindow
            function onLauncherOpenChanged() {
                if (launcherWindow.launcherOpen) {
                    appListView.currentIndex = 0;
                    launcherBox.scale = 0.01; launcherBox.opacity = 0;
                    launcherScaleAnim.start(); launcherOpacAnim.start();
                } else {
                    launcherScaleAnim.stop(); launcherOpacAnim.stop();
                    launcherBox.scale = 0.01; launcherBox.opacity = 0;
                    launcherWindow.filterText = "";
                    appListView.currentIndex = 0;
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            propagateComposedEvents: false
            onClicked: (event) => event.accepted = true
        }

        Item {
            anchors.fill: parent
            focus: launcherOpen

            ColumnLayout {
                id: launcherColumn
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    margins: Math.round(15 / screenScale)
                }
                spacing: Math.round(10 / screenScale)

                Text {
                    text: "APPLICATIONS (" + launcherWindow.filteredApps.length + ")"
                    font.pixelSize: Math.round(11 / screenScale); font.bold: true; font.letterSpacing: 1.5
                    font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                    color: root.vibe ? root.vibe.accent : "#8EA6FF"
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Math.round(36 / screenScale)
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: 0
                    radius: root.sharpCorners ? 0 : Math.round(8 / screenScale)

                    Text {
                        id: searchBar
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Math.round(12 / screenScale)
                        anchors.rightMargin: Math.round(12 / screenScale)
                        anchors.verticalCenter: parent.verticalCenter

                        text: launcherWindow.filterText + (launcherWindow.showCursor ? "|" : "")
                        color: root.vibe ? root.vibe.text : "#cdd6f4"
                        font.pixelSize: Math.round(14 / screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        elide: Text.ElideRight
                    }
                }

                ListView {
                    id: appListView
                    Layout.fillWidth: true
                    implicitHeight: Math.round(280 / screenScale)
                    clip: true
                    spacing: Math.round(4 / screenScale)

                    model: ScriptModel {
                        values: launcherWindow.filteredApps
                    }

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: appListView.width
                        implicitHeight: Math.round(40 / screenScale)
                        radius: root.sharpCorners ? 0 : Math.round(8 / screenScale)
                        color: appListView.currentIndex === index
                            ? Qt.rgba(root.vibe ? root.vibe.accent.r : 0.55,
                                      root.vibe ? root.vibe.accent.g : 0.65,
                                      root.vibe ? root.vibe.accent.b : 1.0, 0.18)
                            : Qt.rgba(1, 1, 1, 0.05)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: Math.round(8 / screenScale)
                                rightMargin: Math.round(8 / screenScale)
                            }
                            spacing: Math.round(8 / screenScale)

                            IconImage {
                                source: Quickshell.iconPath(modelData.icon, true)
                                implicitSize: Math.round(22 / screenScale)
                            }

                            Text {
                                text: modelData.name
                                color: appListView.currentIndex === index
                                    ? (root.vibe ? root.vibe.accent : "#89b4fa")
                                    : (root.vibe ? root.vibe.text : "#cdd6f4")
                                font.pixelSize: Math.round(13 / screenScale)
                                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: appListView.currentIndex = index
                            onClicked: {
                                const win = launcherWindow;
                                const app = modelData;
                                app.execute();
                                win.dismissRequested();
                                win.filterText = "";
                            }
                        }
                    }
                }
            }

            // Handles launcher navigation, launch, and printable input.
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Escape) {
                    launcherWindow.dismissRequested();
                    launcherWindow.filterText = "";
                    appListView.currentIndex = 0;
                    event.accepted = true;

                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (appListView.count > 0) {
                        const apps = launcherWindow.filteredApps;
                        if (apps[appListView.currentIndex]) {
                            apps[appListView.currentIndex].execute();
                        }
                        launcherWindow.dismissRequested();
                        launcherWindow.filterText = "";
                        appListView.currentIndex = 0;
                    }
                    event.accepted = true;

                } else if (event.key === Qt.Key_Up) {
                    if (appListView.currentIndex > 0) {
                        appListView.currentIndex--;
                        appListView.positionViewAtIndex(appListView.currentIndex, ListView.Contain);
                    }
                    event.accepted = true;

                } else if (event.key === Qt.Key_Down) {
                    if (appListView.currentIndex < appListView.count - 1) {
                        appListView.currentIndex++;
                        appListView.positionViewAtIndex(appListView.currentIndex, ListView.Contain);
                    }
                    event.accepted = true;

                } else if (event.key === Qt.Key_Backspace) {
                    launcherWindow.filterText = launcherWindow.filterText.slice(0, -1);
                    appListView.currentIndex = 0;
                    event.accepted = true;

                } else if (
                    event.text.length > 0 &&
                    event.text.charCodeAt(0) >= 0x20 &&
                    event.text.charCodeAt(0) !== 0x7f &&
                    !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                ) {
                    launcherWindow.filterText += event.text;
                    appListView.currentIndex = 0;
                    event.accepted = true;
                }
            }
        }
    }
}
