#include <flutter/runtime_effect.glsl>

// Swift's chalkboardSearchChalk: off-white chalk whose coverage breaks up with two noises (one
// stretched along the stroke) and a fine grain. Board points (glyphs are painted at their board
// offsets, so FlutterFragCoord is the board's). Premultiplied output.
uniform float uSeed;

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

void main() {
  vec2 p = FlutterFragCoord().xy;
  float n1 = vnoise(p * vec2(0.5, 0.85) + uSeed);
  float n2 = vnoise(p * vec2(2.2, 0.6) + uSeed * 1.7);
  float g = hash21(floor(p * 2.0) + uSeed);
  float a = sstep(0.2, 0.66, n1 * 0.5 + n2 * 0.32 + g * 0.34);
  a = 0.3 + 0.7 * a;
  vec3 c = vec3(0.945, 0.94, 0.905);
  fragColor = vec4(c * a, a);
}
