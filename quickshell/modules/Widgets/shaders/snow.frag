#version 440

// Qt6 ShaderEffect custom-shader convention (same as ripple.frag/rain.frag).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uTime;
    vec2 uResolution;
    float uIntensity; // 0-1, flake density/brightness (fixed baseline, see snowEffect.uIntensity)
    float uWindAngle; // radians, same lean-off-vertical value rain's streaks use
    float uPrecipIntensity; // 0-1, from precipInches — light snow (0) to blizzard (1)
    vec2 uSunLightDir; // normalized-ish 2D direction the glint leans toward, real sun azimuth/elevation (PrecipitationOverlay.qml)
    vec3 uGlintTint; // warm near horizon, neutral by day, cool moonlight blue at night — same feed as rain's droplets
};

layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}

vec2 hash2(vec2 p) {
    return vec2(hash(p), hash(p + vec2(41.3, 17.9)));
}

// Smooth (bilinearly-interpolated) value noise — unlike a bare hash() per
// block, which jumps discontinuously between neighboring cells and reads
// as harsh static/gravel, this blends continuously between the 4 corner
// hashes of each cell for soft, rounded-looking variation.
float smoothNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Distance to a line segment capsule (segment a->b, thickness r) —
// negative inside, used as the building block for the snowflake arms
// below since a tapered line is the natural primitive for a dendrite
// branch, unlike a single hexagon SDF (which only ever gives a plain
// 6-sided blob, not an actual branching crystal).
float sdCapsule(vec2 p, vec2 a, vec2 b, float r) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

// A stylized 6-fold dendritic snowflake: fold space into one 60-degree
// wedge (abs(mod(angle, wedge) - wedge/2) collapses all 6 arms onto a
// single local frame), then build ONE arm out of capsule segments — a
// tapered spine from center to tip plus two side barbs — and the fold
// reproduces it symmetrically around the full circle. This is what makes
// it read as an actual snowflake rather than a hexagon/cube, per
// feedback that a plain faceted hexagon still looked like "falling
// balls"/cubes, not real snowflakes.
float snowflakeSDF(vec2 p, float size, float spin) {
    float r = length(p);
    float theta = atan(p.y, p.x) + spin;
    float wedge = 3.14159265 / 3.0;
    float a = abs(mod(theta, wedge) - wedge * 0.5);
    vec2 q = r * vec2(cos(a), sin(a));

    float R = size;
    // Tapered spine: thicker capsule near the center, thinner out to the tip.
    float d = sdCapsule(q, vec2(0.0), vec2(R * 0.4, 0.0), size * 0.11);
    d = min(d, sdCapsule(q, vec2(R * 0.3, 0.0), vec2(R, 0.0), size * 0.045));
    // Two side barbs angled off the spine, closer to the tip than the
    // center — real dendrite branches cluster outward, not near the core.
    vec2 barbDir = vec2(cos(0.95), sin(0.95));
    d = min(d, sdCapsule(q, vec2(R * 0.5, 0.0), vec2(R * 0.5, 0.0) + barbDir * R * 0.22, size * 0.035));
    d = min(d, sdCapsule(q, vec2(R * 0.74, 0.0), vec2(R * 0.74, 0.0) + barbDir * R * 0.16, size * 0.028));
    // Small central hexagonal-ish plate (real snowflakes have a solid
    // core the arms branch out from) — plain radial distance is close
    // enough at this size.
    d = min(d, r - size * 0.14);
    return d;
}

// Worley/cellular noise: distance to nearest jittered grid point. Cell
// boundaries (where the two nearest points are roughly equidistant) trace
// out branching vein-like lines. Returns (f1, f2), nearest and
// second-nearest distances — f1 alone also doubles as a pseudo ice-depth
// field (low near a cell's jittered "seed" point, like the thick center of
// an ice crystal, rising toward the boundary).
vec2 worley(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float f1 = 8.0, f2 = 8.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 neighbor = vec2(float(x), float(y));
            vec2 point = neighbor + hash2(i + neighbor);
            float dist = length(point - f);
            if (dist < f1) { f2 = f1; f1 = dist; }
            else if (dist < f2) { f2 = dist; }
        }
    }
    return vec2(f1, f2);
}

