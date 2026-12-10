#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float cell;
    float heat;
    float burst;
    vec2 dims;
    vec2 shift;
    vec4 ink;
    vec4 paper;
    vec4 hole;
};

const float TAU = 6.2831853;

float bayer2(vec2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(vec2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void main() {
    vec2 p = qt_TexCoord0 * dims + shift;
    vec2 c = floor(p / cell);
    vec2 pc = (c + 0.5) * cell;
    float unit = cell * 25.0;
    vec2 u = (pc - dims * 0.5) / unit;
    float t = time * TAU * 0.5;
    float swell = sin(clamp(burst, 0.0, 1.0) * 3.14159265);
    float amp = 1.0 + 0.6 * heat + swell;
    float v = 0.0;
    float k = 0.0;
    float dim = 0.0;
    float spark = 0.0;
    vec2 lab = (hole.xy - dims * 0.5) / unit;
    vec2 ext = hole.zw / unit;
    float e = hole.z > 0.0 ? 1.0 - smoothstep(ext.x, ext.x + 0.4, abs(u.x - lab.x)) : 0.0;
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        float thick = (0.08 + 0.05 * sin(u.x * 2.5 + t * 0.8 + f * 1.7)) * (1.0 + 3.0 * swell);
        float wave = (0.09 + 0.05 * f) * amp * sin(u.x * (3.0 + f * 1.3) + t * (1.0 + 0.35 * f) + f * 2.1) + 0.025 * amp * sin(u.x * (7.0 - f) - t * 0.7 + f);
        float side = mod(f, 2.0) * 2.0 - 1.0;
        float clear = side < 0.0 ? thick + cell / unit : 0.7 * thick;
        float part = lab.y + side * (ext.y + clear + 0.15 * (0.115 + 0.05 * f) * amp);
        float y = part * e + wave * (1.0 - 0.85 * e);
        float d = (u.y - y) / max(thick, 0.01);
        float sheet = exp(-d * d) * 0.4;
        float line = exp(-pow((u.y - y - thick) * unit / (cell * 0.9), 2.0)) * 0.95;
        float here = max(sheet, line);
        if (here > v) {
            v = here;
            k = 0.5 + 0.5 * sin((u.x * 0.6 + f * 0.33) * TAU + t * 0.3);
            dim = line > sheet ? 0.0 : 0.6;
        }
        spark = max(spark, exp(-d * d * 0.3) * 0.06);
    }
    vec2 inner = fract(p / cell);
    float pip = step(inner.x, 0.67) * step(inner.y, 0.67);
    float on = step(bayer8(c) + 1.0 / 128.0, v) * pip;
    vec2 sparse = mod(c, 3.0);
    float tick = floor(time * 8.0);
    on = max(on, step(sparse.x + sparse.y, 0.5) * step(hash(c + tick), spark) * pip);
    vec3 tone = mix(ink.rgb * 0.5, min(ink.rgb * 1.3, vec3(ink.a)), k) * mix(1.0, 0.6, dim);
    fragColor = mix(paper, vec4(tone, ink.a), on) * qt_Opacity;
}
