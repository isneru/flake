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
    float corner;
    float fill;
    float glow;
    float check;
    float bad;
    float lead;
    float soft;
    vec4 full;
    vec4 hot;
    vec4 wrong;
};

const float TAU = 6.2831853;

float bayer2(vec2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(vec2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

float typed(float x) {
    return fill > 0.5 ? 1.0 - smoothstep(fill - soft, fill, x) : 0.0;
}

float tip(float x) {
    float d = (x - max(fill - 0.35 * soft, lead)) / (0.5 * soft);
    return exp(-d * d) * glow;
}

float field(vec2 c, out float k, out float dim) {
    vec2 pc = (c + 0.5) * cell;
    float unit = cell * 25.0;
    vec2 u = (pc - dims * 0.5) / unit;
    float t = time * TAU * 0.5;
    float swell = sin(clamp(burst, 0.0, 1.0) * 3.14159265);
    float amp = 1.0 + 0.6 * heat + swell;
    float body = mix(0.4, 0.9, max(typed(pc.x), 0.8 * tip(pc.x)));
    float v = 0.0;
    k = 0.0;
    dim = 0.0;
    vec2 lab = (hole.xy - dims * 0.5) / unit;
    vec2 ext = hole.zw / unit;
    float e = hole.z > 0.0 ? 1.0 - smoothstep(ext.x, ext.x + 0.4, abs(u.x - lab.x)) : 0.0;
    float room = dims.y * 0.5 / unit - abs(lab.y) - ext.y - cell / unit;
    float fit = clamp((room - 0.07 * amp) / (0.39 * (1.0 + 3.0 * swell) + 0.04), 0.3, 1.0);
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        float thick = (0.08 + 0.05 * sin(u.x * 2.5 + t * 0.8 + f * 1.7)) * (1.0 + 3.0 * swell);
        thick *= mix(1.0, fit, e);
        float wave = (0.09 + 0.05 * f) * amp * sin(u.x * (2.0 + f * 0.6) + t * (1.0 + 0.35 * f) + f * 2.1) + 0.02 * amp * sin(u.x * (4.0 - f * 0.5) - t * 0.7 + f);
        float side = mod(f, 2.0) * 2.0 - 1.0;
        float clear = side < 0.0 ? thick + cell / unit : 0.7 * thick;
        float part = lab.y + side * (ext.y + clear + 0.15 * (0.115 + 0.05 * f) * amp);
        float y = part * e + wave * (1.0 - e) + side * e * 0.07 * amp * (0.5 + 0.5 * sin(u.x * (2.0 + f * 0.5) + t * (0.8 + 0.3 * f) + f * 1.3));
        float d = (u.y - y) / max(thick, 0.01);
        float sheet = exp(-d * d) * body;
        float line = exp(-pow((u.y - y - thick) * unit / (cell * 0.9), 2.0)) * 0.95;
        float here = max(sheet, line);
        if (here > v) {
            v = here;
            k = 0.5 + 0.5 * sin((u.x * 0.6 + f * 0.33) * TAU + t * 0.3);
            dim = line > sheet ? 0.0 : 0.6;
        }
    }
    vec2 q = abs(pc - dims * 0.5) - dims * 0.5 + corner;
    float edge = corner - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);
    return v * smoothstep(0.0, 3.0 * cell, edge);
}

bool lit(vec2 c) {
    float k;
    float dim;
    return field(c, k, dim) > bayer8(c) + 1.0 / 128.0;
}

void main() {
    vec2 p = qt_TexCoord0 * dims + shift;
    vec2 c = floor(p / cell);
    float k;
    float dim;
    float v = field(c, k, dim);
    vec2 inner = fract(p / cell);
    float pip = step(inner.x, 0.67) * step(inner.y, 0.67);
    float on = step(bayer8(c) + 1.0 / 128.0, v) * pip;
    if (on > 0.0) {
        float near = 0.0;
        for (int a = -2; a <= 2; a++)
            for (int b = -2; b <= 2; b++)
                if ((a != 0 || b != 0) && lit(c + vec2(float(a), float(b))))
                    near += abs(float(a)) < 1.5 && abs(float(b)) < 1.5 ? 2.0 : 1.0;
        on *= step(5.0, near);
    }
    vec3 tone = mix(ink.rgb * 0.5, min(ink.rgb * 1.3, vec3(ink.a)), k) * mix(1.0, 0.6, dim);
    float x = (c.x + 0.5) * cell;
    float f = typed(x);
    float t = tip(x);
    float run = 0.5 + 0.5 * cos((x / (2.1 * soft) - time * 5.0) * TAU);
    vec4 lamp = mix(full * mix(1.0, 0.72, dim), hot, clamp(max(t, check * run), 0.0, 1.0));
    lamp = mix(lamp, wrong, bad);
    vec4 shade = mix(vec4(tone, ink.a), lamp, clamp(max(f, t), 0.0, 1.0));
    fragColor = mix(paper, shade, on) * qt_Opacity;
}
