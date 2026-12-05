#version 440

// TV-static and bidirectional scanline-tear failure feedback shader.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uProgress;
};

layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

// Applies quantized noise, bidirectional tears, and premultiplied clamp.
void main() {
    vec2 uv = qt_TexCoord0;
    if (uProgress <= 0.0001) {
        fragColor = texture(source, uv) * qt_Opacity;
        return;
    }

    float tick = floor(uProgress * 12.0);
    float lineId = floor(uv.y * 40.0);
    float lineNoise = hash(vec2(lineId, tick));
    float tearDir = hash(vec2(lineId + 17.3, tick)) * 2.0 - 1.0;
    float tear = step(0.88, lineNoise) * uProgress * 0.06;
    vec2 glitchedUv = clamp(uv + vec2(tear * tearDir, 0.0), vec2(0.0), vec2(1.0));

    vec4 result = texture(source, glitchedUv);

    float n = hash(floor(uv * vec2(800.0, 600.0)) + tick * 97.0);
    result.rgb = mix(result.rgb, vec3(n), uProgress * 0.35);
    result.rgb = mix(result.rgb, result.rgb * vec3(1.15, 0.85, 0.85), uProgress);
    result.rgb = clamp(result.rgb, vec3(0.0), vec3(result.a));

    fragColor = result * qt_Opacity;
}
