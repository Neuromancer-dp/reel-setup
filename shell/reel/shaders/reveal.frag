#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float aspect;
    vec2 origin;
    vec4 glow;
};
layout(binding = 1) uniform sampler2D before;
layout(binding = 2) uniform sampler2D after;
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 d = (uv - origin) * vec2(aspect, 1.0);
    float ang = atan(d.y, d.x);
    float wob = 0.018 * sin(ang * 5.0 + progress * 7.0) + 0.011 * sin(ang * 9.0 - progress * 5.0);
    float r = progress * (length(vec2(aspect, 1.0)) + 0.12);
    float dist = length(d) + wob * smoothstep(0.0, 0.2, r);
    float inside = 1.0 - smoothstep(r - 0.004, r + 0.004, dist);
    float rim = exp(-abs(dist - r) * 38.0) * (1.0 - progress);
    vec2 bend = normalize(d + 1e-5) * rim * 0.02;
    vec4 c = mix(texture(before, uv), texture(after, uv - bend), inside);
    fragColor = vec4(c.rgb + glow.rgb * rim * 0.55, 1.0) * qt_Opacity;
}
