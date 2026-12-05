#version 440

// Rain-on-glass shader rendering simulated droplets and falling streaks.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uTime;
    vec2 uResolution;
    float uIntensity;
    float uWindAngle;
    float uPrecipIntensity;
    int uDropletCount;
    vec2 uSunLightDir;
    vec3 uGlintTint;
    float uCavaExclusionY;
};

layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D uDroplets;

const float STREAK_SPEED = 2.6;

float hash1(float n) {
    return fract(sin(n) * 43758.5453);
}
float hash2(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Evaluates aspect-corrected droplets and trails with bounding rejection.
vec4 droplets(vec2 uv, float aspect) {
    float bestMask = 0.0;
    vec2 bestRefraction = vec2(0.0);
    float bestGlint = 0.0;
    float bestRim = 0.0;

    int safeDropletCount = min(uDropletCount, 100);
    for (int i = 0; i < safeDropletCount; i++) {
        vec4 pos = texelFetch(uDroplets, ivec2(i * 8 + 4, 4), 0);
        if (pos.a < 0.5) continue;

        float radius = pos.b * 0.05;
        float coarseX = pos.r;
        float coarseY = pos.g * 1.06 + (-0.02);
        if (abs(uv.x - coarseX) * aspect > radius + 0.06
            || uv.y > coarseY + radius * 2.5 + 0.02
            || uv.y < coarseY - 0.22) {
            continue;
        }

        vec4 trailData = texelFetch(uDroplets, ivec2(i * 8 + 4, 8 + 4), 0);
        float trailLength = trailData.r * 0.18;
        float isSliding = step(0.5, trailData.g);
        vec4 xLoData = texelFetch(uDroplets, ivec2(i * 8 + 4, 16 + 4), 0);

        // Reconstructs 16-bit droplet coordinates.
        float yCode = pos.g * 255.0 * 256.0 + trailData.b * 255.0;
        float yNorm = yCode / 65535.0;
        float centerY = yNorm * 1.06 + (-0.02);
        float xCode = pos.r * 255.0 * 256.0 + xLoData.r * 255.0;
        float centerX = xCode / 65535.0;
        vec2 center = vec2(centerX, centerY);

        // Computes aspect-corrected vertical teardrop head mask.
        vec2 d = vec2((uv.x - center.x) * aspect, uv.y - center.y);
        vec2 dd = vec2(d.x, d.y * 0.65);
        float dist = length(dd);
        float headMask = smoothstep(radius, radius * 0.88, dist);

        float trailShape = 0.0;
        float bestSegDist = 1e9;
        float trailWidth = radius * 0.42;

        // Evaluates trail polyline for sliding droplets with active trails.
        if (isSliding > 0.5 && trailLength > 1e-4) {
            vec2 wp0 = texelFetch(uDroplets, ivec2(i * 8 + 4, 3 * 8 + 4), 0).xy;
            vec2 wp1 = texelFetch(uDroplets, ivec2(i * 8 + 4, 4 * 8 + 4), 0).xy;
            vec2 wp2 = texelFetch(uDroplets, ivec2(i * 8 + 4, 5 * 8 + 4), 0).xy;
            vec2 wp3 = texelFetch(uDroplets, ivec2(i * 8 + 4, 6 * 8 + 4), 0).xy;
            vec2 wp4 = texelFetch(uDroplets, ivec2(i * 8 + 4, 7 * 8 + 4), 0).xy;

            vec2 pathPts[6];
            pathPts[0] = center;
            pathPts[1] = wp0;
            pathPts[2] = wp1;
            pathPts[3] = wp2;
            pathPts[4] = wp3;
            pathPts[5] = wp4;

            float bestSegRealDist = 0.0;
            float accumDist = 0.0;
            for (int s = 0; s < 5; s++) {
                vec2 a = pathPts[s];
                vec2 b = pathPts[s + 1];
                vec2 pa = vec2((uv.x - a.x) * aspect, uv.y - a.y);
                vec2 ba = vec2((b.x - a.x) * aspect, b.y - a.y);
                float segLen = length(ba);
                float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
                float segDist = length(pa - ba * h);
                if (segDist < bestSegDist) {
                    bestSegDist = segDist;
                    bestSegRealDist = accumDist + h * segLen;
                }
                accumDist += segLen;
            }

            float bestSegProgress = clamp(bestSegRealDist / 0.18, 0.0, 1.0);
            trailWidth = mix(radius * 0.42, radius * 0.36, bestSegProgress);
            float trailFade = smoothstep(trailLength, trailLength * 0.75, bestSegRealDist);
            trailShape = smoothstep(trailWidth, trailWidth * 0.82, bestSegDist) * trailFade;
        }

        float mask = max(headMask, trailShape);

        // Shades winning droplet refraction, rim coverage, and sun highlights.
        if (mask > bestMask) {
            bestMask = mask;
            vec2 n = clamp(dd / max(radius, 1e-4), -1.0, 1.0);
            float bulge = sqrt(max(0.0, 1.0 - dot(n, n)));
            bulge *= mix(0.55, 1.15, smoothstep(-radius, radius, d.y));
            bestRefraction = -n * radius * bulge * headMask * 1.6;
            bestRim = max(headMask * 0.45, trailShape * 0.42);

            vec3 normal3 = normalize(vec3(n.x, n.y, max(bulge, 0.15)));
            vec3 lightDir3 = normalize(vec3(uSunLightDir, 0.6));
            float diffuse = max(0.0, dot(normal3, lightDir3));
            bestGlint = max(bestGlint, diffuse * headMask * 0.15);

            float fresnel = pow(1.0 - bulge, 3.0) * headMask;
            bestGlint = max(bestGlint, fresnel * 0.2);

            if (trailShape > 0.001) {
                float crossPos = clamp(bestSegDist / max(trailWidth, 1e-4), 0.0, 1.0);
                float tubeZ = sqrt(max(0.0, 1.0 - crossPos * crossPos));
                vec3 trailNormal3 = normalize(vec3(crossPos, 0.0, max(tubeZ, 0.15)));
                float trailDiffuse = max(0.0, dot(trailNormal3, lightDir3));
                float trailFresnel = pow(1.0 - tubeZ, 2.5);
                bestGlint = max(bestGlint, trailShape * max(trailDiffuse * 0.18, trailFresnel * 0.12));
            }
        }
    }

    return vec4(bestRefraction, bestGlint, bestRim);
}

// Generates aspect-corrected wind-angled rain streaks and highlights.
vec2 rainStreaks(vec2 uv, float aspect, float columns, float rows, float speed, float angle, float seed) {
    vec2 p = vec2(uv.x * aspect, uv.y);
    float s = sin(angle), c = cos(angle);
    vec2 ruv = vec2(p.x * c - p.y * s, p.x * s + p.y * c);

    float gust = sin(ruv.y * 2.2 + uTime * 0.35 + seed * 4.0) * 0.05
               + sin(uTime * 0.12 + seed * 9.0) * 0.03;
    ruv.x += gust;

    vec2 grid = vec2(ruv.x * columns, ruv.y * rows - uTime * speed);
    vec2 cell = floor(grid);
    vec2 cellUv = fract(grid) - 0.5;

    float existThreshold = mix(0.85, 0.4, uPrecipIntensity);
    float present = step(existThreshold, hash2(cell + seed + 3.3));
    float streakLen = 0.12 + hash2(cell + seed + 5.1) * 0.85;
    float width = 0.025 + hash2(cell + seed + 9.4) * 0.09;

    float horiz = smoothstep(width, 0.0, abs(cellUv.x));
    float vert = smoothstep(0.5, 0.5 - streakLen, abs(cellUv.y));
    float mask = present * horiz * vert;

    float crossPos = clamp(cellUv.x / max(width, 1e-4), -1.0, 1.0);
    float tubeZ = sqrt(max(0.0, 1.0 - crossPos * crossPos));
    vec2 crossScreen = crossPos * vec2(c, s);
    vec3 normal3 = normalize(vec3(crossScreen, max(tubeZ, 0.15)));
    vec3 lightDir3 = normalize(vec3(uSunLightDir, 0.6));
    float diffuse = max(0.0, dot(normal3, lightDir3));
    float fresnel = pow(1.0 - tubeZ, 2.5);
    float highlight = mask * max(diffuse * 0.5, fresnel * 0.3);

    return vec2(mask, highlight);
}

// Composites falling streaks and refracted droplets onto a transparent layer.
void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = uResolution.y > 1.0 ? (uResolution.x / uResolution.y) : 1.0;

    vec2 streak1v = rainStreaks(uv, aspect, 42.0, 12.0, STREAK_SPEED, uWindAngle, 1.0);
    float streaks = clamp(streak1v.x, 0.0, 1.0);
    float streakHighlight = streak1v.y;
    float streakAlpha = clamp(streaks * 0.45 + streakHighlight * 0.3, 0.0, 1.0)
                      * uIntensity * mix(0.25, 0.8, uPrecipIntensity);

    vec4 dp = droplets(uv, aspect);
    float dropletAlpha = clamp(dp.w * 1.6, 0.0, 1.0);

    vec4 result = vec4(0.0);
    if (streakAlpha > 0.001) {
        vec3 streakColor = texture(source, uv).rgb + vec3(streakHighlight * 0.25);
        result = mix(result, vec4(streakColor, 1.0), streakAlpha);
    }

    if (dropletAlpha > 0.001) {
        vec2 refraction = vec2(dp.x / aspect, dp.y) * uIntensity * 3.2;
        float dropletRim = dp.w * uIntensity;
        float dropletGlint = dp.z * uIntensity * 0.35;
        vec2 blurUv = clamp(uv + refraction, vec2(0.002), vec2(0.998));
        float blurR = max(dp.w, 0.001) * 0.015;
        vec2 blurX = vec2(blurR / aspect, 0.0);
        vec2 blurY = vec2(0.0, blurR);
        vec3 dropletColor = texture(source, blurUv).rgb * 0.4;
        dropletColor += texture(source, clamp(blurUv + blurX, vec2(0.002), vec2(0.998))).rgb * 0.15;
        dropletColor += texture(source, clamp(blurUv - blurX, vec2(0.002), vec2(0.998))).rgb * 0.15;
        dropletColor += texture(source, clamp(blurUv + blurY, vec2(0.002), vec2(0.998))).rgb * 0.15;
        dropletColor += texture(source, clamp(blurUv - blurY, vec2(0.002), vec2(0.998))).rgb * 0.15;
        dropletColor = mix(dropletColor, dropletColor * 0.92, dropletRim);
        dropletColor += uGlintTint * dropletGlint;
        result = mix(result, vec4(dropletColor, 1.0), dropletAlpha);
    }

    float cavaFade = smoothstep(1.0 - uCavaExclusionY, 1.0 - uCavaExclusionY * 1.4, uv.y);
    result *= cavaFade;

    fragColor = result * qt_Opacity;
}
