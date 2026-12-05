import QtQuick
import QtQuick.Shapes

// GPU-rendered circular progress ring with centered readout and icon badge.
Item {
    id: gauge

    property real value: 0
    property color trackColor: Qt.rgba(1, 1, 1, 0.08)
    property color progressColor: "#8EA6FF"
    property int ringWidth: 5
    property string icon: ""
    property color textColor: "#F5F3F7"
    property string valueText: ""

    implicitWidth: 72
    implicitHeight: 72

    Behavior on value { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

    readonly property real clamped: Math.max(0, Math.min(1, gauge.value))
    readonly property real arcRadius: Math.max(0, Math.min(width, height) / 2 - gauge.ringWidth / 2)

    // Renders background track and progress arc on the GPU via CurveRenderer.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: gauge.arcRadius > 0

        ShapePath {
            fillColor: "transparent"
            strokeColor: gauge.trackColor
            strokeWidth: gauge.ringWidth
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: gauge.width / 2
                centerY: gauge.height / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: gauge.clamped > 0.001 ? gauge.progressColor : "transparent"
            strokeWidth: gauge.ringWidth
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: gauge.width / 2
                centerY: gauge.height / 2
                radiusX: gauge.arcRadius
                radiusY: gauge.arcRadius
                startAngle: -90
                sweepAngle: 360 * gauge.clamped
            }
        }
    }

    Text {
        anchors.centerIn: parent
        text: gauge.valueText !== "" ? gauge.valueText : Math.round(gauge.clamped * 100)
        font.pixelSize: Math.max(1, Math.round(gauge.width * 0.28))
        font.bold: true
        font.family: (typeof root !== "undefined" && root.vibe) ? root.vibe.fontFamily : "JetBrainsMono Nerd Font Mono"
        color: gauge.textColor
    }

    Rectangle {
        visible: gauge.icon !== ""
        anchors { right: parent.right; bottom: parent.bottom }
        width: Math.max(1, Math.round(gauge.width * 0.32))
        height: width
        radius: width / 2
        color: gauge.progressColor
        Icon {
            anchors.centerIn: parent
            icon: gauge.icon
            font.pixelSize: Math.max(1, Math.round(parent.width * 0.6))
            color: (typeof root !== "undefined" && root.vibe) ? root.vibe.background : "#0B1020"
        }
    }
}
