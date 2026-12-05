#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec3 uSize; uniform float uTime; uniform vec2 uI; uniform vec4 uA; uniform vec4 uB; uniform float uRadius; uniform vec4 uParams;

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
float fade = smoothstep(0.0, 30.0, -d);
vec2 uv = pos / 92.0 + vec2(uParams.y * 7.0, 0.0);
float t = uTime * 0.07;
vec2 w = vec2(fbm(uv + vec2(t, -t * 0.6)), fbm(uv * 1.3 + vec2(-t * 0.8, t * 0.5) + vec2(4.0, 1.3)));
float n = fbm(uv * 1.6 + w * 1.9 + vec2(t * 0.5, 0.0));
float mist = smoothstep(0.36, 0.86, n);
float streak = smoothstep(0.58, 0.95, fbm(vec2(uv.x * 0.5 - t * 1.4, uv.y * 3.2)));
vec3 col = mix(uA.rgb, uB.rgb, smoothstep(0.3, 0.85, w.x));
float a = clamp((mist * 0.8 + streak * 0.35) * fade * inside * uI.x * (1.0 + uI.y * 0.8), 0.0, 1.0);
return vec4(col * a, a);

}
    

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
