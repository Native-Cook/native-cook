#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 uPhoto_rect; uniform sampler2D uPhoto;
uniform vec4 uLensA;
uniform vec4 uLensB;
uniform vec4 uTint;
uniform vec4 uGlare;
uniform float uTime;

float sq(float v) { return v * v; }
vec3 lin(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
float ease(float x) {
    float c = clamp(x, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

vec3 keepOf(float i) {
    if (i < 0.5) return vec3(0.05, 0.07, 0.11);
    if (i < 1.5) return vec3(0.75, 0.32, 0.38);
    if (i < 2.5) return vec3(0.72, 0.42, 0.10);
    return vec3(0.12, 0.42, 0.40);
}

vec3 glowOf(float i) {
    if (i < 0.5) return vec3(0.25, 0.55, 0.60);
    if (i < 1.5) return vec3(1.00, 0.75, 0.80);
    if (i < 2.5) return vec3(1.00, 0.85, 0.50);
    return vec3(0.50, 0.95, 0.90);
}

vec3 photoAt(vec2 screen) {
    return lin(texture(uPhoto, (screen - uPhoto_rect.xy) / uPhoto_rect.zw).rgb);
}

vec2 pourMask(vec2 q, float which) {
    float k = uTint.z;
    if (k <= 0.0) return vec2(0.0);

    bool first = abs(which - uTint.w) < 0.5;
    float outer = which > 0.5 ? 1.0 : -1.0;
    vec2 start;
    float t0;
    if (first) {
        start = vec2(0.45 * outer, -0.55);
        t0 = 0.0;
    } else {
        start = vec2(-0.85 * outer, -0.20);
        t0 = 0.30;
    }
    float u = clamp((k - t0) / (1.0 - t0), 0.0, 1.0);
    vec2 p = q - start;
    float dd = length(p * vec2(1.0, 0.8)) - max(p.y, 0.0) * 0.45;
    float angle = atan(p.y, p.x);
    float wob = sin(angle * 5.0 + uTime * 4.0) * 0.05 +
        sin(angle * 9.0 - uTime * 6.0) * 0.025;
    float front = u * u * (3.0 - 2.0 * u) * 2.4;
    float mask = 1.0 - smoothstep(front - 0.08, front + 0.02, dd + wob);
    float edge = exp(-sq((dd + wob - front + 0.03) / 0.03)) *
        step(0.001, u) * (1.0 - step(0.999, u));
    return vec2(mask, edge);
}

vec4 lensPx(vec2 screen, vec2 centre, float radius, float which) {
    vec2 q = (screen - centre) / radius;
    float rr = length(q);
    if (rr > 1.0) return vec4(0.0);

    // A minus lens makes the face behind it a little smaller.
    vec3 behind = photoAt(centre + (screen - centre) * (0.93 - 0.04 * rr * rr));
    vec2 pm = pourMask(q, which);
    vec3 keep = mix(keepOf(uTint.x), keepOf(uTint.y), pm.x);
    vec3 glow = mix(glowOf(uTint.x), glowOf(uTint.y), pm.x);
    float gradient = mix(0.55, 1.15, ease(q.y * 0.6 + 0.55));
    vec3 colour = behind * keep * gradient;

    colour += lin(glow) * 0.16 * ease((q.y - 0.05) / 0.7) *
        (1.0 - smoothstep(0.75, 1.0, rr));

    // A curved studio-window highlight on the upper-left of the glass.
    float highlightDistance = length(q - vec2(-0.05, 0.05)) - 0.78;
    float window = exp(-sq(highlightDistance / 0.07)) *
        (1.0 - smoothstep(-0.65, -0.25, q.y)) *
        smoothstep(-0.95, -0.45, q.x) *
        (1.0 - smoothstep(-0.15, 0.30, q.x));
    colour += vec3(1.0) * window * 0.36;

    // The hand-driven glare is also part of the loop near its end.
    float glare = uGlare.x;
    vec2 glareDirection = normalize(vec2(1.0, -0.7));
    float glareDistance = dot(q, glareDirection) - glare * 0.9;
    colour += vec3(1.0, 0.98, 0.95) * 0.35 *
        exp(-sq(glareDistance / 0.12)) * (0.12 + 0.88 * abs(glare));

    // The wavering front catches light as it reaches the lens.
    colour += lin(glow) * 0.5 * pm.y;
    colour += vec3(0.90, 0.95, 1.0) * 0.08 * smoothstep(0.85, 1.0, rr);
    return vec4(colour, 1.0 - smoothstep(0.97, 1.0, rr));
}

vec3 encode(vec3 c) {
    vec3 mapped = c / (vec3(1.0) + max(c - vec3(0.85), vec3(0.0)) * 0.6);
    return pow(clamp(mapped, vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}

vec4 effect(vec2 screen) {
    vec4 pixel = lensPx(screen, uLensA.xy, uLensA.z, 0.0);
    if (pixel.w <= 0.0) pixel = lensPx(screen, uLensB.xy, uLensB.z, 1.0);
    if (pixel.w <= 0.0) return vec4(0.0);
    vec3 encoded = encode(pixel.xyz) * pixel.w;
    return vec4(vec3(encoded), float(pixel.w));
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