// One layer of falling flakes at a given grid scale. Each cell holds at most
// one flake. Horizontal motion is two independent terms added together:
//   - shake: a per-flake wobble (own random phase/amplitude/frequency),
//     present regardless of wind — snow visibly zigzags even in still air.
//   - windDrift: a steady lean proportional to uWindAngle, shared direction
//     across all flakes (same idea as rain's streak lean).
// density/speed both scale with uPrecipIntensity, but threshold/size are
// capped (see comments below) so "blizzard" reads as a dense flurry rather
// than flakes overlapping into a solid checkerboard/static look — that was
// a real bug found during a forced-high-intensity test, not just a taste
// call.
//
// Returns (mask, glint, refractX, refractY): mask is the flake's coverage;
// glint is real directional lighting from the shape's own procedural
// gradient; refractX/Y is a small UV-space offset (converted from local
// grid-space units back to screen UV via /scale) so main() can sample the
// background through each flake along its own surface gradient, same
// lensing idea rain's droplets and the frost ice already use — this is
// what makes a flake look like real refractive ice instead of a flat
// painted/tinted shape.
vec4 flakeLayer(vec2 uv, float scale, float baseSpeed, float seed) {
    float windDrift = sin(uWindAngle) * mix(0.4, 2.5, uPrecipIntensity);
    float shakeAmp = (0.25 + hash(vec2(seed, 1.7)) * 0.2) * mix(0.6, 1.6, uPrecipIntensity);
    float shakeFreq = 0.5 + hash(vec2(seed, 4.2)) * 0.5;
    float shakePhase = hash(vec2(seed, 8.9)) * 6.283;
    float spinBase = mix(0.4, 1.1, hash(vec2(seed, 6.6))) * (hash(vec2(seed, 7.7)) > 0.5 ? 1.0 : -1.0);
    float threshold = mix(0.88, 0.74, uPrecipIntensity);

    // A flake's rendered center can shift sideways by up to shakeAmp+
    // windDrift from its lane's nominal position — if that's more than
    // half a cell width, the shifted shape would need pixels that belong
    // to the NEXT lane over, but each pixel only naturally knows its own
    // lane's occupancy/hash. Without checking neighbors, the flake gets
    // clipped hard at its own lane's boundary as it drifts, which is what
    // kept reading as "disappearing when it strays too far left or
    // right" even after an earlier fix stopped the different-cell-
    // occupancy popping. Checking the lane to each side and keeping
    // whichever candidate is actually closest to this pixel is the
    // standard fix for a procedural shape that can overflow its cell.
    float pixelLane = floor(uv.x * scale);
    float bestDist = 1e5;
    float bestOccupancy = 0.0;
    float bestSize = 1.0;

    for (int dx = -1; dx <= 1; dx++) {
        float laneX = pixelLane + float(dx);
        float massFactor = hash(vec2(laneX, seed + 7.0));
        float speed = baseSpeed * mix(0.5, 2.2, uPrecipIntensity) * mix(0.4, 3.2, massFactor);
        // Minus, not plus: matches rainStreaks' confirmed-working scroll
        // convention in rain.frag — uv.y increases downward in Qt's
        // texture-coord space, so subtracting is what reads as falling.
        // Computed per-lane since speed (and thus fall position) depends
        // on that lane's own massFactor.
        float laneGridY = uv.y * scale - uTime * speed - seed * 53.0;
        float shake = sin(uTime * shakeFreq + shakePhase + laneGridY * 1.3) * shakeAmp;

        float cellY = floor(laneGridY);
        float r = hash(vec2(laneX, cellY) + seed);
        // Floor raised from an earlier 0.6 to 0.74 — at 0.6, combined with
        // the soft wide mask below, adjacent cells' flakes overlapped
        // heavily enough at full blizzard intensity to blanket the whole
        // screen in a checkerboard haze instead of reading as individual
        // flakes, confirmed via a forced-max-intensity screenshot test.
        float occupancy = step(threshold, r);
        if (occupancy < 0.5) continue;

        // Ceiling raised slightly (0.12 -> 0.135) for more visual
        // weight/heft, now that the hexagon/snowflake's hard-edged facets
        // read as solid mass rather than a soft blob simply getting bigger.
        float size = mix(0.05, 0.135, massFactor);
        vec2 cellUv = vec2(uv.x * scale - laneX - 0.5 + shake + windDrift, fract(laneGridY) - 0.5);

        // Rotation/spin: tied to lateral motion, not a bare time multiply —
        // `shake` itself (the oscillating zigzag offset) drives most of
        // the spin, so a flake visibly tumbles as it wobbles side to side,
        // plus a smaller steady contribution from windDrift (a constant
        // crosswind imparts a constant spin too). Per feedback: spin
        // should come from side-to-side motion, not just an independent
        // clock.
        float spin = uTime * spinBase + shake * 2.2 + windDrift * 0.6;

        // Real dendritic snowflake shape (6-fold branching arms), not a
        // hexagon — per feedback that a plain faceted hex still read as
        // cubes/balls, not actual snowflakes.
        float d = snowflakeSDF(cellUv, size, spin);
        if (d < bestDist) {
            bestDist = d;
            bestOccupancy = occupancy;
            bestSize = size;
        }
    }

    float dist = bestDist;
    float occupancy = bestOccupancy;
    float size = bestSize;
    float mask = occupancy * (1.0 - smoothstep(-size * 0.06, size * 0.06, dist));

    // Lighting from the shape's own procedural gradient (screen-space
    // derivatives of the distance field) instead of a hand-picked facet
    // direction — this naturally follows the branching arms' real local
    // orientation, so the highlight sits correctly on each thin spine/barb
    // rather than one fixed direction per 60-degree wedge.
    vec2 gradD = vec2(dFdx(dist), dFdy(dist));
    vec2 n2 = gradD / max(length(gradD), 1e-4);
    vec3 normal3 = normalize(vec3(n2 * 0.8, 0.45));
    vec3 lightDir3 = normalize(vec3(uSunLightDir, 0.6));
    float diffuse = max(0.0, dot(normal3, lightDir3));
    float edgeProximity = clamp(1.0 + dist / max(size, 1e-4), 0.0, 1.0);
    float fresnel = pow(edgeProximity, 4.0);
    float glint = occupancy * mask * max(diffuse * 0.45, fresnel * 0.35);

    // Soft ambient glow extending beyond the flake's hard edge — not tied
    // to sun direction like glint above (so it still shows at night/no
    // direct light), just a gentle halo that sells "small glowing ice
    // crystal" per feedback.
    float glow = occupancy * smoothstep(size * 2.4, size * 0.3, dist) * 0.4;

    // Refraction: offset for sampling the real background through this
    // flake, along its own surface gradient (n2), converted from local
    // grid-space units back to screen-UV space via /scale. Zero outside
    // the flake's mask so it's inert everywhere else.
    vec2 refractOffset = n2 * mask * 0.35 / scale;

    return vec4(mask, glint + glow, refractOffset.x, refractOffset.y);
}

