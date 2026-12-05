#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 mask_rect; uniform sampler2D mask;
uniform float uTime; uniform vec4 uTop; uniform vec4 uBase; uniform vec4 uSurf; uniform float uFloor; uniform vec2 uEnergy; uniform float uGlow; uniform float uLens;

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
float t = uTime;
vec3 top = uTop.rgb;
vec3 base = uBase.rgb;
vec3 white = vec3(1.0, 1.0, 1.0);
float span = uSurf.w;
float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float m = pos.y - ys;
vec2 uv = (pos - vec2(uSurf.x, ys)) / span;

if (uLens > 0.5) {
  float k = clamp(-m / max(span * 0.09, 1.0), 0.0, 1.0);
  vec3 lc = mix(mix(top, white, 0.3), mix(top, white, 0.52), k);
  float rip = vnoise(vec2(pos.x / 16.0 - t * 0.9, k * 4.0 + t * 0.4));
  lc += white * smoothstep(0.62, 0.92, rip) * 0.16;
  vec2 sp = (pos - vec2(uSurf.x - span * 0.16, ys - span * 0.055)) / vec2(span * 0.17, span * 0.028);
  lc = mix(lc, white, exp(-dot(sp, sp)) * 0.75);
  float lift = 1.0 - smoothstep(0.0, 0.2, k);
  lc = mix(lc, mix(top, white, 0.7), lift * 0.5);
  return vec4(lc, 1.0);
}

float depth = clamp((pos.y - ys) / max(uFloor - uSurf.y, 40.0), 0.0, 1.2);
// Saturated through: light comes from the tint itself, white only at the very top.
vec3 col = mix(top, base * 0.7, smoothstep(0.02, 1.0, depth));
// A violet sheen under the surface, as candy-coloured liquids catch the sky.
col = mix(col, mix(top, vec3(0.7, 0.3, 1.0), 0.4), exp(-max(m, 0.0) / 34.0) * 0.32);

// Slow swirls, domain-warped so they fold into each other like syrup.
vec2 sw = uv * 2.3 + vec2(0.0, uEnergy.y * 7.0);
vec2 warp = vec2(fbm(sw + vec2(t * 0.11, -t * 0.08)), fbm(sw + vec2(5.2, 1.3) - vec2(t * 0.09, -t * 0.12)));
float swirl = fbm(sw * 1.25 + warp * 2.4 + vec2(uEnergy.x * 0.6, t * 0.16));
col = mix(col, mix(top, white, 0.12), smoothstep(0.48, 0.86, swirl) * 0.4);
col *= 0.86 + 0.24 * smoothstep(0.2, 0.75, swirl);

// Caustics: a bright net of light that wanders, strongest just under the surface.
// Soft, broad patches rather than thin veins: at bottle size veins read as cracks.
vec2 cuv = uv * 2.8 + warp * 1.2;
float c1 = abs(vnoise(cuv + vec2(t * 0.45, t * 0.2)) - vnoise(cuv * 1.6 - vec2(t * 0.3, -t * 0.38)));
float caust = pow(1.0 - clamp(c1 * 1.7, 0.0, 1.0), 4.0);
col += mix(top, white, 0.25) * caust * (1.0 - smoothstep(0.0, 0.8, depth)) * (0.2 + uEnergy.x * 0.4);

// The heart of the potion glows.
vec2 cc = (pos - vec2(uSurf.x - span * 0.05, mix(ys, uFloor, 0.55))) / (span * 0.42);
float core = exp(-dot(cc, cc) * 1.5);
col += mix(top, white, 0.15) * core * 0.22 * uGlow;

// Meniscus: a bright band under the surface line, a soft shadow just below it.
col = mix(col, mix(top, white, 0.4), exp(-m * m / 50.0) * 0.34);
col *= 1.0 - 0.18 * exp(-(m - 16.0) * (m - 16.0) / 90.0);

// Round body: darker toward the sides, a lit rim where the liquid meets the glass.
float side = abs(pos.x - uSurf.x) / (span * 0.5);
col *= 1.0 - 0.32 * smoothstep(0.45, 1.05, side);
float e = 9.0;
float inner = min(min(texture(mask, (pos - vec2(e, 0.0) - mask_rect.xy) / mask_rect.zw).a, texture(mask, (pos + vec2(e, 0.0) - mask_rect.xy) / mask_rect.zw).a),
                  min(texture(mask, (pos - vec2(0.0, e) - mask_rect.xy) / mask_rect.zw).a, texture(mask, (pos + vec2(0.0, e) - mask_rect.xy) / mask_rect.zw).a));
float wall = 1.0 - inner;
col += mix(top, white, 0.25) * wall * 0.2;
// Light pooled in the bottom, refracted by the base of the bottle.
float pool = exp(-pow(abs(pos.y - uFloor + 26.0) / 22.0, 2.0)) * (1.0 - smoothstep(0.2, 0.8, side));
col += mix(top, white, 0.15) * pool * 0.26;
return vec4(col, 1.0);

}
    

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
