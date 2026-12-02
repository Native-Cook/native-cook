#include <flutter/runtime_effect.glsl>

// The ink pill's goo (LiquidSearchMorphGoo.metal): the pill and its two drops, drawn white, blurred
// by a Gaussian of 9 pt, then pushed through alpha * gain - cut in the ink colour. Swift blurs a
// rendered layer in two passes; here the pass across is exact (each row of the union of the three
// shapes is a set of intervals, blurred with erf) and the pass down sums 55 rows 1 pt apart, as the
// Metal kernel does. Coordinates are the block's points.
//
// U[0] = pill (left, top, right, bottom)
// U[1] = (drop x, drop y, drop radius, tail x)
// U[2] = (tail y, tail radius, gain, cut)
// U[3] = (ink r, g, b, opacity)
uniform vec4 U[4];

out vec4 fragColor;

const float SIGMA = 9.0;

float erfApprox(float x) {
  float a = abs(x);
  float t = 1.0 / (1.0 + 0.3275911 * a);
  float y = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-a * a);
  return x < 0.0 ? -y : y;
}

// The share of a Gaussian centred on x that falls inside [a, b]; k = 1 / (sigma * sqrt 2).
float span(vec2 s, float x, float k) {
  if (s.y <= s.x) return 0.0;
  return 0.5 * (erfApprox((s.y - x) * k) - erfApprox((s.x - x) * k));
}

// The row y of a fully round rounded rect, as an interval (empty when start > end).
vec2 capsuleRow(vec4 r, float y) {
  float w = r.z - r.x;
  float h = r.w - r.y;
  if (w <= 0.0 || h <= 0.0) return vec2(1e6, -1e6);
  float rad = 0.5 * min(w, h);
  float dy = max(0.0, max(r.y + rad - y, y - (r.w - rad)));
  if (dy >= rad) return vec2(1e6, -1e6);
  float hc = sqrt(rad * rad - dy * dy);
  return vec2(r.x + rad - hc, r.z - rad + hc);
}

vec2 circleRow(vec2 c, float rad, float y) {
  float dy = abs(y - c.y);
  if (dy >= rad) return vec2(1e6, -1e6);
  float hc = sqrt(rad * rad - dy * dy);
  return vec2(c.x - hc, c.x + hc);
}

// The blurred measure of the union of three intervals (sorted, merged, then each run once).
float unionSpan(vec2 a, vec2 b, vec2 c, float x, float k) {
  vec2 t;
  if (b.x < a.x) { t = a; a = b; b = t; }
  if (c.x < b.x) { t = b; b = c; c = t; }
  if (b.x < a.x) { t = a; a = b; b = t; }
  float total = 0.0;
  vec2 cur = a;
  if (b.x <= cur.y) {
    cur.y = max(cur.y, b.y);
  } else {
    total += span(cur, x, k);
    cur = b;
  }
  if (c.x <= cur.y) {
    cur.y = max(cur.y, c.y);
  } else {
    total += span(cur, x, k);
    cur = c;
  }
  return total + span(cur, x, k);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec4 pill = U[0];
  vec4 d = U[1];
  vec4 e = U[2];
  vec4 ink = U[3];
  float k = 0.70710678 / SIGMA;
  float sum = 0.0;
  float total = 0.0;
  for (int i = -27; i <= 27; i++) {
    float fi = float(i);
    float w = exp(-fi * fi / (2.0 * SIGMA * SIGMA));
    float y = p.y + fi;
    sum += w * unionSpan(capsuleRow(pill, y), circleRow(d.xy, d.z, y), circleRow(vec2(d.w, e.x), e.y, y), p.x, k);
    total += w;
  }
  float a = clamp((sum / total) * e.z - e.w, 0.0, 1.0) * ink.a;
  fragColor = vec4(ink.rgb * a, a);
}
