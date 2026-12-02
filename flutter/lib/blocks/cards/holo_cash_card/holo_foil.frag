#include <flutter/runtime_effect.glsl>

// The holographic foil of the word. Drawn under translate(14, baseline) and scale(sx, 1), so the
// local coordinates are the Swift shader's xy: unscaled glyph x, y from the baseline.
uniform vec2 uSize;
uniform vec2 uTilt;
uniform float uGlow;

out vec4 fragColor;

// Skia drew the reference into a Display P3 surface; the Swift build converts to sRGB.
vec3 p3ToSrgb(vec3 c) {
  vec3 lin = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
  vec3 rgb = vec3(dot(lin, vec3(1.2249402, -0.2249402, 0.0)),
                  dot(lin, vec3(-0.042057, 1.042057, 0.0)),
                  dot(lin, vec3(-0.0196376, -0.078636, 1.0982736)));
  rgb = max(rgb, 0.0);
  return mix(rgb * 12.92, 1.055 * pow(rgb, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), rgb));
}

vec3 hue(float h) {
  vec3 a = vec3(1.0, 0.70, 0.90), b = vec3(0.72, 0.66, 1.0), c = vec3(0.62, 0.92, 1.0);
  vec3 d = vec3(0.78, 1.0, 0.84), e = vec3(1.0, 0.95, 0.68);
  float x = fract(h) * 5.0;
  if (x < 1.0) return mix(a, b, x);
  if (x < 2.0) return mix(b, c, x - 1.0);
  if (x < 3.0) return mix(c, d, x - 2.0);
  if (x < 4.0) return mix(d, e, x - 3.0);
  return mix(e, a, x - 4.0);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float y = uv.y + uTilt.x * 0.9;
  float q = (y - 0.56) * 6.5;
  float chrome = 0.86 - 0.62 * exp(-q * q) + 0.14 * smoothstep(0.62, 0.95, y);
  vec3 foil = hue(uv.x * 0.9 + uv.y * 0.6 + uTilt.y * 1.4 + uTilt.x * 0.8);
  vec3 col = mix(vec3(chrome), foil * (0.55 + 0.5 * chrome), 0.62);
  float k = (uv.x + uv.y * 0.45 - 0.62 - uTilt.y * 1.6) * 9.0;
  col += exp(-k * k) * (0.5 + 0.2 * uGlow);
  col = mix(col, foil * 1.08, 0.28 * uGlow);
  fragColor = vec4(p3ToSrgb(min(col, 1.0)), 1.0);
}
