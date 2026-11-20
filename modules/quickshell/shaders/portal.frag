#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float cell;
    float horizon;
    float arms;
    vec2 dims;
    vec4 ink;
    vec4 paper;
};

float bayer2(vec2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(vec2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

void main() {
    vec2 c = floor(qt_TexCoord0 * dims / cell);
    vec2 h = dims * 0.5;
    vec2 q = ((c + 0.5) * cell - h) / max(h, vec2(1.0));
    float r = length(q);
    float a = atan(q.y, q.x);
    float edge = max(r - horizon, 0.0);
    float spiral = 0.5 + 0.5 * sin(a * arms + log(max(r, 0.001)) * 7.0 + time * 6.2831853);
    float fall = exp(-edge * 3.2);
    float ring = exp(-pow(edge * 22.0, 2.0));
    float v = r < horizon ? 0.0 : clamp(spiral * fall * 0.85 + ring * 0.9, 0.0, 1.0);
    float on = step(bayer8(c) + 1.0 / 128.0, v);
    fragColor = mix(paper, ink, on) * qt_Opacity;
}
