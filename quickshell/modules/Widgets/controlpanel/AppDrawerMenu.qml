import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../"

// Top-level Control Center App Drawer with live search, keyboard nav, and launch.
ColumnLayout {
    id: drawerRoot
    property var panel: null
    property real screenScale: 1.0
    spacing: Math.round(10 / screenScale)

    property string filterText: ""

    readonly property var filteredApps: visible
        ? DesktopEntries.applications.values
            .filter(entry => !entry.noDisplay && entry.name.toLowerCase().includes(drawerRoot.filterText.toLowerCase()))
            .sort((a, b) => a.name.localeCompare(b.name))
        : []

    onVisibleChanged: {
        if (visible) {
            appList.currentIndex = 0;
            Qt.callLater(() => searchInput.forceActiveFocus());
        } else {
            drawerRoot.filterText = "";
        }
    }

    function launchCurrent() {
        const list = drawerRoot.filteredApps;
        if (list.length === 0) return;
        const idx = Math.max(0, Math.min(appList.currentIndex, list.length - 1));
        if (list[idx]) {
            list[idx].execute();
            drawerRoot.filterText = "";
            if (drawerRoot.panel) drawerRoot.panel.closeWithoutRevert();
        }
    }

    // Search bar
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(36 / drawerRoot.screenScale)
        radius: root.sharpCorners ? 0 : Math.round(10 / drawerRoot.screenScale)
        color: Qt.rgba(0, 0, 0, 0.26)
        border.width: 1
        border.color: searchInput.activeFocus
            ? (root.vibe ? root.vibe.accent : "#8EA6FF")
            : Qt.rgba(1, 1, 1, 0.10)

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Math.round(10 / drawerRoot.screenScale)
                rightMargin: Math.round(10 / drawerRoot.screenScale)
            }
            spacing: Math.round(8 / drawerRoot.screenScale)

            Icon {
                icon: "search"
                font.pixelSize: Math.round(15 / drawerRoot.screenScale)
                color: root.vibe ? root.vibe.accent : "#8EA6FF"
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    visible: searchInput.text === "" && !searchInput.activeFocus
                    text: "Search " + drawerRoot.filteredApps.length + " applications…"
                    font.pixelSize: Math.round(12 / drawerRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    color: Qt.rgba(1, 1, 1, 0.35)
                }

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    text: drawerRoot.filterText
                    onTextChanged: {
                        drawerRoot.filterText = text;
                        appList.currentIndex = 0;
                    }
                    color: root.vibe ? root.vibe.text : "#F5F3F7"
                    font.pixelSize: Math.round(12 / drawerRoot.screenScale)
                    font.family: root.vibe ? root.vibe.fontBody : "Inter"
                    clip: true

                    Keys.onUpPressed: {
                        if (appList.currentIndex > 0) {
                            appList.currentIndex--;
                            appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                        }
                    }
                    Keys.onDownPressed: {
                        if (appList.currentIndex < appList.count - 1) {
                            appList.currentIndex++;
                            appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: drawerRoot.launchCurrent()
                    Keys.onEnterPressed: drawerRoot.launchCurrent()
                }
            }

            Rectangle {
                visible: drawerRoot.filterText !== ""
                Layout.preferredWidth: Math.round(20 / drawerRoot.screenScale)
                Layout.preferredHeight: Math.round(20 / drawerRoot.screenScale)
                radius: Math.round(6 / drawerRoot.screenScale)
                color: clearHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                Icon {
                    anchors.centerIn: parent
                    icon: "close"
                    font.pixelSize: Math.round(12 / drawerRoot.screenScale)
                    color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                }
                HoverHandler { id: clearHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { searchInput.text = ""; drawerRoot.filterText = ""; } }
            }
        }
    }

    // Filtered applications list
    ListView {
        id: appList
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: Math.round(200 / drawerRoot.screenScale)
        clip: true
        spacing: Math.round(4 / drawerRoot.screenScale)
        boundsBehavior: Flickable.StopAtBounds

        model: ScriptModel {
            values: drawerRoot.filteredApps
        }

        delegate: Rectangle {
            id: appRow
            required property var modelData
            required property int index
            readonly property bool highlighted: appList.currentIndex === index

            width: appList.width
            height: Math.round(38 / drawerRoot.screenScale)
            radius: root.sharpCorners ? 0 : Math.round(9 / drawerRoot.screenScale)
            color: highlighted
                ? (root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.22) : Qt.rgba(0.55, 0.65, 1.0, 0.22))
                : Qt.rgba(1, 1, 1, 0.04)
            border.width: highlighted ? 1 : 0
            border.color: root.vibe ? Qt.rgba(root.vibe.accent.r, root.vibe.accent.g, root.vibe.accent.b, 0.45) : Qt.rgba(0.55, 0.65, 1.0, 0.45)
            Behavior on color { ColorAnimation { duration: 100 } }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: Math.round(10 / drawerRoot.screenScale)
                    rightMargin: Math.round(10 / drawerRoot.screenScale)
                }
                spacing: Math.round(10 / drawerRoot.screenScale)

                IconImage {
                    source: Quickshell.iconPath(appRow.modelData.icon, true)
                    implicitSize: Math.round(22 / drawerRoot.screenScale)
                }

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: appRow.modelData.name
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(12 / drawerRoot.screenScale)
                    font.weight: appRow.highlighted ? Font.DemiBold : Font.Normal
                    font.family: root.vibe ? root.vibe.fontHeading : "Manrope"
                    color: appRow.highlighted
                        ? (root.vibe ? root.vibe.text : "#F5F3F7")
                        : (root.vibe ? root.vibe.textMuted : "#9E9DB3")
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: appList.currentIndex = appRow.index
                onClicked: {
                    appRow.modelData.execute();
                    drawerRoot.filterText = "";
                    if (drawerRoot.panel) drawerRoot.panel.closeWithoutRevert();
                }
            }
        }
    }
}
