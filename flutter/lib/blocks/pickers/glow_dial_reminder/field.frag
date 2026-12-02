#include <flutter/runtime_effect.glsl>

// Swift's glowDialReminderField colorEffect, in the card's own points.
uniform vec2 uCentre;
uniform float uRadius;
uniform float uShear;
uniform float uRing;
uniform float uOff;
uniform float uPlug;
uniform float uEmber;

out vec4 fragColor;

float gdrHash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float gdrNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(gdrHash(i), gdrHash(i + vec2(1.0, 0.0)), f.x),
             mix(gdrHash(i + vec2(0.0, 1.0)), gdrHash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec3 gdrMixRamp(float k) {
  vec3 a = vec3(0.275, 0.047, 0.196);
  vec3 b = vec3(0.541, 0.118, 0.310);
  vec3 c = vec3(0.757, 0.184, 0.431);
  vec3 d = vec3(0.831, 0.345, 0.620);
  vec3 e = vec3(0.800, 0.530, 0.706);
  vec3 surface = vec3(0.784, 0.631, 0.753);
  if (k < 0.28) return mix(a, b, smoothstep(0.0, 0.28, k));
  if (k < 0.45) return mix(b, c, smoothstep(0.28, 0.45, k));
  if (k < 0.62) return mix(c, d, smoothstep(0.45, 0.62, k));
  if (k < 0.82) return mix(d, e, smoothstep(0.62, 0.82, k));
  return mix(e, surface, smoothstep(0.82, 1.0, k));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 q = (p - uCentre) / vec2(170.0, 236.0) / max(uRadius, 0.001);
  float r0 = length(q);
  q *= mix(vec2(0.794, 0.87), vec2(1.0), smoothstep(0.25, 0.75, r0));
  float r = length(q);
  float angle = atan(q.y, q.x);
  float turn = uShear * 3.2 * exp(-r * 1.25);
  float n = (gdrNoise(q * 3.4 + vec2(8.1, 3.2)) - 0.5) * 0.075 + (gdrNoise(q * 7.1) - 0.5) * 0.035;
  float arms = 0.19 * abs(uShear) * sin(2.0 * (angle - turn) + r * 3.0) * smoothstep(0.12, 0.4, r);
  float field = r * (1.0 + n + 0.035 * sin(angle * 3.0) + arms);
  vec3 col = gdrMixRamp(field);
  float z = (field - 0.83) / 0.065;
  float settle = exp(-z * z) * uRing * 0.10;
  col = mix(col, vec3(0.831, 0.345, 0.620), settle);
  vec2 vein = p - vec2(306.0, 537.0);
  float veinLight = (1.0 - smoothstep(9.0, 30.0, abs(vein.x + vein.y * 0.31))) * smoothstep(0.0, 1.0, uPlug);
  col = mix(col, vec3(0.757, 0.184, 0.431), veinLight * 0.48);
  float emberLight = (1.0 - smoothstep(18.0, 58.0, length(p - vec2(306.0, 537.0)))) * uEmber;
  col = mix(col, vec3(0.88, 0.10, 0.43), emberLight * 0.72);
  col = mix(col, vec3(0.38, 0.18, 0.33), uOff * 0.14);
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
