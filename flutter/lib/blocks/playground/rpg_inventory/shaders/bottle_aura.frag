#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec3 uSize;uniform vec4 uBody;uniform vec3 uFloor;uniform vec4 uI;uniform vec4 uTop;uniform vec4 uBase;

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

vec4 effect(vec2 fragCoord){

vec2 pos = fragCoord;
vec2 size = uSize.xy;
float t = uI.z;
float seed = uI.w;
float dEdge = min(min(pos.x, size.x - pos.x), min(pos.y, size.y - pos.y));
float edge = smoothstep(0.0, min(size.x, size.y) * 0.18, dEdge);
float breath = 0.9 + 0.1 * sin(t * 1.35 + seed * 6.2831853);

vec2 q = (pos - uBody.xy) / (uBody.zw * vec2(2.4, 2.1));
vec2 nuv = (pos - uBody.xy) / (uBody.z * 1.7) + vec2(seed * 5.0, t * 0.1);
float wisp = fbm(nuv * 1.3 + vec2(fbm(nuv * 0.8 - vec2(0.0, t * 0.07)), 0.0) * 1.2);
float wash = exp(-dot(q, q) * 2.1) * (0.7 + 0.55 * wisp) * breath;

vec2 b = (pos - uBody.xy) / (uBody.zw * 1.15);
float bloom = exp(-dot(b, b) * 1.7) * breath;

vec2 f = (pos - vec2(uFloor.x, uFloor.y + uFloor.z * 0.12)) / vec2(uFloor.z * 1.55, uFloor.z * 0.28);
float caustic = 0.7 + 0.6 * fbm(vec2(pos.x / 7.0 + t * 0.35, pos.y / 4.0 - t * 0.22) + seed * 3.0);
float pool = exp(-dot(f, f) * 1.9) * caustic;

vec2 sh = (pos - vec2(uFloor.x, uFloor.y - uFloor.z * 0.02)) / vec2(uFloor.z * 0.95, uFloor.z * 0.11);
float shadow = exp(-dot(sh, sh) * 2.2) * 0.42 * uI.y;

vec3 hot = mix(uTop.rgb, vec3(1.0), 0.2);
vec3 col = mix(uBase.rgb, hot, clamp(bloom * 1.1 + pool * 0.6, 0.0, 1.0));
float ga = clamp(wash * 0.56 * uI.x + bloom * 0.46 * uI.y + pool * 0.62 * uI.y, 0.0, 0.92) * edge;
float sa = shadow * edge * (1.0 - clamp(pool, 0.0, 1.0) * 0.6);
float a = ga + sa * (1.0 - ga);
float dither = (nhash(pos * 1.37 + vec2(fract(t * 7.0), 0.0)) - 0.5) / 255.0;
vec3 rgb = col * ga + vec3(dither) * step(0.004, ga);
return vec4(max(rgb, vec3(0.0)), a);

}
out vec4 fragColor;
void main(){fragColor=effect(FlutterFragCoord().xy);}
