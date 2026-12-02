#include <flutter/runtime_effect.glsl>

// Swift's chalkboardSearchSlate: dark green slate with old eraser swirls, grain and a vignette.
uniform vec2 uOrigin;
uniform vec2 uRes;

out vec4 fragColor;

float sstep(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

float hash21(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 q) {
  vec2 i = floor(q);
  vec2 f = fract(q);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 q) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 3; i++) { s += a * vnoise(q); q = q * 2.03 + 7.1; a *= 0.5; }
  return s;
}

void main() {
  vec2 p = FlutterFragCoord().xy - uOrigin;
  vec2 uv = p / uRes;
  float w = fbm(p * 0.008);
  float arc = sin(length(p - uRes * vec2(0.3, 0.7)) * 0.045 + w * 5.0);
  float swirl = sstep(0.55, 1.0, arc) * sstep(0.35, 0.75, fbm(p * 0.004 + 3.0));
  float smudge = sstep(0.42, 0.85, w);
  vec3 base = vec3(0.118, 0.169, 0.145);
  vec3 lift = vec3(0.22, 0.27, 0.245);
  vec3 c = mix(base, lift, smudge * 0.32 + swirl * 0.22);
  c *= 1.0 + (hash21(floor(p * 1.5)) - 0.5) * 0.07;
  float v = sstep(1.0, 0.25, length((uv - 0.5) * vec2(1.1, 1.0)));
  c *= mix(0.62, 1.0, v);
  fragColor = vec4(c, 1.0);
}
