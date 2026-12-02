#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The drifting haze over the sky, in reference units (1206 across), from CityEventHeroMistAgsl.
uniform float drift;
uniform float amt;
uniform vec3 tint;

float sstep(float a, float b, float x) {
  float k = clamp((x - a) / (b - a), 0.0, 1.0);
  return k * k * (3.0 - 2.0 * k);
}
float h21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int k = 0; k < 4; k++) {
    v += a * vnoise(p);
    p = p * 2.03 + vec2(17.1, 9.2);
    a *= 0.5;
  }
  return v;
}

out vec4 fragColor;

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 p = vec2(xy.x + drift, xy.y) / vec2(560.0, 230.0);
  float n = fbm(p + vec2(0.0, drift * 0.0004));
  float m = sstep(0.46, 0.78, n);
  float sky = sstep(1180.0, 820.0, xy.y) * sstep(200.0, 460.0, xy.y);
  float a = amt * m * sky;
  fragColor = vec4(tint * a, a);
}
