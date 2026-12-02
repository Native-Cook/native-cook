#include <flutter/runtime_effect.glsl>

// Grain on paper, mottling in clay (Swift's clayPressBlobGrain): per-half-point noise plus soft
// value noise, as light and dark specks whose strength is built into the colour. `uOrigin` pins
// the pattern, so the clay's grain rides with the body.
uniform vec4 uGrain; // strength, scale, mottle, unused
uniform vec2 uOrigin;

out vec4 fragColor;

float grainHash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grainNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(grainHash(i), grainHash(i + vec2(1.0, 0.0)), u.x),
    mix(grainHash(i + vec2(0.0, 1.0)), grainHash(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

void main() {
  vec2 p = FlutterFragCoord().xy - uOrigin;
  float v = (grainHash(floor(p * 2.0)) - 0.5) * 0.7 + (grainNoise(p / uGrain.y) - 0.5) * uGrain.z;
  float a = clamp(abs(v) * uGrain.x, 0.0, 1.0);
  float lit = step(0.0, v) * (1.0 - step(v, 0.0));
  fragColor = vec4(vec3(a * lit), a);
}
