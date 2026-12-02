#include <flutter/runtime_effect.glsl>

// The slider's thumb of neon-contour-mood (NeonContourMood.metal, Thumb.render).
// T[0] = centre.xy, radius, press; T[1].rgb = hue; T[2].rgb = ground.
uniform vec4 T[3];

out vec4 fragColor;

void main() {
  vec2 p = (FlutterFragCoord().xy - T[0].xy) / T[0].z;
  float r = length(p);
  vec3 hue = T[1].rgb;
  vec3 col = T[2].rgb;
  col += hue * (exp(-dot(p, p) / 0.045) * 0.65 + exp(-r * r / 0.5) * 0.11);
  float rim = (r - 0.975) / 0.018;
  float edge = exp(-(rim * rim));
  col += mix(hue, vec3(0.65), 0.4) * edge * (0.25 + 0.10 * p.x + 0.15 * p.y + T[0].w * 0.3);
  float a = 1.0 - smoothstep(0.98, 1.02, r);
  fragColor = vec4(clamp(col, 0.0, 1.0) * a, a);
}
