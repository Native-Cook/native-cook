#include <flutter/runtime_effect.glsl>

// The card's fine diagonal lines, lit by a band that follows the tilt. Local card points.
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

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 uv = xy / uSize;
  float d = xy.x * 0.82 + xy.y * 0.57;
  float line = smoothstep(0.55, 1.0, sin(d * 1.15));
  float h = fract(uv.x * 0.6 + uv.y * 0.3 + uTilt.y * 1.3 + uTilt.x * 0.9);
  vec3 c = 0.5 + 0.5 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67)));
  float k = (uv.x + uv.y * 0.45 - 0.62 - uTilt.y * 1.6) * 3.0;
  float band = exp(-k * k);
  float a = line * (0.05 + 0.22 * band) * (1.0 + 0.6 * uGlow);
  vec3 bg = vec3(0.0431373, 0.0431373, 0.0504);
  fragColor = vec4(p3ToSrgb(c * a + bg * (1.0 - a)), 1.0);
}
