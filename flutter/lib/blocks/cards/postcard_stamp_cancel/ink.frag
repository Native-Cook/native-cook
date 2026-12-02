#version 460 core
#include <flutter/runtime_effect.glsl>

// The cancellation's ink over the stamp's corner of the card (Swift's postcardStampCancelInk). The
// mask is the rubber face (white where it carries ink), baked at 3x into an image of the ink box.
// Where it touches, ink transfers by pressure: a seeded low-frequency noise field plus a tilt across
// the face; the paper's tooth leaves speckles, and ink pools at the edges of every stroke.

uniform vec2 uSize;
uniform float uPress;
uniform float uFade;
uniform vec2 uTilt;
uniform float uSeed;
uniform sampler2D uMask;

out vec4 fragColor;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 3; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(17.0, 9.0);
        a *= 0.5;
    }
    return v;
}

float maskAt(vec2 p) {
    vec2 uv = p / uSize;
    float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
    return texture(uMask, uv).a * inside;
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    float m = maskAt(p);
    float o = 1.6;
    float n = (maskAt(p + vec2(o, 0.0)) + maskAt(p - vec2(o, 0.0)) + maskAt(p + vec2(0.0, o)) +
               maskAt(p - vec2(0.0, o))) * 0.25;
    float edge = clamp((m - n) * 3.0, 0.0, 1.0);
    vec2 q = p / uSize - 0.5;
    float pr = 0.62 * fbm(p * 0.045 + uSeed) + 0.38 + dot(q, uTilt) * 0.55;
    float tooth = noise(p * 1.7 + uSeed * 3.0) * 0.5 + noise(p * 3.9 - uSeed) * 0.5;
    float threshold = 1.22 - uPress * 1.0;
    float cover = smoothstep(threshold - 0.14, threshold + 0.1, pr - (tooth - 0.5) * 0.32);
    cover *= 0.68 + 0.32 * smoothstep(0.16, 0.46, tooth);
    cover *= 0.72 + 0.28 * smoothstep(0.35, 0.95, pr);
    float a = m * cover * (0.8 + 0.2 * edge) * uFade * step(0.004, m);
    vec3 inkCol = mix(vec3(0.16, 0.22, 0.47), vec3(0.08, 0.11, 0.29), edge * 0.8 + (1.0 - cover) * 0.2);
    fragColor = vec4(inkCol * a, a);
}
