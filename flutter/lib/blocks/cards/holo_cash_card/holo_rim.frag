#include <flutter/runtime_effect.glsl>

// The rainbow hairline around the card. Local card points.
uniform vec2 uSize;
uniform vec2 uTilt;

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
  vec2 uv = FlutterFragCoord().xy / uSize;
  float h = fract(uv.x * 0.7 - uv.y * 0.4 + uTilt.y * 1.2 + uTilt.x);
  vec3 c = 0.5 + 0.5 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67)));
  fragColor = vec4(p3ToSrgb(mix(c, vec3(1.0), 0.45)), 1.0);
}
