#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float shift;
    float ratio;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 px = texture(source, qt_TexCoord0);
    vec3 c = px.a > 0.0 ? px.rgb / px.a : vec3(0.0);
    c = floor(c * 255.0 + 0.5) / 255.0;

    float v = max(max(c.r, c.g), c.b);
    float d = v - min(min(c.r, c.g), c.b);
    float h = 0.0;
    if (d > 0.0) {
        if (v == c.r)
            h = mod((c.g - c.b) / d, 6.0);
        else if (v == c.g)
            h = (c.b - c.r) / d + 2.0;
        else
            h = (c.r - c.g) / d + 4.0;
        h /= 6.0;
    }
    float s = v > 0.0 ? d / v : 0.0;

    h = mod(floor(h * 255.0) + shift, 256.0) / 255.0;
    float x = floor(s * 255.0) * ratio;
    float r = floor(x + 0.5);
    if (r - x == 0.5 && mod(r, 2.0) == 1.0)
        r -= 1.0;
    s = clamp(r, 0.0, 255.0) / 255.0;

    float i = floor(h * 6.0);
    float f = h * 6.0 - i;
    float p = v * (1.0 - s);
    float q = v * (1.0 - s * f);
    float t = v * (1.0 - s * (1.0 - f));
    int k = int(mod(i, 6.0));
    vec3 rgb = k == 0 ? vec3(v, t, p)
        : k == 1 ? vec3(q, v, p)
        : k == 2 ? vec3(p, v, t)
        : k == 3 ? vec3(p, q, v)
        : k == 4 ? vec3(t, p, v)
        : vec3(v, p, q);

    fragColor = vec4(rgb * px.a, px.a) * qt_Opacity;
}
