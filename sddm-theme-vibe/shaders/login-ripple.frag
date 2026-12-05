#version 440

// Single-source outward ripple displacement shader for the SDDM login backdrop.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uProgress;
    vec2 uOrigin;
    float uAspect;
};

layout(binding = 1) uniform sampler2D source;

// Computes aspect-corrected circular ripple displacement and highlight.
void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = uAspect > 0.01 ? uAspect : 1.0;
    vec2 delta = vec2((uv.x - uOrigin.x) * aspect, uv.y - uOrigin.y);
    float dist = length(delta);

    float ringRadius = uProgress * max(1.7, aspect);
    float distFromFront = dist - ringRadius;
    float wave = sin(distFromFront * 24.0 - 2.0) * exp(-max(distFromFront, 0.0) * 25.0)
               * exp(-max(-distFromFront, 0.0) * 3.5);
    float endFade = 1.0 - smoothstep(0.85, 1.08, uProgress);
    float ringStrength = clamp(wave, -1.0, 1.0) * endFade;

    vec2 dir = dist > 0.0001 ? delta / dist : vec2(0.0);
    vec2 displacedUv = clamp(uv + vec2(dir.x / aspect, dir.y) * ringStrength * 0.14, vec2(0.001), vec2(0.999));

    vec4 result = texture(source, displacedUv);
    result.rgb += vec3(max(ringStrength, 0.0) * 0.25);

    fragColor = result * qt_Opacity;
}
