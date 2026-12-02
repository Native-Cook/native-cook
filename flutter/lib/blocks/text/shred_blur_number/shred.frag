#include <flutter/runtime_effect.glsl>

// The Metal `shredBlurNumberShred` layer effect: the number image cut into 36 vertical strips, each
// sampling it through its own window (slid, narrowed or widened, stretched and shifted). Points.
uniform vec2 uSize;
uniform float uAmount;
uniform float uLead;
uniform float uFocusX;
uniform float uFocusMix;
uniform float uPhase;
uniform float uDrift;
uniform sampler2D uImage;

out vec4 fragColor;

float hash1(float n) {
    vec3 p3 = fract(vec3(n, n * 1.37, n * 0.73) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    float n = 36.0;
    float w = uSize.x / n;
    float i = floor(p.x / w);
    float f = p.x / w - i;
    float c = (i + 0.5) * w;
    float order = mix(i / (n - 1.0), 1.0 - i / (n - 1.0), uLead);
    order = mix(order, clamp(abs(c - uFocusX) / (uSize.x * 0.6), 0.0, 1.0), uFocusMix);
    float a = clamp(uAmount * 2.2 - 1.2 * order, 0.0, 1.0);
    a = a * a * (3.0 - 2.0 * a);

    float h1 = hash1(i + 1.0);
    float h2 = hash1(i + 31.0);
    float h3 = hash1(i + 71.0);
    float s1 = 0.5 + 0.5 * sin(i * 0.35 + uPhase + 1.0);
    float s2 = 0.5 + 0.5 * sin(i * 0.22 - 2.0 * uPhase + 2.0);
    float span = mix(1.0, 1.4 + 2.2 * s1 + 0.8 * h1, a);
    float cx = c + a * ((s2 - 0.5) * 2.0 * w + (h2 - 0.5) * 1.6 * w + uDrift * (0.5 + h3));
    float xs = cx + (f - 0.5) * w * span;
    float stretch = 1.0 + a * (0.3 + 1.6 * s2 + 0.6 * h2);
    float yoff = a * uSize.y * 0.10 * (sin(i * 0.4 + 2.0 * uPhase + 1.3) + 0.8 * (h1 - 0.5));
    float ys = uSize.y * 0.5 + (p.y - uSize.y * 0.5 - yoff) / stretch;
    // a == 0 samples the pixel itself (the clean number).
    vec2 q = mix(p, vec2(xs, ys), step(0.0000001, a));
    fragColor = texture(uImage, q / uSize);
}
