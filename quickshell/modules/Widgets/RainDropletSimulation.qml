import QtQuick

// Simulates rain droplets and encodes state into a GPU data texture.
Item {
    id: root

    property int maxDroplets: 100
    property real maxVisualRadius: 0.009
    property real baseRadius: maxVisualRadius * 0.35
    property real baseMass: 1.0
    property real passiveGrowthRate: 0.5
    property real cohesionMassThreshold: 3.0

    // Sliding physics and trail decay parameters.
    property real gravity: 0.065
    property real slideStartVy: 0.02
    property real surfaceTensionResistance: 0.18
    property real driftAmplitude: 0.015
    property real massLossPerDistance: 2.2
    property real maxTrailLength: 0.18
    property real trailFadeDelay: 1.6
    property real trailDecayRate: 0.07

    // Texture encoding scale matching rain.frag radius decode.
    readonly property real maxRadius: 0.05

    // Spawn rate per second scaled from live precipitation intensity.
    property real precipInches: 0.0
    readonly property real spawnRatePerSec: Math.max(0.36, Math.min(3.0, 0.36 + precipInches * 3.3))

    property var droplets: []
    property int dropletCount: 0
    property int _prevDropletCount: 0
    readonly property color _clearColor: Qt.rgba(0, 0, 0, 0)
    readonly property alias dropletTexture: dropletSource

    // Maps droplet mass to a capped visual radius.
    function massToRadius(mass) {
        return Math.min(Math.pow(mass / baseMass, 1 / 3) * baseRadius, maxVisualRadius);
    }

    // Waypoint ring buffer size and spacing covering maxTrailLength.
    readonly property int pathHistoryCount: 5
    readonly property real pathRecordInterval: 0.036

    // Spawns a stationary droplet at a random screen coordinate.
    function spawnDroplet() {
        droplets.push({
            x: Math.random(),
            y: Math.random(),
            vy: 0.0,
            mass: baseMass,
            radius: baseRadius,
            sliding: false,
            slideElapsed: 0.0,
            trailLength: 0.0,
            driftPhase: Math.random() * Math.PI * 2.0,
            driftSpeed: 0.6 + Math.random() * 0.8,
            gravityFactor: 0.7 + Math.random() * 0.6,
            path: null,
            lastPathY: 0.0
        });
    }

    // Advances droplet growth, sliding, waypoints, collisions, and upload.
    function tick(dt) {
        if (droplets.length < maxDroplets && Math.random() < (1.0 - Math.exp(-spawnRatePerSec * dt))) {
            spawnDroplet();
        }

        for (let i = 0; i < droplets.length; i++) {
            const d = droplets[i];

            if (!d.sliding) {
                d.mass += passiveGrowthRate * dt;
                d.radius = massToRadius(d.mass);
                if (d.mass >= cohesionMassThreshold) {
                    d.sliding = true;
                    d.vy = slideStartVy;
                    d.slideElapsed = 0.0;
                    const startPoint = { x: d.x, y: d.y };
                    d.path = [];
                    for (let h = 0; h < pathHistoryCount; h++) d.path.push(startPoint);
                    d.lastPathY = d.y;
                }
                continue;
            }

            d.slideElapsed += dt;
            const tickJitter = 0.85 + Math.random() * 0.3;
            const netAccel = Math.max(0.0, (gravity * d.gravityFactor * tickJitter) - surfaceTensionResistance / d.mass);
            d.vy += netAccel * dt;
            const yBefore = d.y;
            d.y += d.vy * dt;
            d.x += Math.sin(d.slideElapsed * d.driftSpeed + d.driftPhase) * driftAmplitude * dt;

            // Records waypoints newest-first matching rain.frag order.
            if (!d.path) {
                const fallbackStart = { x: d.x, y: d.y };
                d.path = [];
                for (let hf = 0; hf < pathHistoryCount; hf++) d.path.push(fallbackStart);
                d.lastPathY = d.y;
            }
            if (d.y - d.lastPathY >= pathRecordInterval) {
                d.path.pop();
                d.path.unshift({ x: d.x, y: d.y });
                d.lastPathY = d.y;
            }

            const distMoved = d.y - yBefore;
            d.mass -= massLossPerDistance * Math.abs(distMoved);
            d.radius = massToRadius(Math.max(d.mass, 0.0));

            if (d.slideElapsed < trailFadeDelay) {
                d.trailLength = Math.min(d.trailLength + distMoved, maxTrailLength);
            } else {
                d.trailLength = Math.max(0.0, d.trailLength - trailDecayRate * dt);
            }
        }

        mergeCollisions();

        // Compacts surviving droplets in place without reallocating arrays.
        let writeIdx = 0;
        for (let k = 0; k < droplets.length; k++) {
            const dk = droplets[k];
            if (dk.mass > 0.01 && dk.x >= -0.02 && dk.x <= 1.02 && dk.y <= 1.02) {
                droplets[writeIdx++] = dk;
            }
        }
        droplets.length = writeIdx;

        renderToTexture();
    }

    // Encodes active droplets into the pixel grid at throttled intervals.
    property int _renderTickCounter: 0
    readonly property int renderThrottle: 3
    function renderToTexture() {
        _renderTickCounter++;
        if (_renderTickCounter % renderThrottle !== 0) return;

        const count = droplets.length;
        dropletCount = count;

        for (let i = 0; i < count; i++) {
            const d = droplets[i];
            const yNorm = Math.max(0, Math.min(1, (d.y - yEncodeMin) / yEncodeRange));
            const yCode = Math.round(yNorm * 65535);
            const yHi = Math.floor(yCode / 256) / 255;
            const yLo = (yCode % 256) / 255;

            const xNorm = Math.max(0, Math.min(1, d.x));
            const xCode = Math.round(xNorm * 65535);
            const xHi = Math.floor(xCode / 256) / 255;
            const xLo = (xCode % 256) / 255;

            row0.itemAt(i).color = Qt.rgba(
                xHi,
                yHi,
                Math.max(0, Math.min(1, d.radius / maxRadius)),
                1.0
            );
            row1.itemAt(i).color = Qt.rgba(
                Math.max(0, Math.min(1, d.trailLength / maxTrailLength)),
                d.sliding ? 1.0 : 0.0,
                yLo,
                1.0
            );
            row2.itemAt(i).color = Qt.rgba(xLo, 0.5, 0, 1.0);

            // Writes newest-first path waypoints into rows 3 through 7.
            if (d.path) {
                for (let h = 0; h < pathHistoryCount; h++) {
                    const wp = d.path[h];
                    pathRows[h].itemAt(i).color = Qt.rgba(
                        Math.max(0, Math.min(1, wp.x)),
                        Math.max(0, Math.min(1, wp.y)),
                        0, 1.0
                    );
                }
            } else {
                const stationaryColor = Qt.rgba(xNorm, Math.max(0, Math.min(1, d.y)), 0, 1.0);
                for (let hs = 0; hs < pathHistoryCount; hs++) {
                    pathRows[hs].itemAt(i).color = stationaryColor;
                }
            }
        }

        // Clears only slots vacated since the previous upload pass.
        for (let c = count; c < _prevDropletCount; c++) {
            row0.itemAt(c).color = _clearColor;
            row1.itemAt(c).color = _clearColor;
            row2.itemAt(c).color = _clearColor;
            for (let h2 = 0; h2 < pathHistoryCount; h2++) {
                pathRows[h2].itemAt(c).color = _clearColor;
            }
        }
        _prevDropletCount = count;
        dropletSource.scheduleUpdate();
    }

    // Y-axis encoding range matching rain.frag decode.
    readonly property real yEncodeMin: -0.02
    readonly property real yEncodeRange: 1.06

    // Merges overlapping droplets into the lower survivor and sums mass.
    function mergeCollisions() {
        for (let i = 0; i < droplets.length; i++) {
            const a = droplets[i];
            if (a.mass <= 0) continue;
            for (let j = i + 1; j < droplets.length; j++) {
                const b = droplets[j];
                if (b.mass <= 0) continue;
                const dx = a.x - b.x;
                const dy = a.y - b.y;
                const rSum = a.radius + b.radius;
                if (dx * dx + dy * dy < rSum * rSum) {
                    const survivor = a.y >= b.y ? a : b;
                    const loser = a.y >= b.y ? b : a;
                    survivor.mass = a.mass + b.mass;
                    survivor.radius = massToRadius(survivor.mass);
                    survivor.trailLength = Math.max(a.trailLength, b.trailLength);
                    if (a.sliding || b.sliding) {
                        if (!survivor.sliding) {
                            survivor.sliding = true;
                            survivor.vy = Math.max(a.sliding ? a.vy : 0.0, b.sliding ? b.vy : 0.0, slideStartVy);
                            survivor.slideElapsed = Math.max(a.sliding ? a.slideElapsed : 0.0, b.sliding ? b.slideElapsed : 0.0);
                            if (loser.path) {
                                survivor.path = loser.path;
                                survivor.lastPathY = loser.lastPathY;
                            } else if (!survivor.path) {
                                const mergeStart = { x: survivor.x, y: survivor.y };
                                survivor.path = [];
                                for (let hp = 0; hp < pathHistoryCount; hp++) survivor.path.push(mergeStart);
                                survivor.lastPathY = survivor.y;
                            }
                        } else {
                            survivor.vy = Math.max(a.vy, b.vy);
                        }
                    }
                    loser.mass = 0;
                    if (loser === a) break;
                }
            }
        }
    }

    // Scenegraph cell grid captured into uDroplets by ShaderEffectSource.
    readonly property int cellSize: 8
    readonly property int totalRows: 3 + pathHistoryCount
    property var pathRows: [row3, row4, row5, row6, row7]
    Item {
        id: pixelGrid
        width: root.maxDroplets * root.cellSize
        height: root.totalRows * root.cellSize

        Repeater {
            id: row0
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: 0
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row1
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row2
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize * 2
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row3
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize * 3
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row4
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize * 4
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row5
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize * 5
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row6
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize * 6
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
        Repeater {
            id: row7
            model: root.maxDroplets
            Rectangle {
                required property int index
                x: index * root.cellSize; y: root.cellSize * 7
                width: root.cellSize; height: root.cellSize
                color: root._clearColor
            }
        }
    }

    // Offscreen texture source exposing pixelGrid to rain.frag.
    ShaderEffectSource {
        id: dropletSource
        sourceItem: pixelGrid
        hideSource: true
        live: false
        smooth: false
        mipmap: false
        textureMirroring: ShaderEffectSource.MirrorVertically
        textureSize: Qt.size(root.maxDroplets * root.cellSize, root.totalRows * root.cellSize)
    }
}
