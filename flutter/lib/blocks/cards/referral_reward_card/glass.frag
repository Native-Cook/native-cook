// The card's glass slab and the light under it (the Swift port's Metal fragment, unchanged maths).
#include <flutter/runtime_effect.glsl>

uniform vec2 uCard;
uniform float uLensY;
uniform vec3 uKey;
uniform vec3 uSecond;
uniform vec3 uDeep;
uniform float uPhase;
uniform float uLight;
uniform float uSwell;
uniform float uFlare;
uniform float uScale;
uniform vec4 uPill;
uniform vec3 uPillLook;
uniform float uOpaque;

out vec4 fragColor;

const vec2 origin = vec2(96.0);
const float radius = 32.0;
const float bleed = 96.0;

float sm(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

float box(vec2 p, vec2 size, float r) {
  vec2 q = abs(p) - size + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec2 normalOf(vec2 p, vec2 size, float r) {
  vec2 q = abs(p) - size + r;
  vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
  if (q.x > 0.0 && q.y > 0.0) return s * normalize(q);
  return q.x > q.y ? vec2(s.x, 0.0) : vec2(0.0, s.y);
}

float lamp(vec2 p, vec2 c, vec2 reach) {
  vec2 d = (p - c) / reach;
  return exp(-dot(d, d));
}

vec3 vivid(vec3 c, float by) {
  float l = dot(c, vec3(0.299, 0.587, 0.114));
  return clamp(l + (c - l) * by, 0.0, 1.0);
}

vec3 field(vec2 p) {
  float a = 6.2831853 * uPhase;
  float w = uCard.x;
  float grow = 0.72 + 0.28 * uLight;
  vec2 lens = vec2(uCard.x * 0.5, uLensY);
  vec2 c1 = lens + vec2(16.0 * cos(a), 9.0 * sin(a));
  vec2 c2 = vec2(0.08 * w, uCard.y + 4.0) + vec2(22.0 * sin(a + 1.0), 14.0 * cos(a + 1.0));
  vec2 c3 = vec2(0.95 * w, -6.0) + vec2(18.0 * cos(a + 2.4), 13.0 * sin(2.0 * a + 0.6));
  float l1 = (0.70 + 0.13 * uSwell + 0.10 * uFlare) * lamp(p, c1, vec2(0.40, 0.24) * w * grow * (1.0 + 0.14 * uSwell));
  float l2 = (0.86 + 0.14 * uFlare) * lamp(p, c2, vec2(0.33, 0.30) * w * grow);
  float l3 = (0.80 + 0.14 * uFlare) * lamp(p, c3, vec2(0.31, 0.28) * w * grow);
  vec3 c = 1.0 - (1.0 - vivid(uKey, 1.6) * l1) * (1.0 - uSecond * l2) * (1.0 - uDeep * l3);
  return c * uLight;
}

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

vec3 spill(vec2 p, float d) {
  vec2 mid = uCard * 0.5;
  float away = max(d, 0.0);
  vec3 page = field(p) * 0.58 * exp(-away * away / 5400.0) * sm(bleed, bleed * 0.55, away);
  float under = box(p - mid - vec2(0.0, 12.0), mid - 4.0, radius);
  return page * (1.0 - 0.34 * sm(30.0, -8.0, under));
}

vec3 through(vec2 p, vec2 n, float shift) {
  if (shift < 0.125) return field(p - n * shift);
  return vec3(field(p - n * shift * 1.2).r, field(p - n * shift).g, field(p - n * shift * 0.8).b);
}

float ripples(vec2 p, float a) {
  vec2 q = p / 30.0;
  float w = sin(1.3 * q.x + 1.6 * sin(0.9 * q.y + a))
    + sin(1.1 * q.y - 1.4 * sin(0.7 * q.x - a) + 2.0)
    + sin(0.8 * (q.x + q.y) + 1.2 * sin(0.6 * (q.x - q.y) + a) + 4.0);
  w /= 3.0;
  float veins = sm(0.6, 1.0, 1.0 - abs(w));
  return 0.07 * w + 0.08 * veins * veins;
}

float bezel(float depth, float width) {
  float k = 1.0 - clamp(depth / width, 0.0, 1.0);
  return 1.0 - sqrt(max(1.0 - k * k, 0.0));
}

float coverage(float d) { return clamp(0.5 - d * uScale, 0.0, 1.0); }

float edgeOf(float d, float width) { return (coverage(d) - coverage(d + width)) / max(coverage(d), 0.0001); }

float catches(vec2 n, vec2 from) {
  float f = dot(n, from);
  return 0.10 + 0.64 * pow(max(f, 0.0), 2.0) + 0.26 * pow(max(-f, 0.0), 3.0);
}

vec4 shade(vec2 xy) {
  vec2 p = xy - origin;
  vec2 mid = uCard * 0.5;
  vec2 rel = p - mid;
  float d = box(rel, mid, radius);
  float cover = coverage(d);
  float show = clamp(uPillLook.y, 0.0, 1.0);
  float press = clamp(uPillLook.z, 0.0, 1.0);
  float small = max(min(uPill.z, uPill.w), 0.0);
  float pr = clamp(uPillLook.x, 0.0, small);
  vec2 prel = p - uPill.xy;

  if (uOpaque > 0.5) {
    if (cover <= 0.0) return vec4(0.0);
    vec3 solid = vec3(12.0, 12.0, 13.0) / 255.0;
    solid = mix(solid, vec3(1.0), 0.12 * edgeOf(d, 1.0));
    if (show > 0.0 && small > 0.0) {
      float pd = box(prel, uPill.zw, pr);
      if (coverage(pd) > 0.0) {
        vec3 button = mix(vec3(28.0, 28.0, 30.0), vec3(38.0, 38.0, 40.0), press) / 255.0;
        button = mix(button, vec3(1.0), 0.10 * edgeOf(pd, 1.0 / uScale));
        solid = mix(solid, button, show * coverage(pd));
      }
    }
    return vec4(solid * cover, cover);
  }

  vec3 color = vec3(0.0);
  if (cover < 1.0) color = spill(p, d) * (1.0 - cover);
  if (cover > 0.0) {
    float a = 6.2831853 * uPhase;
    float turn = 0.16 * sin(a);
    vec2 from = vec2(-0.56 * cos(turn) + 0.83 * sin(turn), -0.56 * sin(turn) - 0.83 * cos(turn));
    float pd = show > 0.0 && small > 0.0 ? box(prel, uPill.zw, pr) : 1.0 / uScale;
    float pc = coverage(pd);
    vec3 glass = vec3(0.0);
    if (show * pc < 1.0) {
      float depth = max(-d, 0.0);
      vec2 n = normalOf(rel, mid, radius);
      float bend = 46.0 * bezel(depth, 26.0);
      glass = through(p, n, bend) * 0.94 * (1.0 + ripples(p - n * bend, a));
      float band = (depth - 1.8) / 0.95;
      glass *= 1.0 - 0.22 * exp(-band * band);
      float shine = catches(n, from) * (1.0 + 0.25 * uFlare);
      float corner = 2.0 * abs(n.x * n.y);
      float line = (0.44 + 0.42 * max(dot(n, from), 0.0)) * (1.0 - 0.16 * corner);
      glass += shine * (edgeOf(d, line) + 0.065 * exp(-depth / 3.8));
      vec2 reflection = (p - uCard * vec2(0.18, 0.10)) / (uCard * vec2(0.65, 0.38));
      glass += 0.012 * exp(-dot(reflection, reflection));
      if (show > 0.0 && small > 0.0) {
        float lift = 1.0 - press;
        float shadowReach = 3.0 + 6.0 * lift;
        float shadowOffset = 0.6 + 2.6 * lift;
        if (pd < shadowReach + shadowOffset) {
          float shadow = box(prel - vec2(0.0, shadowOffset), uPill.zw, pr);
          glass *= 1.0 - (0.18 + 0.10 * lift) * show * (1.0 - sm(-1.0, shadowReach, shadow));
        }
      }
    }
    if (show > 0.0 && pc > 0.0) {
      float pdepth = max(-pd, 0.0);
      float bw = max(min(11.0, min(pr * 0.8, small * 0.65)), 0.01);
      vec2 pn = normalOf(prel, uPill.zw, pr);
      float shift = 18.0 * (bw / 11.0) * (1.0 - 0.35 * press) * bezel(pdepth, bw);
      vec3 knob = through(p, pn, shift) * (0.92 - 0.04 * press) * (1.0 + ripples(p - pn * shift, a)) + 0.085 - 0.02 * press;
      float pband = (pdepth - 1.5) / 0.8;
      knob *= 1.0 - 0.22 * sm(6.0, 14.0, small) * exp(-pband * pband);
      float fade = 1.0 - sm(bw * 0.55, bw, pdepth);
      float glint = catches(pn, from) * (1.0 - 0.22 * press);
      float pline = (0.42 + 0.38 * max(dot(pn, from), 0.0)) * (1.0 - 0.12 * 2.0 * abs(pn.x * pn.y));
      knob += glint * (0.82 * edgeOf(pd, pline) + 0.09 * exp(-pdepth / 2.8) * fade);
      glass = mix(glass, knob, show * pc);
    }
    color += glass * cover;
  }

  float peak = max(color.r, max(color.g, color.b));
  float tooth = hash(floor(xy * uScale)) - 0.5;
  color = color * (1.0 + 0.07 * tooth * cover) + tooth * (3.0 / 255.0) * sm(0.0, 0.03, peak);
  color = clamp(color, 0.0, 1.0);
  return vec4(color, max(cover, max(color.r, max(color.g, color.b))));
}

void main() {
  fragColor = shade(FlutterFragCoord().xy);
}
