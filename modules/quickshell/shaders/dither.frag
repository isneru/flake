#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float cell;
    float soft;
    vec2 origin;
    vec2 dims;
};

layout(binding = 1) uniform sampler2D source;

float bayer2(vec2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(vec2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

void main() {
    vec2 c = floor(qt_TexCoord0 * dims / cell);
    vec2 o = origin * dims;
    float far = max(max(length(o), length(o - vec2(dims.x, 0.0))), max(length(o - vec2(0.0, dims.y)), length(o - dims)));
    float d = length((c + 0.5) * cell - o) / max(far, 1.0);
    float v = progress * (1.0 + soft) - d * soft;
    float a = step(bayer8(c) + 1.0 / 128.0, v);
    fragColor = texture(source, qt_TexCoord0) * a * qt_Opacity;
}
