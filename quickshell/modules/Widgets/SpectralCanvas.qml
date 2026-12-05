import QtQuick

// Reusable smooth end-4 spectral audio visualizer Canvas (wave, bars with peak caps, or mirrored butterfly)
// driven by shared root.cava frames (no duplicate cava processes).
Canvas {
    id: specCanvas

    property string mode: "wave"
    property bool active: true
    property color accentColor: root.vibe ? root.vibe.accent : Qt.color("#8EA6FF")
    property color accentSecondaryColor: root.vibe ? root.vibe.accentSecondary : Qt.color("#C09BFF")
    property bool sharpCorners: root.sharpCorners
    property real sidePaddingRatio: 0.0
    property real heightRatio: 0.88

    renderTarget: Canvas.FramebufferObject
    renderStrategy: Canvas.Cooperative

    property var smoothed: []
    property var peaks: []

    onActiveChanged: {
        if (!active) {
            smoothed = [];
            peaks = [];
            requestPaint();
        }
    }
    onModeChanged: requestPaint()
    onAccentColorChanged: requestPaint()
    onAccentSecondaryColorChanged: requestPaint()

    Connections {
        target: root.cava
        function onFrameSeqChanged() {
            if (!specCanvas.visible || !specCanvas.active) return;
            const raw = root.cava ? root.cava.values : [];
            if (!raw || raw.length === 0) return;
            if (specCanvas.smoothed.length !== raw.length) {
                specCanvas.smoothed = raw.slice();
                specCanvas.peaks = raw.slice();
            } else {
                const s = specCanvas.smoothed;
                const p = specCanvas.peaks;
                for (let i = 0; i < raw.length; i++) {
                    const target = raw[i];
                    s[i] = target > s[i] ? (s[i] + (target - s[i]) * 0.55) : (s[i] * 0.84 + target * 0.16);
                    p[i] = s[i] > p[i] ? s[i] : Math.max(0.0, p[i] - 0.012);
                }
            }
            specCanvas.requestPaint();
        }
    }

    onPaint: {
        const ctx = getContext("2d");
        const w = width;
        const h = height;
        ctx.clearRect(0, 0, w, h);

        const vals = specCanvas.smoothed;
        const pks = specCanvas.peaks;
        const n = vals.length;
        if (!specCanvas.active || n < 2 || w <= 0 || h <= 0) return;

        const accent = specCanvas.accentColor;
        const accent2 = specCanvas.accentSecondaryColor;
        const resolvedMode = (specCanvas.mode === "bars" || specCanvas.mode === "mirror") ? specCanvas.mode : "wave";
        const maxH = h * specCanvas.heightRatio;

        if (resolvedMode === "wave") {
            const grad = ctx.createLinearGradient(0, h - maxH, 0, h);
            grad.addColorStop(0.0, Qt.rgba(accent.r, accent.g, accent.b, 0.45));
            grad.addColorStop(0.55, Qt.rgba(accent2.r, accent2.g, accent2.b, 0.22));
            grad.addColorStop(1.0, Qt.rgba(accent.r, accent.g, accent.b, 0.04));

            const strokeGrad = ctx.createLinearGradient(0, 0, w, 0);
            strokeGrad.addColorStop(0.0, Qt.rgba(accent.r, accent.g, accent.b, 0.70));
            strokeGrad.addColorStop(0.5, Qt.rgba(accent2.r, accent2.g, accent2.b, 0.95));
            strokeGrad.addColorStop(1.0, Qt.rgba(accent.r, accent.g, accent.b, 0.70));

            const step = w / (n - 1);
            ctx.beginPath();
            ctx.moveTo(0, h);
            let prevX = 0;
            let prevY = h - vals[0] * maxH;
            ctx.lineTo(prevX, prevY);

            for (let i = 1; i < n; i++) {
                const x = i * step;
                const y = h - vals[i] * maxH;
                const midX = (prevX + x) * 0.5;
                const midY = (prevY + y) * 0.5;
                ctx.quadraticCurveTo(prevX, prevY, midX, midY);
                prevX = x;
                prevY = y;
            }
            ctx.lineTo(w, prevY);
            ctx.lineTo(w, h);
            ctx.closePath();
            ctx.fillStyle = grad;
            ctx.fill();

            ctx.beginPath();
            prevX = 0;
            prevY = h - vals[0] * maxH;
            ctx.moveTo(prevX, prevY);
            for (let i = 1; i < n; i++) {
                const x = i * step;
                const y = h - vals[i] * maxH;
                const midX = (prevX + x) * 0.5;
                const midY = (prevY + y) * 0.5;
                ctx.quadraticCurveTo(prevX, prevY, midX, midY);
                prevX = x;
                prevY = y;
            }
            ctx.lineTo(w, prevY);
            ctx.strokeStyle = strokeGrad;
            ctx.lineWidth = Math.max(1.5, Math.min(2.4, h * 0.025));
            ctx.stroke();
        } else if (resolvedMode === "bars") {
            // Classic left-to-right equalizer bars with glowing peak-hold cap ticks.
            const sidePad = Math.round(w * specCanvas.sidePaddingRatio);
            const usableW = w - sidePad * 2;
            const slotW = usableW / n;
            const barW = Math.max(2, slotW * 0.60);
            const rad = Math.min(barW * 0.5, 4);

            const barGrad = ctx.createLinearGradient(0, h - maxH, 0, h);
            barGrad.addColorStop(0.0, Qt.rgba(accent2.r, accent2.g, accent2.b, 0.92));
            barGrad.addColorStop(0.55, Qt.rgba(accent.r, accent.g, accent.b, 0.65));
            barGrad.addColorStop(1.0, Qt.rgba(accent.r, accent.g, accent.b, 0.22));

            for (let i = 0; i < n; i++) {
                const bh = Math.max(2, vals[i] * maxH);
                const bx = sidePad + i * slotW + (slotW - barW) * 0.5;
                const by = h - bh;

                ctx.fillStyle = barGrad;
                ctx.beginPath();
                ctx.moveTo(bx, h);
                ctx.lineTo(bx, by + rad);
                if (rad > 0) ctx.quadraticCurveTo(bx, by, bx + rad, by);
                ctx.lineTo(bx + barW - rad, by);
                if (rad > 0) ctx.quadraticCurveTo(bx + barW, by, bx + barW, by + rad);
                ctx.lineTo(bx + barW, h);
                ctx.closePath();
                ctx.fill();

                // Peak-hold floating tick cap
                const pk = pks[i] || 0;
                if (pk > 0.04) {
                    const capY = Math.max(2, h - pk * maxH - 4);
                    ctx.fillStyle = Qt.rgba(accent2.r, accent2.g, accent2.b, 0.95);
                    ctx.fillRect(bx, capY, barW, 2.5);
                }
            }
        } else {
            // "mirror": True centered vertical + horizontal mirrored butterfly spectrum radiating up & down from midY.
            const half = Math.floor(n / 2);
            const ordered = [];
            for (let i = half - 1; i >= 0; i--) ordered.push(vals[i]);
            for (let i = 0; i < half; i++) ordered.push(vals[i]);

            const count = ordered.length;
            const sidePad = Math.round(w * specCanvas.sidePaddingRatio);
            const usableW = w - sidePad * 2;
            const slotW = usableW / count;
            const barW = Math.max(2, slotW * 0.56);
            const rad = Math.min(barW * 0.5, 4);
            const midY = h * 0.50;
            const halfMax = h * 0.44;

            // Luminous centerline axis
            const axisGrad = ctx.createLinearGradient(sidePad, 0, w - sidePad, 0);
            axisGrad.addColorStop(0.0, Qt.rgba(accent.r, accent.g, accent.b, 0.05));
            axisGrad.addColorStop(0.5, Qt.rgba(accent2.r, accent2.g, accent2.b, 0.55));
            axisGrad.addColorStop(1.0, Qt.rgba(accent.r, accent.g, accent.b, 0.05));
            ctx.fillStyle = axisGrad;
            ctx.fillRect(sidePad, midY - 0.75, usableW, 1.5);

            const mirrorGrad = ctx.createLinearGradient(0, midY - halfMax, 0, midY + halfMax);
            mirrorGrad.addColorStop(0.0, Qt.rgba(accent2.r, accent2.g, accent2.b, 0.92));
            mirrorGrad.addColorStop(0.5, Qt.rgba(accent.r, accent.g, accent.b, 0.85));
            mirrorGrad.addColorStop(1.0, Qt.rgba(accent2.r, accent2.g, accent2.b, 0.35));
            ctx.fillStyle = mirrorGrad;

            for (let i = 0; i < count; i++) {
                const span = Math.max(3, ordered[i] * halfMax);
                const bx = sidePad + i * slotW + (slotW - barW) * 0.5;
                const topY = midY - span;
                const botY = midY + span * 0.72;
                const bh = botY - topY;
                const r = Math.min(rad, bh * 0.5);

                ctx.beginPath();
                ctx.moveTo(bx + r, topY);
                ctx.lineTo(bx + barW - r, topY);
                ctx.quadraticCurveTo(bx + barW, topY, bx + barW, topY + r);
                ctx.lineTo(bx + barW, botY - r);
                ctx.quadraticCurveTo(bx + barW, botY, bx + barW - r, botY);
                ctx.lineTo(bx + r, botY);
                ctx.quadraticCurveTo(bx, botY, bx, botY - r);
                ctx.lineTo(bx, topY + r);
                ctx.quadraticCurveTo(bx, topY, bx + r, topY);
                ctx.closePath();
                ctx.fill();
            }
        }
    }
}
