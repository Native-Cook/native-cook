#include <flutter/runtime_effect.glsl>

// The page: black burning to orange at the bottom, with per-point film grain (trophyFanCaseBackground).
uniform vec2 uSize;

out vec4 fragColor;

float tfcHash(vec2 p) {
  return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Skia's iOS runtime shader writes into Display P3; the source reproduces that reading.
vec3 tfcP3ToSRGB(vec3 c) {
  vec3 lo = c / 12.92;
  vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
  vec3 lin = mix(lo, hi, step(vec3(0.04045), c));
  vec3 rgb = vec3(
    dot(lin, vec3(1.2249402, -0.2249402, 0.0)),
    dot(lin, vec3(-0.04205695, 1.04205695, 0.0)),
    dot(lin, vec3(-0.01963755, -0.07863605, 1.0982736)));
  rgb = max(rgb, 0.0);
  vec3 a = rgb * 12.92;
  vec3 b = 1.055 * pow(rgb, vec3(1.0 / 2.4)) - 0.055;
  return mix(a, b, step(vec3(0.0031308), rgb));
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 uv = xy / uSize;
  vec2 d = (uv - vec2(0.62, 1.08)) * vec2(1.1, 1.6);
  float l = length(d);
  float glow = exp(-(l * l) * 2.4);
  vec3 c = mix(vec3(0.0), vec3(0.22, 0.05, 0.01), smoothstep(0.3, 0.75, uv.y));
  c = mix(c, vec3(0.86, 0.33, 0.07), glow * 0.9);
  c += vec3(1.0, 0.75, 0.45) * pow(glow, 6.0) * 0.5;
  float g = tfcHash(floor(xy)) - 0.5;
  c += g * (0.025 + 0.05 * glow);
  fragColor = vec4(tfcP3ToSRGB(max(c, 0.0)), 1.0);
}
