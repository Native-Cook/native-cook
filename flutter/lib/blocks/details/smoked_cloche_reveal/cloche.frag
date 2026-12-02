#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The glass cloche over the dish (Kotlin's AGSL translation of the Metal clocheFs), drawn in points.
uniform vec4 uBowl; // centre x, y, the photo's half size, the cloche's radius
uniform float uLift;
uniform sampler2D uDish;

out vec4 fragColor;

const float TAU = 6.2831853;
float sq(float v) { return v * v; }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

vec4 dishAt(vec2 s) {
    vec2 uv = (s - uBowl.xy) / (2.0 * uBowl.z) + 0.5;
    float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
    vec4 seen = texture(uDish, clamp(uv, 0.0, 1.0)) * inside;
    // Flutter samples premultiplied colour; the Metal source reads the unpremultiplied PNG.
    if (seen.a > 0.0) seen.rgb /= seen.a;
    return seen;
}

vec3 studio(vec3 r) {
    vec3 c = mix(lin(vec3(0.55, 0.52, 0.5)), lin(vec3(0.95, 0.94, 0.93)), smoothstep(-0.4, 0.8, r.y));
    vec3 k = normalize(vec3(-0.5, 0.62, 0.6));
    vec3 u = normalize(cross(k, vec3(0.0, 0.0, 1.0)));
    vec3 w = cross(u, k);
    vec2 a = vec2(dot(r, u), dot(r, w)) / max(dot(r, k), 0.05);
    c += vec3(1.0, 0.99, 0.97) * 3.0 * (1.0 - smoothstep(0.16, 0.22, abs(a.x))) * (1.0 - smoothstep(0.3, 0.36, abs(a.y))) * step(0.0, dot(r, k)) * smoothstep(0.012, 0.03, abs(a.x));
    vec3 f = normalize(vec3(0.7, -0.35, 0.6));
    c += vec3(1.0, 0.92, 0.82) * 0.7 * smoothstep(0.9, 0.98, dot(r, f));
    return c;
}

vec3 encode(vec3 c) {
    return pow(clamp(c / (vec3(1.0) + max(c - vec3(0.85), vec3(0.0)) * 0.6), vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}

vec4 effect(vec2 s) {
    float lift = uLift;
    float fade = 1.0 - smoothstep(0.5, 0.98, lift);
    if (fade <= 0.0) return vec4(0.0);
    float scale = 1.0 + 0.35 * lift * lift;
    float R = uBowl.w * scale;
    vec2 c = uBowl.xy + vec2(0.0, -18.0 * lift);
    vec2 q = (s - c) / R;
    float r = length(q);
    if (r > 1.02) return vec4(0.0);
    float h = sqrt(max(1.0 - r * r, 0.0));
    vec3 n = normalize(vec3(q.x, -q.y, h + 0.0001));
    float mag = 1.0 - 0.08 * h - 0.06 * (1.0 - h);
    vec2 src = uBowl.xy + (s - uBowl.xy) * mag - q * 10.0 * sq(1.0 - h);
    float blur = 0.6 + 6.0 * lift;
    float rot = fract(sin(dot(s, vec2(12.9898, 78.233))) * 43758.5453) * TAU;
    vec4 seen = vec4(0.0);
    for (int k = 0; k < 8; k++) {
        float a = rot + float(k) * TAU / 8.0;
        float odd = mod(float(k), 2.0);
        seen += dishAt(src + vec2(cos(a), sin(a)) * blur * (0.5 + 0.5 * odd));
    }
    seen *= 0.125;
    vec4 table = vec4(lin(vec3(0.86, 0.83, 0.8)), 1.0);
    vec4 under = vec4(lin(seen.rgb), seen.a) * seen.a + table * (1.0 - seen.a);
    float fr = 0.04 + 0.96 * pow(1.0 - h, 5.0);
    vec3 refl = studio(reflect(vec3(0.0, 0.0, -1.0), n));
    vec3 col = under.rgb * (0.94 + 0.06 * h) * (1.0 - fr) + refl * fr;
    float rim = smoothstep(0.9, 0.97, r) * (1.0 - smoothstep(0.985, 1.02, r));
    col = mix(col, col * 0.82 + refl * 0.25, rim);
    col += vec3(1.0) * 0.35 * exp(-sq((r - 0.965) / 0.008));
    vec2 kq = (s - c) / (0.11 * R);
    float kr = length(kq);
    if (kr < 1.0) {
        float kh = sqrt(1.0 - kr * kr);
        vec3 kn = normalize(vec3(kq.x, -kq.y, kh));
        float kf = 0.04 + 0.96 * pow(1.0 - kh, 5.0);
        vec3 kref = studio(reflect(vec3(0.0, 0.0, -1.0), kn));
        vec3 kunder = dishAt(c + (s - c) * -0.6).rgb;
        col = mix(col, lin(kunder) * 0.85 * (1.0 - kf) + kref * kf + vec3(1.0) * pow(max(dot(reflect(-normalize(vec3(-0.5, 0.62, 0.6)), kn), vec3(0.0, 0.0, 1.0)), 0.0), 60.0), 1.0 - smoothstep(0.92, 1.0, kr));
    } else {
        col *= 1.0 - 0.18 * exp(-sq((kr - 1.0) / 0.5)) * smoothstep(-0.2, 0.6, dot(kq, vec2(0.6, 0.8)));
    }
    float a = (1.0 - smoothstep(0.995, 1.02, r)) * fade;
    return vec4(encode(col) * a, a);
}

void main() { fragColor = effect(FlutterFragCoord().xy); }
