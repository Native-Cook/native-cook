#include <flutter/runtime_effect.glsl>

// Lacquered wood: grain rings from value noise, darkening the tint. The Swift stitchable line for
// line; the piece's own frame (moved to uOrigin, turned by uAngle) stands in for its local matrix.

uniform vec2 uOrigin;
uniform float uAngle;
uniform vec3 uTint;
uniform float uSeed;
uniform float uGrain;

out vec4 fragColor;

float tsHash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float tsNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(tsHash(i), tsHash(i + vec2(1.0, 0.0)), u.x),
               mix(tsHash(i + vec2(0.0, 1.0)), tsHash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void main() {
    vec2 d = FlutterFragCoord().xy - uOrigin;
    float c = cos(uAngle);
    float s = sin(uAngle);
    vec2 p = vec2(d.x * c + d.y * s, -d.x * s + d.y * c);
    vec2 q = p * vec2(0.035, 0.008) + vec2(uSeed, uSeed * 0.37);
    float n = tsNoise(q * vec2(3.0, 0.6)) * 0.65 + tsNoise(q * vec2(9.0, 1.4)) * 0.35;
    float rings = fract(q.x * 2.6 + n * 1.9);
    float g = smoothstep(0.0, 0.75, rings) * (1.0 - smoothstep(0.75, 1.0, rings));
    float shade = mix(1.0, 0.9 + 0.14 * g + 0.08 * (n - 0.5), uGrain);
    fragColor = vec4(uTint * shade, 1.0);
}
