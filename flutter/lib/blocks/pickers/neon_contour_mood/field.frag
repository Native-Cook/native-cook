#include <flutter/runtime_effect.glsl>

// The neon contour field of neon-contour-mood (NeonContourMood.metal, Field.render). Uniforms are
// packed into one vec4 array (Metal allows 31 buffers): see NeonContourMoodShaders.setField.
uniform vec4 U[35];

out vec4 fragColor;

vec3 linearize(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }
vec3 encodeSrgb(vec3 c) {
  c = max(c, vec3(0.0));
  return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

float distanceAt(vec2 p, vec4 a, vec4 b) {
  vec2 q0 = abs(p);
  vec2 pp = vec2(q0.x + b.y * exp(-q0.y * q0.y / (b.z * b.z)), q0.y + a.w * exp(-q0.x * q0.x / (b.x * b.x)));
  vec2 q = pp - a.xy + vec2(a.z);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - a.z;
}

vec3 ring(vec2 p, float d0, float fk, vec4 A, vec4 B, vec3 tint, vec3 lowerTint, float off, float strength,
          float vr, float weight, float softness, float whiteMix) {
  vec2 lean = U[3].xy;
  float breath = U[1].z, radiate = U[1].w, wake = U[1].y, spacing = U[2].z, rings = U[2].w, pulse = U[2].y;
  vec2 pk = p - lean * (1.0 - fk / 7.0);
  float ny = max(0.0, A.w) / 49.46817;
  float nx = max(0.0, B.y) / 49.46817;
  float hw = 60.0 + off * 0.08;
  float hw2 = hw * hw;
  float hollow = ny * off * 0.5 * exp(-(pk.x * pk.x) / hw2) * smoothstep(20.0, 95.0, abs(pk.y)) +
      nx * off * 0.5 * exp(-(pk.y * pk.y) / hw2) * smoothstep(20.0, 95.0, abs(pk.x));
  float vs = 1.0 + ny * off * vr / (107.983216 + off);
  float hs = 1.0 + nx * off * vr / (132.134746 + off);
  float dk = distanceAt(vec2(pk.x / hs, pk.y / vs), A, B) - breath;
  float travel = radiate * fk / 6.0;
  float d = dk + hollow - off * (spacing / 26.0) * (1.0 + 0.10 * wake) - travel;
  float zone = smoothstep(-9.0, 6.0, d0);
  float line = exp(-d * d / 0.52) * strength;
  float halo = exp(-abs(d) / 9.0) * strength;
  float band = exp(-d * d / softness);
  float lower = smoothstep(-10.0, 150.0, p.y);
  vec3 light = mix(tint, lowerTint, lower * 0.85);
  float enabled = 1.0 - step(rings, fk);
  vec3 lineTint = mix(light, vec3(1.0), whiteMix);
  float pq = (pulse - 0.026 * fk - 0.06) / 0.045;
  float boost = 1.0 + (pulse < 0.0 ? 0.0 : 1.4 * exp(-(pq * pq)));
  return (light * (halo * 0.32 + band * weight * (1.0 + lower * 0.3)) + lineTint * line * (0.8 + lower * 0.3) / 0.3) *
      enabled * zone * (1.0 + 0.20 * wake) * boost;
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 center = U[0].xy;
  float scale = U[0].z, cutoff = U[0].w, fade = U[1].x;
  vec3 ground = U[33].rgb, coreCol = U[34].rgb, coreTint = U[32].rgb;
  vec2 p = (xy - center) / max(scale, 0.01);
  float below = step(cutoff, xy.y);
  vec2 p0 = p - U[3].xy;
  float d0 = distanceAt(p0, U[4], U[11]) - U[1].z;
  float core = 1.0 - smoothstep(-8.0, 2.0, d0);
  vec3 col = mix(ground, coreCol, core);
  vec3 energy = vec3(0.0);
  energy += ring(p, d0, 0.0, U[4], U[11], U[18].rgb, U[25].rgb, 0.0, 0.12, 1.0, 0.714657, 420.0, 0.035);
  energy += ring(p, d0, 1.0, U[5], U[12], U[19].rgb, U[26].rgb, 8.0, 0.06, 1.0, 0.714657, 420.0, 0.035);
  energy += ring(p, d0, 2.0, U[6], U[13], U[20].rgb, U[27].rgb, 12.864303, 1.0, 1.0, 3.058259, 145.0, 0.12);
  energy += ring(p, d0, 3.0, U[7], U[14], U[21].rgb, U[28].rgb, 32.0, 0.05, 0.45, 0.714657, 420.0, 0.035);
  energy += ring(p, d0, 4.0, U[8], U[15], U[22].rgb, U[29].rgb, 49.385498, 0.75, 0.3, 1.197484, 420.0, 0.06);
  energy += ring(p, d0, 5.0, U[9], U[16], U[23].rgb, U[30].rgb, 86.0, 0.02, 0.1, 0.714657, 420.0, 0.035);
  energy += ring(p, d0, 6.0, U[10], U[17], U[24].rgb, U[31].rgb, 110.118761, 0.55, 0.07, 0.223609, 1000.0, 0.035);
  energy += coreTint * exp(-d0 * d0 / 40.0) * 0.9;
  float notchPhase = (abs(p0.y) - 118.436709) / 41.771969;
  float notchWarm = exp(-(p0.x * p0.x) / 4514.829637320324) * exp(-(notchPhase * notchPhase)) *
      (1.0 - smoothstep(180.0, 220.0, abs(p0.y)));
  energy += coreTint * notchWarm * 2.0 * (max(0.0, U[4].w) / 49.46817) * U[2].x * smoothstep(-9.0, 6.0, d0);
  float quiet = 1.0 - smoothstep(cutoff - fade, cutoff, xy.y);
  vec3 lin = linearize(col) + energy * quiet * 0.3;
  vec3 shoulder = lin / (1.0 + lin * 0.38);
  col = encodeSrgb(shoulder);
  float grain = fract(sin(dot(floor(xy * 3.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  col += grain / 510.0;
  col = clamp(col, 0.0, 1.0);
  fragColor = vec4(mix(col, ground, below), 1.0);
}
