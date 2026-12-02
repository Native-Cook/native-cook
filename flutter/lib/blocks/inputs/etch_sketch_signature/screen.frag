#include <flutter/runtime_effect.glsl>

// Aluminium powder on glass: a cool brushed grey with a fine grain, flakes that glint as the toy
// tilts, a soft inner shadow under the bezel, and a brighter band where the powder resettles.
// Positions are points in the toy's own (unrotated) coordinates.
uniform vec4 uRect;
uniform float uTilt;
uniform float uSweep;
uniform float uBand;

out vec4 fragColor;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float sstep(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

float box(vec2 p, vec2 c, vec2 e, float r) {
  vec2 q = abs(p - c) - e + r;
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 uv = (p - uRect.xy) / uRect.zw;
  vec3 top = vec3(0.89, 0.9, 0.91);
  vec3 mid = vec3(0.78, 0.79, 0.81);
  vec3 bot = vec3(0.62, 0.635, 0.665);
  vec3 c = uv.y < 0.5 ? mix(top, mid, uv.y * 2.0) : mix(mid, bot, (uv.y - 0.5) * 2.0);
  c *= vec3(0.985, 0.995, 1.02);
  float sh = (uv.x * 0.8 + uv.y * 0.6 - 0.38 - uTilt * 4.0) / 0.13;
  c += 0.07 * exp(-sh * sh);
  float g = h(floor(p * 2.0));
  float g2 = h(floor(p * 0.6) + 7.0);
  c *= 0.92 + 0.08 * g + 0.05 * (g2 - 0.5);
  float flake = step(0.9, h(floor(p * 1.4) + 13.0));
  float ang = h(floor(p * 1.4) + 29.0) * 6.2831;
  float glint = max(0.0, cos(ang - uTilt * 45.0 - 0.8));
  float g4 = glint * glint * glint * glint;
  c += 0.32 * flake * (g4 * g4 * glint * glint);
  c += 0.045 * step(0.985, h(floor(p * 2.0) + 41.0));
  float d = box(p, uRect.xy + uRect.zw * 0.5, uRect.zw * 0.5, 14.0);
  c *= 1.0 - 0.4 * sstep(-18.0, 0.0, d);
  c *= 1.0 - 0.12 * sstep(0.06, 0.0, uv.y);
  float k = (p.y - uSweep) / 22.0;
  c += 0.05 * uBand * exp(-k * k) * (0.4 + g);
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
