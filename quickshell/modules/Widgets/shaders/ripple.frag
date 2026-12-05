#version 440

// Dual-source outward water-drop ripple reveal shader for wallpapers.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uProgress;
    vec2 uOrigin;
    float uFrequency;
    float uRingWidth;
    float uDecay;
    float uAmplitude;
    float uAspect;
};

layout(binding = 1) uniform sampler2D source1;
layout(binding = 2) uniform sampler2D source2;

// Computes aspect-corrected ripple reveal with zero residual warp at end.
void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = uAspect > 0.01 ? uAspect : 1.0;
    vec2 delta = vec2((uv.x - uOrigin.x) * aspect, uv.y - uOrigin.y);
    float dist = length(delta);

    vec2 farCorner = vec2(max(uOrigin.x, 1.0 - uOrigin.x) * aspect, max(uOrigin.y, 1.0 - uOrigin.y));
    float maxReach = length(farCorner) + uRingWidth + 0.05;
    float ringRadius = uProgress * maxReach;
    float distFromFront = dist - ringRadius;
    float wave = sin(distFromFront * uFrequency - 2.0) * exp(-max(distFromFront, 0.0) * 25.0)
               * exp(-max(-distFromFront, 0.0) * uDecay);
    float endFade = 1.0 - smoothstep(0.85, 1.08, uProgress);
    float ringStrength = clamp(wave, -1.0, 1.0) * endFade;

    vec2 dir = dist > 0.0001 ? delta / dist : vec2(0.0);
    vec2 displacedUv = clamp(
        uv + vec2(dir.x / aspect, dir.y) * ringStrength * uAmplitude,
        vec2(0.001),
        vec2(0.999)
    );

    float reveal = smoothstep(ringRadius - uRingWidth, ringRadius + uRingWidth, dist);
    vec4 outgoing = texture(source1, displacedUv);
    vec4 incoming = texture(source2, displacedUv);
    vec4 result = mix(incoming, outgoing, reveal);

    result.rgb += vec3(max(ringStrength, 0.0) * 0.25);
    fragColor = result * qt_Opacity;
}
