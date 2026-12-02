#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The water under Floating Letters Stir: one pass over the screen (Swift's FloatingLettersStir.metal, via
// the Kotlin AGSL twin). A pale, shallow pool seen from above: a depth gradient, two layers of caustics and
// the rings a finger leaves, each a travelling wave packet (wavelength 34 pt, Gaussian width 30 pt, 150 pt/s).
// Time enters only as `phase` = 2*pi * ambient / LOOP with whole multipliers, so the water loops.

uniform vec2 size;
uniform vec2 focus;
uniform float phase;
uniform vec3 touch;
uniform float dpr;
uniform vec4 rip[8];

out vec4 fragColor;

const float TAU = 6.2831853;
const float SPEED = 150.0;
const float LIFE = 2.80;
const float WIDTH = 30.0;
const float KW = 0.18480;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// Height (x) and slope / wave number (yz) of every ring at p.
vec3 rings(vec2 p) {
  vec3 acc = vec3(0.0);
  for (int k = 0; k < 8; k++) {
    vec4 r = rip[k];
    if (r.w <= 0.0) continue;
    vec2 dv = p - r.xy;
    float d = max(length(dv), 0.001);
    float off = d - SPEED * r.z;
    float env = r.w * smoothstep(0.0, 0.15, r.z) * pow(1.0 - clamp(r.z / LIFE, 0.0, 1.0), 1.5);
    float g = exp(-(off * off) / (WIDTH * WIDTH));
    float sn = sin(off * KW);
    float cs = cos(off * KW);
    float dh = env * g * (cs - (2.0 * off / (WIDTH * WIDTH * KW)) * sn);
    acc += vec3(env * g * sn, dh * dv / d);
  }
  return acc;
}

// The caustic net: a few rounds of a domain warp, bright where the warped coordinates bunch up.
float caustic(vec2 uv, float turn) {
  vec2 p = mod(uv * TAU, TAU) - 250.0;
  vec2 i = p;
  float c = 1.0;
  const float inten = 0.005;
  for (int n = 0; n < 4; n++) {
    float m = n == 0 ? -2.0 : (n == 1 ? -1.0 : (n == 2 ? 1.0 : 2.0));
    float t = turn * m + float(n) * 1.7;
    i = p + vec2(cos(t - i.x) + sin(t + i.y), sin(t - i.y) + cos(t + i.x));
    vec2 q = vec2(p.x / (sin(i.x + t) / inten), p.y / (cos(i.y + t) / inten));
    c += 1.0 / max(length(q), 0.0001);
  }
  c /= 4.0;
  c = 1.17 - pow(max(c, 0.0), 1.4);
  return pow(abs(c), 8.0);
}

vec3 encode(vec3 l) {
  l = clamp(l, 0.0, 1.0);
  vec3 lo = l * 12.92;
  vec3 hi = 1.055 * pow(l, vec3(1.0 / 2.4)) - 0.055;
  return mix(lo, hi, step(vec3(0.0031308), l));
}

vec4 effect(vec2 p) {
  vec2 uv = p / size;

  // Depth: three stops down the screen, a lighter pool around the phrase, deeper corners.
  vec3 top = lin(vec3(0.914, 0.957, 0.945));
  vec3 mid = lin(vec3(0.772, 0.890, 0.882));
  vec3 low = lin(vec3(0.604, 0.800, 0.812));
  vec3 col = mix(top, mid, smoothstep(0.0, 0.55, uv.y));
  col = mix(col, low, smoothstep(0.45, 1.0, uv.y));
  vec2 fd = (p - focus) / size.x;
  col += lin(vec3(0.93, 0.98, 0.96)) * 0.10 * exp(-dot(fd, fd) * 3.2);
  vec2 vd = (uv - 0.5) * vec2(0.72, 1.0);
  col = mix(col, lin(vec3(0.42, 0.66, 0.70)), 0.36 * smoothstep(0.30, 0.95, dot(vd, vd) * 2.4));

  // Rings, and the dimple under the finger.
  vec3 rg = rings(p);
  vec2 td = p - touch.xy;
  float dimple = touch.z * exp(-dot(td, td) / (2.0 * 24.0 * 24.0));
  vec2 slope = rg.yz + td / 24.0 * dimple * 0.6;

  // Caustics on the floor, seen through the surface: the slope shifts where we look.
  vec2 fq = p + slope * 12.0;
  float aspect = 300.0;
  float c1 = caustic(fq / aspect + vec2(0.13, 0.31), phase);
  float c2 = caustic(fq / (aspect * 1.9) + vec2(0.57, 0.08), -phase);
  float depth = mix(0.75, 1.15, uv.y);
  col += lin(vec3(1.0, 1.0, 0.94)) * (c1 * 0.15 + c2 * 0.07) * depth;

  // Light from the top left catches the near side of every ring; the far side falls into shade.
  vec2 L = normalize(vec2(-0.55, -0.83));
  float facing = dot(slope, -L);
  col += vec3(1.0) * pow(max(facing, 0.0), 2.0) * 0.26;
  col *= 1.0 - 0.13 * max(-facing, 0.0);
  col *= 1.0 - 0.05 * dimple;
  col += vec3(1.0) * 0.035 * rg.x;

  vec3 rgb = encode(col);
  vec2 px = p * dpr;
  float n = ign(px) + ign(px + vec2(41.0, 17.0)) - 1.0;
  float g = h21(floor(px)) - 0.5;
  rgb += n / 255.0 + g * 0.018;
  return vec4(clamp(rgb, 0.0, 1.0), 1.0);
}

void main() { fragColor = effect(FlutterFragCoord().xy); }
