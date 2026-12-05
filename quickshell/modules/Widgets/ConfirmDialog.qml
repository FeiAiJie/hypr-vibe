import QtQuick
import QtQuick.Layouts

// Embedded modal confirmation overlay with dim scrim and action card.
Item {
    id: confirmRoot
    anchors.fill: parent
    visible: dialogOpen
    property bool dialogOpen: false
    property string title: ""
    property string message: ""
    property real screenScale: 1.0
    property bool danger: true
    signal confirmed()
    signal cancelled()

    // Opens the confirmation dialog.
    function open() { dialogOpen = true; }

    // Closes the confirmation dialog.
    function close() { dialogOpen = false; }

    Rectangle {
        id: dim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.60)
        opacity: 0
        NumberAnimation { id: dimAnim; target: dim; property: "opacity"; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        MouseArea { anchors.fill: parent; onClicked: confirmRoot.cancelled() }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        focus: confirmRoot.dialogOpen
        implicitWidth: Math.round(300 / confirmRoot.screenScale)
        implicitHeight: col.implicitHeight + Math.round(40 / confirmRoot.screenScale)
        color: root.vibe ? root.vibe.surfaceOpaque : "#181B24"
        border.width: 0
        radius: root.sharpCorners ? 0 : Math.round(14 / confirmRoot.screenScale)
        scale: 0.01; opacity: 0

        NumberAnimation { id: cardScaleAnim; target: card; property: "scale"; to: 1.0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
        NumberAnimation { id: cardOpacAnim; target: card; property: "opacity"; to: 1.0; duration: 160 }

        Connections {
            target: confirmRoot
            function onDialogOpenChanged() {
                if (confirmRoot.dialogOpen) {
                    card.forceActiveFocus();
                    dimAnim.stop(); dim.opacity = 0; dimAnim.start();
                    cardScaleAnim.stop(); cardOpacAnim.stop();
                    card.scale = 0.01; card.opacity = 0;
                    cardScaleAnim.start(); cardOpacAnim.start();
                } else {
                    dimAnim.stop(); dim.opacity = 0;
                    cardScaleAnim.stop(); cardOpacAnim.stop();
                    card.scale = 0.01; card.opacity = 0;
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            propagateComposedEvents: false
            onClicked: (event) => event.accepted = true
        }

        ColumnLayout {
            id: col
            anchors {
                left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                margins: Math.round(20 / confirmRoot.screenScale)
            }
            spacing: Math.round(10 / confirmRoot.screenScale)

            Text {
                text: confirmRoot.title
                font.pixelSize: Math.round(14 / confirmRoot.screenScale); font.bold: true
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.text : "#F5F3F7"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
            }
            Text {
                text: confirmRoot.message
                font.pixelSize: Math.round(11 / confirmRoot.screenScale)
                font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Math.round(4 / confirmRoot.screenScale)
                spacing: Math.round(10 / confirmRoot.screenScale)

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(34 / confirmRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(10 / confirmRoot.screenScale)
                    color: cancelHov.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                    Behavior on color { ColorAnimation { duration: 100 } }
                    Text {
                        anchors.centerIn: parent; text: "Cancel"
                        font.pixelSize: Math.round(12 / confirmRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                    }
                    HoverHandler { id: cancelHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: confirmRoot.cancelled() }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(34 / confirmRoot.screenScale)
                    radius: root.sharpCorners ? 0 : Math.round(10 / confirmRoot.screenScale)
                    readonly property color tint: confirmRoot.danger
                        ? Qt.rgba(1, 0.2, 0.2, 1.0)
                        : (root.vibe ? root.vibe.accent : Qt.rgba(0.55, 0.65, 1.0, 1.0))
                    color: Qt.rgba(tint.r, tint.g, tint.b, confirmHov.hovered ? 0.32 : 0.18)
                    Behavior on color { ColorAnimation { duration: 100 } }
                    Text {
                        anchors.centerIn: parent; text: "Confirm"; font.bold: true
                        font.pixelSize: Math.round(12 / confirmRoot.screenScale)
                        font.family: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"
                        color: confirmRoot.danger ? (root.vibe ? root.vibe.danger : "#f38ba8") : (root.vibe ? root.vibe.accent : "#8EA6FF")
                    }
                    HoverHandler { id: confirmHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: confirmRoot.confirmed() }
                }
            }
        }

        GlassSheen {
            highlight: root.vibe ? root.vibe.sheenHighlight : Qt.rgba(1, 1, 1, 0.10)
            shadow: root.vibe ? root.vibe.sheenShadow : Qt.rgba(0, 0, 0, 0.10)
        }

        Keys.onEscapePressed: (event) => {
            event.accepted = true;
            confirmRoot.cancelled();
        }
    }
}
