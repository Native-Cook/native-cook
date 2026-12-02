#include <flutter/runtime_effect.glsl>

// Cotton drawing paper: warm white with a soft mottle and fine fibres. The Swift stitchable line for
// line; FlutterFragCoord() is the sheet's own (possibly torn-away) coordinates, as in SwiftUI.

out vec4 fragColor;

float sdHash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sdNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(sdHash(i), sdHash(i + vec2(1.0, 0.0)), u.x),
        mix(sdHash(i + vec2(0.0, 1.0)), sdHash(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    vec3 col = vec3(0.965, 0.95, 0.912);
    float m = sdNoise(p * 0.02) * 0.6 + sdNoise(p * 0.07 + 5.0) * 0.4;
    col *= 0.985 + 0.025 * m;
    float fibre = sdNoise(vec2(p.x * 0.9 + p.y * 0.3, p.y * 0.08 - p.x * 0.05));
    col -= 0.018 * smoothstep(0.72, 0.95, fibre);
    col += (sdHash(floor(p * 2.0)) - 0.5) * 0.012;
    fragColor = vec4(col, 1.0);
}
