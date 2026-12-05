#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec3 uSize; uniform float uTime; uniform vec2 uI; uniform vec4 uA; uniform vec4 uB;  

float roundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r, r);
  return length(max(q, vec2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
float ringLine(float d, float w, float px) {
  return 1.0 - smoothstep(w, w + px * 1.5, abs(d));
}
float wrapAngle(float a) {
  return mod(a + 3.14159265, 6.2831853) - 3.14159265;
}

float nhash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + vec2(1.0, 0.0));
  float c = nhash(i + vec2(0.0, 1.0));
  float d = nhash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

vec4 effect(vec2 fragCoord) {

vec2 pos = fragCoord;
vec2 size = uSize.xy;
float R = min(size.x, size.y) * 0.5;
vec2 q = (pos - size * 0.5) / R;
float r = length(q);
float ang = atan(q.y, q.x);
float px = uSize.z / R;
float t = uTime;
float swell = 1.0 + uI.y * 0.04;
r /= swell;

float lines = 0.0;
lines += ringLine(r - 0.95, 0.006, px);
lines += ringLine(r - 0.875, 0.004, px) * 0.8;
lines += ringLine(r - 0.64, 0.005, px);
lines += ringLine(r - 0.56, 0.003, px) * 0.7;
lines += ringLine(r - 0.2, 0.004, px) * 0.8;

// Ticks between the outer rings, turning clockwise.
float a1 = (ang + t * 0.12) / 6.2831853 * 90.0;
float tick = 1.0 - smoothstep(0.12, 0.12 + px * 30.0, abs(fract(a1) - 0.5));
float tickBand = step(0.885, r) * step(r, 0.94);
float major = step(0.5, fract(a1 / 5.0 + 0.1)) ;
lines += tick * tickBand * mix(0.45, 0.9, major);

// Runes: dashes of random length in the middle band, turning the other way.
float a2 = (ang - t * 0.07) / 6.2831853 * 28.0;
float cell = floor(a2);
float f = fract(a2);
float h1 = nhash(vec2(cell, 3.1));
float h2 = nhash(vec2(cell, 7.7));
float rr = (r - 0.66) / 0.19;
float glyphA = step(0.12, f) * step(f, 0.88) * (1.0 - smoothstep(0.06, 0.06 + px * 6.0, abs(rr - 0.3 - h1 * 0.4)));
float glyphB = (1.0 - smoothstep(0.04, 0.04 + px * 30.0, abs(f - 0.2 - h2 * 0.6))) * step(0.15, rr) * step(rr, 0.85);
float glyphs = clamp(glyphA * step(0.3, h2) + glyphB * step(0.45, h1), 0.0, 1.0) * step(0.0, rr) * step(rr, 1.0);
lines += glyphs * 0.75;

// Hexagram: two triangles inscribed in the inner ring, turning slowly.
float rot = t * 0.05;
float hex = 0.0;
for (int k = 0; k < 6; k++) {
  float th = rot + float(k) * 1.0471976;
  float dl = dot(q / swell, vec2(cos(th), sin(th))) - 0.32;
  hex += ringLine(dl, 0.0035, px);
}
lines += hex * step(r, 0.64) * 0.85;

// A comet of light circling the rim, and a slow pulse travelling outward.
float da = wrapAngle(ang - t * 0.9);
float comet = exp(-da * da / 0.18) * exp(-(r - 0.915) * (r - 0.915) / 0.0012);
float trail = exp(-max(-da, 0.0) * 2.2) * step(da, 0.0) * exp(-(r - 0.915) * (r - 0.915) / 0.0006) * 0.4;
float wave = fract(t * 0.18);
float pulse = exp(-(r - wave) * (r - wave) / 0.004) * (1.0 - wave) * 0.35;

float breath = 0.75 + 0.25 * sin(t * 1.3);
float glow = exp(-abs(r - 0.64) / 0.05) * 0.18 + exp(-abs(r - 0.95) / 0.04) * 0.14;
float energy = clamp(lines, 0.0, 1.0) * breath * (1.0 + uI.y) + (comet + trail) * 0.9 + pulse + glow * breath;
energy *= 1.0 - smoothstep(0.97, 1.0, r);
float a = clamp(energy * uI.x, 0.0, 1.0);
vec3 col = mix(uA.rgb, uB.rgb, smoothstep(0.2, 0.95, r));
col = mix(col, vec3(1.0), clamp(comet * 0.7 + lines * 0.25, 0.0, 1.0));
return vec4(col * a, a);

}
    

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
