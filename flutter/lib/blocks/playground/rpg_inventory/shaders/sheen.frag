#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec3 uSize; uniform float uTime; uniform vec2 uI; uniform vec4 uA;  uniform float uRadius; uniform vec4 uParams;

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
float d = roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float phase = fract(uTime / max(uParams.x, 0.5) + uParams.y);
float travel = phase * 1.9 - 0.45;
float sx = travel * (size.x + size.y) - size.y * 0.5;
float bx = (pos.x + (pos.y - size.y * 0.5) * 0.7 - sx) / max(size.x * 0.085, 6.0);
float band = exp(-bx * bx);
float core = exp(-bx * bx * 9.0);
float rim = ringLine(d + 1.0, 0.45, uSize.z) * (1.0 - smoothstep(0.0, size.y * 0.75, pos.y));
float glowRim = exp(-max(-d, 0.0) / 4.0) * (1.0 - smoothstep(0.0, size.y, pos.y)) * 0.25;
float a = clamp((band * 0.22 + core * 0.18) * (1.0 + uI.y * 2.0) + rim * 0.55 + glowRim, 0.0, 1.0) * inside * uI.x;
vec3 col = mix(uA.rgb, vec3(1.0), 0.6);
return vec4(col * a, a);

}
    

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
