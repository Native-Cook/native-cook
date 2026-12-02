#include <flutter/runtime_effect.glsl>

// The lava behind the Oracle Glass Grid (OracleGlassGrid.metal): soft green blobs drifting through purple
// with maroon rims, and teal pools at the edges. Each blob circles its own centre k = ±1 or 2 times per
// loop (uPhase = 2π · t / loop), so the field loops exactly. Coordinates are points.

uniform vec2 uSize;
uniform float uPhase;

out vec4 fragColor;

float oggHash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float oggSmooth(float a, float b, float x) {
    float t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

float oggBlob(vec2 p, float bx, float by, float r, float ry, float k, float ph, float s, float a) {
    vec2 c = vec2(bx + r * cos(k * a + ph), by + r * ry * sin(k * a + ph));
    vec2 d = p - c;
    return exp(-dot(d, d) / (s * s));
}

void main() {
    vec2 position = FlutterFragCoord().xy;
    vec2 size = uSize;
    float a = uPhase;
    vec2 u = (position - 0.5 * size) / size.y * 2.0;
    vec2 p = u + 0.10 * vec2(sin(u.y * 3.1 + a + 0.4), cos(u.x * 2.7 - a + 1.1));

    float f = oggBlob(p, -0.30, -0.62, 0.22, 0.8, 1.0, 0.0, 0.30, a)
            + oggBlob(p, 0.28, -0.10, 0.20, 0.8, -1.0, 1.7, 0.34, a)
            + oggBlob(p, -0.20, 0.42, 0.24, 0.8, 1.0, 3.1, 0.32, a)
            + oggBlob(p, 0.30, 0.78, 0.20, 0.8, 2.0, 4.4, 0.26, a)
            + oggBlob(p, 0.05, 0.05, 0.30, 0.8, -1.0, 5.5, 0.22, a);
    float g = oggBlob(p, -0.55, -0.95, 0.18, 1.0, 1.0, 2.2, 0.36, a)
            + oggBlob(p, 0.62, 0.35, 0.22, 1.0, -1.0, 0.6, 0.32, a)
            + oggBlob(p, -0.58, 0.95, 0.15, 1.0, 1.0, 4.0, 0.30, a);

    vec3 purple = vec3(0.643, 0.400, 0.769);
    vec3 plum = vec3(0.550, 0.340, 0.660);
    vec3 maroon = vec3(0.430, 0.230, 0.270);
    vec3 green = vec3(0.114, 0.227, 0.169);
    vec3 teal = vec3(0.270, 0.640, 0.620);

    vec3 col = mix(purple, plum, oggSmooth(0.05, 0.45, f));
    col = mix(col, maroon, oggSmooth(0.22, 0.70, f));
    col = mix(col, green, oggSmooth(0.45, 1.15, f));
    col = mix(col, teal, oggSmooth(0.15, 0.85, g) * (1.0 - oggSmooth(0.25, 0.75, f)) * 0.9);

    vec2 v = (position / size - 0.5) * vec2(1.1, 0.9);
    col *= 1.0 - 0.35 * dot(v, v);
    col += (oggHash(floor(position)) - 0.5) * 0.03;
    fragColor = vec4(col, 1.0);
}
