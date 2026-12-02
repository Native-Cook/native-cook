#include <flutter/runtime_effect.glsl>

// The scraped line, a little uneven, and erased above a ragged front as the powder resettles.
// uInk is straight alpha; the result is premultiplied.
uniform float uSweep;
uniform vec4 uInk;

out vec4 fragColor;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float sstep(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float g = h(floor(p * 2.0));
  float n = h(floor(p * 0.25) + 3.0);
  float edge = uSweep + (n - 0.5) * 26.0 + (g - 0.5) * 8.0;
  float keep = sstep(edge - 2.0, edge + 2.0, p.y);
  float a = uInk.a * (0.82 + 0.18 * g) * keep;
  fragColor = vec4(uInk.rgb * a, a);
}
