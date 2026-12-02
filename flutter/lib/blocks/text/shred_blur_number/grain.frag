#include <flutter/runtime_effect.glsl>

// Film grain over the whole screen: cells of 1.25 pt, a new pattern `uFrame` by `uFrame`, white and
// black specks up to `uAmount` x 0.5 opacity. Premultiplied output.
uniform float uAmount;
uniform float uFrame;

out vec4 fragColor;

float hash2(vec2 c) {
    vec3 p3 = fract(vec3(c.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    float v = hash2(floor(p / 1.25) + vec2(uFrame * 17.0, uFrame * 31.0)) - 0.5;
    float a = uAmount * abs(v);
    float white = step(0.0, v) * (1.0 - step(v, 0.0));
    fragColor = vec4(vec3(a * white), a);
}