// Video-game-style frost vignette: concentrated in the corners, thin along
// the straight edge midpoints, and fully clear through the center — not a
// uniform band hugging all four edges equally (that read as "too much of
// the screen covered" against feedback). cornerBand uses distance to the
// nearest corner (short along a diagonal) while edgeBand uses the usual
// nearest-edge distance (thin strip); taking their max gives the classic
// bulged-in-the-corners look same as a damage/cold vignette overlay.
//
// Returns (shadow, crystalGlow, refractX, refractY): shadow multiplies in
// (works against any background brightness); crystalGlow is a lit,
// height-mapped crack pattern (real depth via a dFdx/dFdy-derived normal,
// not a flat painted line); refractX/Y is a small UV offset so whatever is
// directly behind the ice visibly bends through it, like real ice does.
vec4 frostEdge(vec2 uv, float aspect) {
    // Purely radial from the nearest corner — NOT combined with a
    // nearest-edge-distance term. An edge-distance term (tried earlier)
    // doesn't taper along the edge's length, so it reads as a full-width
    // strip hugging each side, not a corner bulge — that's what was still
    // covering "too much of the screen" despite intending a corner-only
    // look. Pure corner-distance naturally hits ~0 at every edge midpoint
    // and the center, same as a real game cold/damage vignette.
    vec2 edgeUv = vec2(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
    float cornerDist = length(edgeUv);
    float band = pow(1.0 - smoothstep(0.0, 0.22, cornerDist), 1.8);

    float buildupOverTime = clamp(uTime / 45.0, 0.0, 1.0);
    float strength = band * uPrecipIntensity * buildupOverTime;

    vec2 crystalUv = vec2(uv.x * aspect, uv.y) * 22.0 + 13.7;
    vec2 w = worley(crystalUv);
    float height = 1.0 - w.x; // pseudo ice-thickness field
    float vein = 1.0 - smoothstep(0.0, 0.06, w.y - w.x); // bright crack lines at cell boundaries

    vec2 coarseUv = vec2(uv.x * aspect, uv.y) * 9.0;
    vec2 w2 = worley(coarseUv);
    float vein2 = 1.0 - smoothstep(0.0, 0.08, w2.y - w2.x);

    // Real per-pixel normal from the procedural height field via screen-
    // space derivatives — this is what gives the crack network actual
    // relief (facets catching light differently) instead of a flat
    // painted-on line pattern.
    vec2 gradient = vec2(dFdx(height), dFdy(height));
    vec3 iceNormal = normalize(vec3(-gradient * 2.5, 1.0));
    vec3 lightDir3 = normalize(vec3(uSunLightDir, 0.6));
    float diffuse = max(0.0, dot(iceNormal, lightDir3));
    float fresnel = pow(1.0 - clamp(iceNormal.z, 0.0, 1.0), 2.5);
    float lit = max(diffuse * 0.6, fresnel * 0.5);

    float crystalCoverage = clamp(vein * 0.7 + vein2 * 0.4 + height * 0.1, 0.0, 1.0);
    // Crystal highlight boosted (0.35 -> 0.5 base, clamp ceiling raised)
    // now that it's layered on top of an actual film instead of being
    // almost the only visible thing — per feedback the cracks showed but
    // the ice didn't read as a real layer sitting on the glass.
    float crystalGlow = crystalCoverage * (0.5 + lit) * strength;

    // Refraction widened (0.025 -> 0.04) — a real ice layer should bend
    // the background behind it more noticeably, not just a token amount.
    vec2 refractOffset = gradient * 0.04 * strength;

    // Film: a flat, even translucent icy layer across the whole
    // corner-vignette area (not just the crack-line texture) — this is
    // the actual "layer of ice on top of the glass" the crack/highlight
    // detail sits on top of. Opacity scales well past the old 0.45 cap
    // (up to 0.8 at full corner/intensity/buildup strength) since
    // feedback was specifically that the icing wasn't visible enough.
    float film = clamp(strength * 1.1, 0.0, 0.8);
    return vec4(film, clamp(crystalGlow, 0.0, 1.0), refractOffset.x, refractOffset.y);
}

// Snow accumulating along the bottom edge — ramps in over real time while
// snow is active, confined to a band near uv.y = 1.
//
// Returns (fill, shadow): fill is the snow pile's own coverage (speckled,
// not flat); shadow is a thin darker line right at the pile's top edge so
// the pile stays visibly separated from the background even when the
// background is itself pale/white.
// Layered smoothNoise (genuinely continuous, bilinearly interpolated) for
// the pile's top silhouette. An earlier version summed sine waves whose
// phase was hash-randomized PER INTEGER SEGMENT (floor(x*freq)) — that
// phase jumps discontinuously at every segment boundary, which kinked the
// height field into sharp rectangular steps instead of rounded hills, the
// actual cause of the "dirty gravel"/blocky look, not just surface
// texture contrast. smoothNoise has no such discontinuity. Large-scale
// term reads as broad drift mounds, smaller-scale terms add gentle rolling
// detail on top.
float pileNoise(float x) {
    float n = (smoothNoise(vec2(x * 5.0, 0.0)) - 0.5) * 1.0;
    n += (smoothNoise(vec2(x * 11.0, 7.3)) - 0.5) * 0.5;
    n += (smoothNoise(vec2(x * 23.0, 2.1)) - 0.5) * 0.25;
    return n * 0.57; // roughly [-0.5, 0.5]
}

vec2 bottomBuildup(vec2 uv) {
    // Ramp shortened (120s wall-clock equivalent -> 60s) and bandHeight
    // ceiling raised (0.11 -> 0.16) — same visibility issue as frost had:
    // with intensity floored at 0.35 (real snow is rare), the old 90s/0.11
    // combo produced an easy-to-miss sliver even once fully ramped.
    float buildupOverTime = clamp(uTime / 60.0, 0.0, 1.0) * uPrecipIntensity;
    float bandHeight = mix(0.02, 0.16, buildupOverTime);

    // Actual drift/mound silhouette, not a near-flat line with a token
    // wobble (the old 0.004*bandHeight amplitude was imperceptible) — per
    // feedback "band, not pile". Local pile height varies roughly
    // 0.35x-1.65x the base bandHeight across the screen, so some columns
    // genuinely mound up while others stay thin, the way real snow drifts
    // unevenly instead of forming a ruler-straight line.
    float localHeight = bandHeight * (1.0 + pileNoise(uv.x) * 1.3);
    float edge = 1.0 - localHeight;

    // Transition width scales with the local pile height too, so a tall
    // mound gets a proportionally soft/rounded top instead of every
    // column sharing one fixed-width edge regardless of how tall it is.
    // Solidity multiplier (2.6x) pushes fill toward fully opaque well
    // before buildupOverTime maxes out — packed snow on the ground should
    // read as clearly more solid than individual translucent falling
    // flakes (capped at 0.42 alpha), not similarly faint.
    float fill = clamp(smoothstep(edge, edge + localHeight * 0.35, uv.y) * buildupOverTime * 2.6, 0.0, 1.0);

    // Smooth, low-contrast surface variation instead of the old blocky
    // per-pixel-block hash() (0.25 contrast, hard-edged 12px cells) — that
    // combination of harsh and coarse is what read as dirty gravel/static
    // rather than snow. Two octaves of smoothNoise, gentle contrast (0.12).
    float surface = smoothNoise(uv * uResolution * 0.025) * 0.7 + smoothNoise(uv * uResolution * 0.07) * 0.3;
    float speckle = surface * 0.12 + 0.88;
    fill *= speckle;

    // Soft rounded shading across each mound: a brighter highlight near
    // the crest, gently darker toward the dips on either side — derived
    // from the pile silhouette's own slope (finite difference of
    // pileNoise), so the shading actually follows the mound shape instead
    // of being flat, reinforcing the rounded/bumpy look rather than a
    // uniform flat-white fill.
    float slope = (pileNoise(uv.x + 0.004) - pileNoise(uv.x - 0.004)) / 0.008;
    float roundedShade = 1.0 - clamp(slope * 0.06, -0.12, 0.12);

    float shadow = smoothstep(edge - 0.012, edge, uv.y) * (1.0 - smoothstep(edge, edge + 0.014, uv.y));
    shadow *= buildupOverTime * 0.5;

    return vec2(clamp(fill * roundedShade, 0.0, 1.0), clamp(shadow, 0.0, 1.0));
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = uResolution.x / max(uResolution.y, 1.0);
    vec2 aspectUv = vec2(uv.x * aspect, uv.y);

    vec4 layer1 = flakeLayer(aspectUv, 10.0, 0.18, 1.0);
    vec4 layer2 = flakeLayer(aspectUv, 16.0, 0.3, 2.0) * 0.85;
    vec4 layer3 = flakeLayer(aspectUv, 24.0, 0.45, 3.0) * 0.7;
    // Fine "snow dust" layer — same mechanism, much higher grid scale
    // (42 vs 10-24) so flakes render tiny (their dendritic arms mostly
    // sub-pixel, reading as soft specks rather than distinct crystals),
    // filling in the visual gaps between the three larger flake layers
    // per feedback that the air between the big snowflakes looked empty.
    vec4 layer4 = flakeLayer(aspectUv, 42.0, 0.6, 4.0) * 0.55;

    float flakeWeightSum = layer1.x + layer2.x + layer3.x + layer4.x;
    float flakes = clamp(flakeWeightSum, 0.0, 1.0) * uIntensity;
    float flakeGlint = max(max(max(layer1.y, layer2.y), layer3.y), layer4.y) * uIntensity;
    vec2 flakeRefract = (layer1.zw * layer1.x + layer2.zw * layer2.x + layer3.zw * layer3.x + layer4.zw * layer4.x) / max(flakeWeightSum, 1e-4);

    vec4 frost = frostEdge(uv, aspect);
    float frostFilm = clamp(frost.x * uIntensity, 0.0, 1.0);
    float frostGlow = clamp(frost.y * uIntensity, 0.0, 1.0);
    vec2 buildup = clamp(bottomBuildup(uv) * uIntensity, 0.0, 1.0);
    float flakeAlpha = clamp(flakes, 0.0, 1.0) * 0.42;

    // Composites snow, frost, and buildup onto a transparent background layer.
    vec4 result = vec4(0.0);
    if (flakeAlpha > 0.001 || frostFilm > 0.001 || frostGlow > 0.001) {
        vec2 refractOffset = (frost.zw + flakeRefract) * uIntensity;
        vec3 bgSample = texture(source, clamp(uv + refractOffset, vec2(0.002), vec2(0.998))).rgb;
        if (flakeAlpha > 0.001) {
            vec3 flakeColor = mix(bgSample, vec3(1.0), 0.3) + uGlintTint * flakeGlint;
            result = mix(result, vec4(flakeColor, 1.0), flakeAlpha);
        }
        if (frostFilm > 0.001) {
            vec3 filmColor = mix(bgSample, vec3(0.82, 0.92, 1.0), 0.65);
            result = mix(result, vec4(filmColor, 1.0), frostFilm);
        }
        if (frostGlow > 0.001) {
            result = mix(result, vec4(vec3(0.95, 0.98, 1.0), 1.0), frostGlow);
        }
    }

    if (buildup.x > 0.001) {
        result = mix(result, vec4(vec3(0.97, 0.98, 1.0), 1.0), buildup.x);
    }
    if (buildup.y > 0.001) {
        result = mix(result, vec4(vec3(0.55, 0.62, 0.72), 1.0), buildup.y * 0.5);
    }

    fragColor = result * qt_Opacity;
}
