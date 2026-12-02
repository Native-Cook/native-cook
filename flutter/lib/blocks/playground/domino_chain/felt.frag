#include <flutter/runtime_effect.glsl>

// The felt of Domino Chain, ported line for line from the Swift Metal shader.
uniform vec2 uSize;
uniform vec2 uLamp;
uniform float uReach;
uniform float uRail;

out vec4 fragColor;

float feltHash(vec2 p) {
    vec3 q = fract(vec3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float feltNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(feltHash(i), feltHash(i + vec2(1.0, 0.0)), f.x),
        mix(feltHash(i + vec2(0.0, 1.0)), feltHash(i + vec2(1.0, 1.0)), f.x),
        f.y
    );
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    vec2 d = (p - uLamp) / uReach * vec2(1.0, 1.45);
    float pool = exp(-dot(d, d) * 1.25);
    float tooth = feltHash(floor(p * 1.6)) - 0.5;
    float mottle = feltNoise(p * 0.045) - 0.5;
    float nap = feltNoise(vec2(p.x * 0.5, p.y * 0.12)) - 0.5;
    vec3 base = vec3(0.06, 0.25, 0.18);
    vec3 lit = vec3(0.13, 0.43, 0.31);
    vec3 c = mix(base * 0.55, lit, pool);
    c *= 1.0 + tooth * 0.12 + mottle * 0.16 + nap * 0.07;
    float far = clamp((p.y - uRail) / (uSize.y * 0.35), 0.0, 1.0);
    c *= 0.62 + 0.38 * far;
    fragColor = vec4(c, 1.0);
}
