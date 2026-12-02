#include <flutter/runtime_effect.glsl>

// Liquid Fill Word (LiquidFillWord.metal, liquidFillWordFill). The word, drawn white over a 20 %
// veil, comes in as uWord. Its edges are wobbled by sampling it a little off position, and each
// pixel inside is coloured by the liquid it sits in: lime at the bottom, green above it, salmon on
// top, each with a wavy surface, and green (with salmon cores) blobs swirling in the lime near its
// surface. Everything is in points; uPhase runs 0 to 2π once per loop.

uniform vec2 uSize;
uniform float uPhase;
uniform float uLime;
uniform float uGreen;
uniform float uSalmon;
uniform float uBlobs;
uniform float uSlosh;
uniform float uBottomY;
uniform float uTopY;
uniform sampler2D uWord;

out vec4 fragColor;

const vec3 limeColor = vec3(205.0, 217.0, 143.0) / 255.0;
const vec3 greenColor = vec3(29.0, 160.0, 127.0) / 255.0;
const vec3 salmonColor = vec3(232.0, 150.0, 122.0) / 255.0;
const vec3 ghostColor = vec3(134.0, 164.0, 149.0) / 255.0;

float sstep(float e0, float e1, float x) {
  float t = clamp((x - e0) / (e1 - e0), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

vec4 effect(vec2 p) {
  float ph = uPhase;
  vec2 w = vec2(
    sin(p.y * 0.31 + p.x * 0.07 + 2.0 * ph) + 0.25 * sin(p.y * 0.73 - p.x * 0.19 - 3.0 * ph),
    cos(p.x * 0.27 - p.y * 0.05 + 3.0 * ph) + 0.25 * cos(p.x * 0.61 + p.y * 0.23 + 2.0 * ph)
  );
  float a = texture(uWord, (p + w) / uSize).a;
  float edge = sstep(0.35, 0.65, a);
  if (edge <= 0.0) return vec4(0.0);

  float h = uBottomY - uTopY;
  float u = (uBottomY - p.y) / h;
  float aa = 0.9 / h;
  float amp = 0.025 + 0.045 * uSlosh;
  float wl = amp * (0.6 * sin(p.x * 0.045 + 2.0 * ph) + 0.4 * sin(p.x * 0.11 - 3.0 * ph + 1.3));
  float wg = amp * (0.6 * sin(p.x * 0.05 - 2.0 * ph + 2.1) + 0.4 * sin(p.x * 0.13 + 3.0 * ph + 0.4));
  float ws = amp * (0.6 * sin(p.x * 0.04 + 3.0 * ph + 4.0) + 0.4 * sin(p.x * 0.12 - 2.0 * ph + 2.6));
  float cl = 1.0 - sstep(uLime + wl - aa, uLime + wl + aa, u);
  float cg = 1.0 - sstep(uGreen + wg - aa, uGreen + wg + aa, u);
  float cs = 1.0 - sstep(uSalmon + ws - aa, uSalmon + ws + aa, u);

  vec3 col = ghostColor;
  col = mix(col, salmonColor, cs);
  col = mix(col, greenColor, cg);
  col = mix(col, limeColor, cl);

  float b = sin(p.x * 0.05 + 2.0 * ph) + sin(p.y * 0.07 - ph + p.x * 0.025) + sin((p.x - p.y) * 0.04 + 3.0 * ph);
  float near = sstep(uLime - 1.05, uLime - 0.45, u);
  float tg = 3.1 - 2.4 * uBlobs * near;
  col = mix(col, greenColor, sstep(tg - 0.04, tg + 0.04, b) * cl);
  float ts = 3.1 - 1.2 * uBlobs * near;
  col = mix(col, salmonColor, sstep(ts - 0.04, ts + 0.04, b) * cl);

  return vec4(col * edge, edge);
}

void main() {
  fragColor = effect(FlutterFragCoord().xy);
}
