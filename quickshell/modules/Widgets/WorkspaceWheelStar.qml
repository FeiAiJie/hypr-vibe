import QtQuick

// Fixed center hub star that rotates incrementally with wheel selection steps.
Item {
    id: starRoot
    property real screenScale: 1.0
    property int count: 10
    property int selectedIndex: 0
    property real _rotation: 0
    property int _prevIndex: -1

    width: Math.round(46 / screenScale)
    height: width
    rotation: _rotation

    // Resets previous index tracking without spinning on initial open.
    function snapTo(idx) {
        _prevIndex = idx;
    }

    onSelectedIndexChanged: {
        if (_prevIndex >= 0 && count > 0) {
            const stepFrac = 1 / count;
            const delta = selectedIndex - _prevIndex;
            const wrapped = ((delta + count / 2) % count + count) % count - count / 2;
            _rotation += wrapped * stepFrac * 360;
        }
        _prevIndex = selectedIndex;
    }

    Behavior on _rotation { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }

    property color fillColor: root.vibe ? root.vibe.accent : "#4a56d6"
    property color strokeColor: root.vibe ? root.vibe.accentBorder : "#9db2ff"
    onFillColorChanged: starCanvas.requestPaint()
    onStrokeColorChanged: starCanvas.requestPaint()
    onWidthChanged: starCanvas.requestPaint()
    onHeightChanged: starCanvas.requestPaint()

    Canvas {
        id: starCanvas
        anchors.fill: parent
        onAvailableChanged: if (available) requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const cx = width / 2, cy = height / 2;
            const outerR = width * 0.42, innerR = width * 0.19;
            ctx.clearRect(0, 0, width, height);
            ctx.beginPath();
            for (let i = 0; i < 10; i++) {
                const r = (i % 2 === 0) ? outerR : innerR;
                const ang = (Math.PI / 5) * i - Math.PI / 2;
                const x = cx + r * Math.cos(ang), y = cy + r * Math.sin(ang);
                if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.fillStyle = starRoot.fillColor;
            ctx.strokeStyle = starRoot.strokeColor;
            ctx.lineWidth = 1.5;
            ctx.fill();
            ctx.stroke();
        }
    }

    Component.onCompleted: starCanvas.requestPaint()
}
