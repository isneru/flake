#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float cell;
    vec2 dims;
    vec2 was;
    vec2 origin;
    vec4 c0;
    vec4 c1;
    vec4 c2;
    vec4 c3;
    vec4 c4;
    vec4 c5;
};

layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D old;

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

vec4 tone(float h) {
    float x = clamp(h, 0.0, 1.0) * 5.0;
    vec4 c = mix(c0, c1, clamp(x, 0.0, 1.0));
    c = mix(c, c2, clamp(x - 1.0, 0.0, 1.0));
    c = mix(c, c3, clamp(x - 2.0, 0.0, 1.0));
    c = mix(c, c4, clamp(x - 3.0, 0.0, 1.0));
    return mix(c, c5, clamp(x - 4.0, 0.0, 1.0));
}

vec4 tex(sampler2D s, vec2 p, vec2 size) {
    vec2 uv = p / max(size, vec2(1.0));
    if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0)
        return vec4(0.0);
    return texture(s, uv);
}

void main() {
    vec2 p = qt_TexCoord0 * dims;
    vec2 c = floor(p / cell);
    vec2 pc = (c + 0.5) * cell;
    vec2 o = origin * dims;
    float far = max(max(length(o), length(o - vec2(dims.x, 0.0))), max(length(o - vec2(0.0, dims.y)), length(o - dims)));
    far = max(far, 1.0);
    float near = length(max(max(-o, o - dims), vec2(0.0))) / far;
    float s = length(pc - o) / far;
    float band = 0.42;
    float front = mix(near + band * 0.15, 1.0 + band * 1.2, progress);
    float x = (front - s) / band;

    float v = smoothstep(-0.06, 0.04, x) * (1.0 - smoothstep(0.04, 0.8, x));
    vec2 inner = fract(p / cell);
    float pip = step(inner.x, 0.67) * step(inner.y, 0.67);
    float on = step(bayer8(c) + 1.0 / 128.0, v * 0.8) * pip;
    float tick = floor(progress * 30.0);
    vec2 sparse = mod(c, 3.0);
    float lead = smoothstep(-0.55, 0.0, x) * step(x, 0.0) * 0.55;
    float speck = step(sparse.x + sparse.y, 0.5) * step(hash(c + tick), lead);
    on = max(on, speck * pip);

    float live = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.85, 1.0, progress));
    float g = exp(-pow((x - 0.1) / 0.6, 2.0)) * live;
    float row = floor(p.y / (cell * 3.0));
    float jit = (hash(vec2(row, tick)) - 0.5) * 8.0 * g * step(0.6, hash(vec2(row + 7.0, tick)));
    vec2 dir = normalize(p - o + vec2(0.0, 0.001));
    vec2 q = p + vec2(jit, 0.0);
    float push = 7.0 * g;
    float k = 4.0 * g;
    bool fresh = x > 0.55;
    vec4 content = vec4(0.0);
    for (int i = 0; i < 4; i++) {
        float w = 1.0 - float(i) * 0.18;
        vec2 b = q - dir * push * float(i);
        vec4 r = fresh ? tex(source, b - dir * k, dims) : tex(old, b - dir * k, was);
        vec4 m = fresh ? tex(source, b, dims) : tex(old, b, was);
        vec4 u = fresh ? tex(source, b + dir * k, dims) : tex(old, b + dir * k, was);
        content = max(content, vec4(r.r, m.g, u.b, max(max(r.a, m.a), u.a)) * w);
    }
    content *= 1.0 - 0.7 * v;

    vec2 toward = normalize(dims * 0.5 - o);
    vec2 d = normalize(pc - o);
    float a = atan(toward.x * d.y - toward.y * d.x, dot(toward, d)) / 3.14159265 + 0.5;
    vec4 ink = tone(fract(clamp((a - 0.2) / 0.6, 0.0, 1.0) * 0.8 + 0.3 * x));
    ink = vec4(ink.rgb * mix(1.0, 0.45, smoothstep(0.1, 0.8, x)), 1.0);
    fragColor = mix(content, ink, on) * qt_Opacity;
}
