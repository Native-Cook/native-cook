#include <flutter/runtime_effect.glsl>

// Crinkles in the film: long, thin crease highlights from stretched value noise, pinned at
// `uOrigin`. White at alpha `ridge * uStrength`, premultiplied.
uniform float uStrength;
uniform vec2 uOrigin;

out vec4 fragColor;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
    mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

void main() {
  vec2 p = FlutterFragCoord().xy - uOrigin;
  vec2 q = vec2(p.x * 0.82 + p.y * 0.57, -p.x * 0.57 + p.y * 0.82);
  float n = noise(q * vec2(0.06, 0.008)) * 0.7 + noise(q * vec2(0.02, 0.03) + 7.0) * 0.3;
  float ridge = pow(max(1.0 - abs(n * 2.0 - 1.0), 0.0), 14.0);
  float a = ridge * uStrength;
  fragColor = vec4(a, a, a, a);
}
