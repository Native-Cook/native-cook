#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// A fine print grain over everything (TruchetWaveTiles.metal): specks a little lighter or darker
// than what lies beneath (white specks added, dark specks as clear-black coverage), premultiplied.
uniform float strength;

out vec4 fragColor;

float grainHash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float g = grainHash(floor(p * 1.5));
  float a = abs(g - 0.5) * strength;
  float v = g > 0.5 ? 1.0 : 0.0;
  fragColor = vec4(v * a, v * a, v * a, a);
}
