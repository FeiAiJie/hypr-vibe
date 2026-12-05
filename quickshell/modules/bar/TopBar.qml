import QtQuick
import QtQuick.Layouts
import Quickshell
import "."
import "../Widgets"

// Multi-edge status bar supporting Hug, Float, Rect, and Islands styles and Control Center routing.
Rectangle {
    id: barRoot
    color: "transparent"
    border.width: 0
    anchors.fill: parent

    // Bar role ("full" on main monitor, "compact" on secondary monitors).
    property string role: "full"
    readonly property bool isFull: role === "full"

    // Owning monitor, scaled thickness, docked screen edge, and visual style.
    property var screen: null
    property real barHeight: 48
    property string edge: "top"
    readonly property bool vertical: barRoot.edge === "left" || barRoot.edge === "right"
    readonly property string barStyle: root.barLayout ? root.barLayout.barStyle : "hug"
    readonly property bool isFloat: barStyle === "float"
    readonly property bool isHug: barStyle === "hug"
    readonly property bool isIslands: barStyle === "islands"

    // Scale factors derived from bar thickness along the non-stretched axis.
    readonly property real _thickness: barHeight > 0 ? barHeight : (vertical ? width : height)
    readonly property real barScale: _thickness > 0 ? _thickness / 48 : 1.0
    readonly property real screenScale: barScale > 0 ? 1 / barScale : 1.0
    readonly property int  pillH: Math.round(26 * barScale)
    readonly property int  pillR: Math.round(10 * barScale)
    readonly property int  rowSpacing: Math.round(6 * barScale)
    readonly property int  edgeMargin: Math.round(10 * barScale)

    // Routes ALL bar icon activations cleanly into the System Control Center.
    function handlePillActivated(pluginId, pillX, pillY) {
        if (pluginId === "omarchy.arch-logo") {
            root.openControlPanelSection(barRoot.screen, "usage");
            return;
        }
        if (pluginId === "omarchy.workspaces") {
            root.openControlPanelSection(barRoot.screen, "spaces");
            return;
        }
        if (pluginId === "omarchy.profile-avatar") {
            root.openControlPanelSection(barRoot.screen, "profile");
            return;
        }
        if (pluginId === "omarchy.volume") {
            root.openControlPanelSection(barRoot.screen, "audio");
            return;
        }
        if (pluginId === "omarchy.network" || pluginId === "omarchy.bluetooth") {
            root.openControlPanelSection(barRoot.screen, "connections");
            return;
        }
        if (pluginId === "omarchy.ime") {
            root.openControlPanelSection(barRoot.screen, "ime");
            return;
        }
        if (pluginId === "omarchy.hourly") {
            root.openControlPanelSection(barRoot.screen, "weather");
            return;
        }
        if (pluginId === "omarchy.weather") {
            root.openControlPanelSection(barRoot.screen, (root.vibe && root.vibe.matugenActive) ? "appearance" : "weather");
            return;
        }
        if (pluginId === "omarchy.notifications") {
            root.openControlPanelSection(barRoot.screen, "notifications");
            return;
        }
        if (pluginId === "omarchy.power") {
            root.openControlPanelSection(barRoot.screen, "power");
            return;
        }
        if (pluginId === "omarchy.clock") {
            root.openControlPanelSection(barRoot.screen, "timelocation");
            return;
        }
        root.toggleControlPanelFor(barRoot.screen);
    }

    // Outer bar surface adapting clearly between Hug, Float, Rect, and Islands modes.
    // Hug, Float, and Islands always keep rounded bar edges independent of sharpCorners.
    Rectangle {
        id: capsule
        anchors.fill: parent
        anchors.leftMargin: barRoot.isFloat ? Math.round(14 * barRoot.barScale) : (barRoot.isHug && !barRoot.vertical ? Math.round(10 * barRoot.barScale) : 0)
        anchors.rightMargin: barRoot.isFloat ? Math.round(14 * barRoot.barScale) : (barRoot.isHug && !barRoot.vertical ? Math.round(10 * barRoot.barScale) : 0)
        anchors.topMargin: barRoot.isFloat && barRoot.edge === "top"
            ? Math.round(6 * barRoot.barScale)
            : (barRoot.isIslands && barRoot.edge === "top"
                ? Math.round(4 * barRoot.barScale)
                : ((barRoot.isFloat || barRoot.isHug) && barRoot.vertical ? Math.round(10 * barRoot.barScale) : 0))
        anchors.bottomMargin: barRoot.isFloat && barRoot.edge === "bottom"
            ? Math.round(6 * barRoot.barScale)
            : (barRoot.isIslands && barRoot.edge === "bottom"
                ? Math.round(4 * barRoot.barScale)
                : ((barRoot.isFloat || barRoot.isHug) && barRoot.vertical ? Math.round(10 * barRoot.barScale) : 0))

        readonly property int hugR: barRoot.isHug ? Math.round(14 * barRoot.barScale) : 0
        readonly property int floatR: Math.round(Math.min(width, height) / 2)

        topLeftRadius: barRoot.isFloat ? floatR : (barRoot.isHug && (barRoot.edge === "bottom" || barRoot.edge === "right") ? hugR : 0)
        topRightRadius: barRoot.isFloat ? floatR : (barRoot.isHug && (barRoot.edge === "bottom" || barRoot.edge === "left") ? hugR : 0)
        bottomLeftRadius: barRoot.isFloat ? floatR : (barRoot.isHug && (barRoot.edge === "top" || barRoot.edge === "right") ? hugR : 0)
        bottomRightRadius: barRoot.isFloat ? floatR : (barRoot.isHug && (barRoot.edge === "top" || barRoot.edge === "left") ? hugR : 0)

        color: barRoot.isIslands
            ? "transparent"
            : (root.vibe ? root.vibe.surfaceContainer : Qt.rgba(0.08, 0.09, 0.14, 0.88))
        border.width: (barRoot.isFloat || barRoot.isHug) ? 1 : 0
        border.color: root.vibe ? root.vibe.border : Qt.rgba(1, 1, 1, 0.16)

        GlassSheen {
            visible: !barRoot.isIslands
            highlight: root.vibe ? root.vibe.sheenHighlight : Qt.rgba(1, 1, 1, 0.10)
            shadow: root.vibe ? root.vibe.sheenShadow : Qt.rgba(0, 0, 0, 0.10)
        }

        // Subtle inner-edge hairline for flat Rect mode.
        Rectangle {
            visible: !barRoot.isIslands && !barRoot.isFloat && !barRoot.isHug
            anchors {
                left: !barRoot.vertical ? parent.left : (barRoot.edge === "right" ? parent.left : undefined)
                right: !barRoot.vertical ? parent.right : (barRoot.edge === "left" ? parent.right : undefined)
                top: barRoot.vertical ? parent.top : (barRoot.edge === "bottom" ? parent.top : undefined)
                bottom: barRoot.vertical ? parent.bottom : (barRoot.edge === "top" ? parent.bottom : undefined)
            }
            height: barRoot.vertical ? parent.height : 1
            width: barRoot.vertical ? 1 : parent.width
            color: Qt.rgba(1, 1, 1, 0.10)
        }

        // Instantiates horizontal or vertical zones.
        Loader {
            id: capsuleRowLoader
            anchors.fill: parent
            anchors.leftMargin: barRoot.vertical ? 0 : barRoot.edgeMargin
            anchors.rightMargin: barRoot.vertical ? 0 : barRoot.edgeMargin
            anchors.topMargin: barRoot.vertical ? barRoot.edgeMargin : 0
            anchors.bottomMargin: barRoot.vertical ? barRoot.edgeMargin : 0
            sourceComponent: barRoot.vertical ? capsuleColumnComponent : capsuleRowComponent
        }

        Component {
            id: capsuleRowComponent
            Item {
                ZoneShell {
                    id: leftIsland
                    isIslands: barRoot.isIslands
                    barScale: barRoot.barScale
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    hasContent: leftPills.implicitWidth > 0
                    width: leftPills.implicitWidth + (barRoot.isIslands ? padH * 2 : 0)
                    height: barRoot.isIslands ? Math.min(parent.height - 4, leftPills.implicitHeight + padV * 2) : leftPills.implicitHeight

                    PillRow {
                        id: leftPills
                        anchors.centerIn: parent
                        sectionName: "left"
                        vertical: false
                        spacing: barRoot.rowSpacing
                    }
                }

                // True center zone (Noctalia & End-4 center dock)
                ZoneShell {
                    id: centerIsland
                    isIslands: barRoot.isIslands
                    barScale: barRoot.barScale
                    anchors.centerIn: parent
                    hasContent: centerPills.implicitWidth > 0
                    width: centerPills.implicitWidth + (barRoot.isIslands ? padH * 2 : 0)
                    height: barRoot.isIslands ? Math.min(parent.height - 4, centerPills.implicitHeight + padV * 2) : centerPills.implicitHeight

                    PillRow {
                        id: centerPills
                        anchors.centerIn: parent
                        sectionName: "center"
                        vertical: false
                        spacing: barRoot.rowSpacing
                    }
                }

                Item {
                    id: centerLeftZoneH
                    anchors.left: leftIsland.right
                    anchors.right: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: barRoot.rowSpacing
                    anchors.rightMargin: barRoot.rowSpacing

                    PillRow {
                        anchors.centerIn: parent
                        sectionName: "centerLeft"
                        vertical: false
                        spacing: barRoot.rowSpacing
                    }
                }

                Item {
                    id: centerRightZoneH
                    anchors.left: parent.horizontalCenter
                    anchors.right: rightIsland.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: barRoot.rowSpacing
                    anchors.rightMargin: barRoot.rowSpacing

                    PillRow {
                        anchors.centerIn: parent
                        sectionName: "centerRight"
                        vertical: false
                        spacing: barRoot.rowSpacing
                    }
                }

                ZoneShell {
                    id: rightIsland
                    isIslands: barRoot.isIslands
                    barScale: barRoot.barScale
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    hasContent: rightPills.implicitWidth > 0
                    width: rightPills.implicitWidth + (barRoot.isIslands ? padH * 2 : 0)
                    height: barRoot.isIslands ? Math.min(parent.height - 4, rightPills.implicitHeight + padV * 2) : rightPills.implicitHeight

                    PillRow {
                        id: rightPills
                        anchors.centerIn: parent
                        sectionName: "right"
                        vertical: false
                        spacing: barRoot.rowSpacing
                    }
                }
            }
        }

        Component {
            id: capsuleColumnComponent
            Item {
                ZoneShell {
                    id: leftIslandV
                    isIslands: barRoot.isIslands
                    barScale: barRoot.barScale
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    hasContent: leftPillsV.implicitHeight > 0
                    width: barRoot.isIslands ? Math.min(parent.width - 4, leftPillsV.implicitWidth + padV * 2) : leftPillsV.implicitWidth
                    height: leftPillsV.implicitHeight + (barRoot.isIslands ? padH * 2 : 0)

                    PillRow {
                        id: leftPillsV
                        anchors.centerIn: parent
                        sectionName: "left"
                        vertical: true
                        spacing: barRoot.rowSpacing
                    }
                }

                ZoneShell {
                    id: centerIslandV
                    isIslands: barRoot.isIslands
                    barScale: barRoot.barScale
                    anchors.centerIn: parent
                    hasContent: centerPillsV.implicitHeight > 0
                    width: barRoot.isIslands ? Math.min(parent.width - 4, centerPillsV.implicitWidth + padV * 2) : centerPillsV.implicitWidth
                    height: centerPillsV.implicitHeight + (barRoot.isIslands ? padH * 2 : 0)

                    PillRow {
                        id: centerPillsV
                        anchors.centerIn: parent
                        sectionName: "center"
                        vertical: true
                        spacing: barRoot.rowSpacing
                    }
                }

                Item {
                    id: centerLeftZoneV
                    anchors.top: leftIslandV.bottom
                    anchors.bottom: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: barRoot.rowSpacing
                    anchors.bottomMargin: barRoot.rowSpacing

                    PillRow {
                        anchors.centerIn: parent
                        sectionName: "centerLeft"
                        vertical: true
                        spacing: barRoot.rowSpacing
                    }
                }

                Item {
                    id: centerRightZoneV
                    anchors.top: parent.verticalCenter
                    anchors.bottom: rightIslandV.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: barRoot.rowSpacing
                    anchors.bottomMargin: barRoot.rowSpacing

                    PillRow {
                        anchors.centerIn: parent
                        sectionName: "centerRight"
                        vertical: true
                        spacing: barRoot.rowSpacing
                    }
                }

                ZoneShell {
                    id: rightIslandV
                    isIslands: barRoot.isIslands
                    barScale: barRoot.barScale
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    hasContent: rightPillsV.implicitHeight > 0
                    width: barRoot.isIslands ? Math.min(parent.width - 4, rightPillsV.implicitWidth + padV * 2) : rightPillsV.implicitWidth
                    height: rightPillsV.implicitHeight + (barRoot.isIslands ? padH * 2 : 0)

                    PillRow {
                        id: rightPillsV
                        anchors.centerIn: parent
                        sectionName: "right"
                        vertical: true
                        spacing: barRoot.rowSpacing
                    }
                }
            }
        }
    }
}
