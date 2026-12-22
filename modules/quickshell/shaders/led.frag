#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float cell;
    float pip;
    float lift;
    float front;
    float heat;
    float sparks;
    float lanes;
    vec2 dims;
    vec2 shift;
    vec4 track;
    vec4 glow;
};

layout(binding = 1) uniform sampler2D strip;

float bayer2(vec2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(vec2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec4 at(float u, float row, float lane) {
    return texture(strip, vec2(u, (lane * 5.0 + row + 0.5) / (lanes * 5.0)));
}

void main() {
    vec2 p = qt_TexCoord0 * dims + shift;
    vec2 g = floor(p / cell);
    vec2 inner = fract(p / cell);
    float lamp = step(inner.x, pip) * step(inner.y, pip);
    float rows = floor((dims.y - lift) / cell);
    vec2 c = vec2(g.x, g.y - floor(lift / cell));
    float fx = front * dims.x;
    float dist = fx - (c.x + 0.5) * cell;
    float h = front >= 0.0 ? heat * exp(-abs(dist) / (cell * 5.0)) : 0.0;

    float edge = front >= 0.0 && abs(dist) < cell * 0.5 ? heat : 0.0;
    vec4 outc = vec4(0.0);
    if (c.y >= 0.0 && c.y < rows) {
        float u = (c.x + 0.5) * cell / dims.x;
        float whole = rows - 1.0 - c.y;
        float k = 0.0;
        float lo = 0.0;
        float hi = rows;
        bool found = false;
        for (int i = 0; i < 8; i++) {
            if (float(i) >= lanes)
                break;
            vec4 band = at(u, 4.0, float(i));
            float bl = floor(band.r * rows + 0.5);
            float bh = floor(band.g * rows + 0.5);
            if (band.a > 0.5 && whole >= bl && whole < bh) {
                k = float(i);
                lo = bl;
                hi = bh;
                found = true;
                break;
            }
        }
        vec4 col = at(u, 0.0, k);
        vec4 par = at(u, 1.0, k);
        vec4 lcol = at(u, 2.0, k);
        vec4 lpar = at(u, 3.0, k);
        float r = whole - lo;
        float tall = hi - lo;
        float cap = par.b > 0.0 ? max(ceil(par.b * tall - 0.01) - 1.0, 0.0) : -1.0;
        bool line = lpar.a > 0.5 && lpar.g > 0.5 && r == floor(lpar.r * (tall - 1.0) + 0.5);
        if (!found || par.a < 0.5 || (r > cap && !line)) {
            float a = max(track.a * (1.0 + 4.0 * h), edge * 0.9);
            outc = vec4(mix(track.rgb / max(track.a, 0.001), glow.rgb, max(h * 0.6, edge)), 1.0) * a * lamp;
        } else if (lpar.b > 0.05 && !line) {
            float du = cell / dims.x;
            float bl = u - du < 0.0 ? 0.0 : at(u - du, 3.0, k).b;
            float br = u + du > 1.0 ? 0.0 : at(u + du, 3.0, k).b;
            bool first = bl <= 0.05 || bl >= lpar.b;
            bool last = br <= 0.05 || br <= lpar.b;
            float step1 = !last ? br - lpar.b : (!first ? lpar.b - bl : 0.9);
            float span = 0.9 / max(step1, 0.001);
            float local = (lpar.b - 0.1) / 0.9;
            float top = max(cap, 0.0);
            bool rim = r < 0.5 || r >= top - 0.5 || first || last;
            float level;
            if (rim) {
                level = 0.85;
            } else {
                float seed = floor((u - local * span * du) * 997.0) * 0.37;
                float t = time * 0.2;
                vec2 q = vec2(local * span, r * 1.4) * 0.14 + seed;
                vec2 w = vec2(noise(q + vec2(t, -t * 0.6)), noise(q * 1.3 + vec2(-t * 0.8, t * 0.5) + 4.1));
                float f = clamp((noise(q * 1.2 + w * 2.0) - 0.25) / 0.5, 0.0, 1.0);
                float bands = f * 4.0 + par.r;
                float m = fract(bands);
                bool iso = min(m, 1.0 - m) < 0.16;
                level = iso ? 0.12 : (mod(floor(bands), 2.0) > 0.5 ? 0.95 : 0.65);
            }
            vec3 tone = mix(col.rgb, glow.rgb, max(h * 0.5, edge));
            float a = max(level * par.g, edge);
            outc = vec4(tone, 1.0) * a * mix(0.14, 1.0, lamp);
        } else {
            float dens = par.r;
            float gain = par.g;
            float level;
            if (line) {
                col = lcol;
                level = 0.9;
            } else if (r < 0.5 || r == cap) {
                level = par.b < 0.999 && r == cap ? 0.9 : 0.75;
            } else {
                vec2 q = vec2(c.x * 0.13, c.y * 0.22);
                float n = noise(q + vec2(time * 0.35, -time * 0.2)) * 0.65 + noise(q * 2.3 - vec2(time * 0.5, time * 0.15)) * 0.35;
                float v = n + (dens - 0.5) * 1.1 - 0.1 + h * 0.7;
                float b = bayer8(c) + 1.0 / 128.0;
                level = v > b + 0.38 ? 1.0 : (v > b ? 0.62 : 0.15);
            }
            float spark = step(0.996, hash(c + floor(time * 3.0)));
            vec3 tone = mix(col.rgb, glow.rgb, max(max(h * 0.75, spark * 0.9), edge));
            float a = max(max(level, spark) * gain, edge);
            outc = vec4(tone, 1.0) * a * mix(0.14, 1.0, lamp);
        }
    }

    if (sparks > 0.0 && front >= 0.0) {
        vec4 ahead = at(min(fx + cell, dims.x) / dims.x, 1.0, 0.0);
        vec3 hot = mix(at((ahead.a > 0.5 ? min(fx + cell, dims.x) : max(fx - cell, 0.0)) / dims.x, 0.0, 0.0).rgb, glow.rgb, 0.6);
        float top = floor(lift / cell);
        for (int i = 0; i < 32; i++) {
            float s = float(i);
            float life = 1.6 + 1.2 * hash(vec2(s, 3.0));
            float k = time / life + hash(vec2(s, 9.0));
            float gen = floor(k);
            float ph = fract(k);
            if (hash(vec2(s, gen)) > sparks)
                continue;
            float r1 = hash(vec2(gen, s + 7.0));
            float r2 = hash(vec2(s + 3.0, gen + 1.0));
            float r3 = hash(vec2(gen + 5.0, s));
            vec2 at = vec2(fx / cell + r1 * 4.0 - 0.5, top + r2 * rows * 0.5);
            at += vec2((r1 - 0.3) * 4.0 * ph + 0.6 * sin(ph * 6.0 + s), -ph * (rows * 0.6 + top) * (0.7 + 0.5 * r3));
            if (all(equal(floor(at), g))) {
                float a = 1.0 - ph * ph;
                outc = max(outc, vec4(hot, 1.0) * a * mix(0.2, 1.0, lamp));
            }
        }
    }

    fragColor = outc * qt_Opacity;
}
