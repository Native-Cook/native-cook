#version 460 core
#include <flutter/runtime_effect.glsl>

// Token Fusion Splash: Swift's TokenFusionSplash.metal line by line (geometry, material, rings and
// background in one full-screen pass). Swift's p3 round trip (render -> p3 -> displaySRGB) is the
// identity for these colours and is left out.

uniform vec2 uViewport;
uniform vec3 uMapping; // scale, offsetX, offsetY
uniform vec4 uCore;    // x, y, r, sphere
uniform vec4 uBodies[6];
uniform vec4 uLag[6];
uniform vec4 uColors[6]; // rgb, dye
uniform vec4 uLeans[6];  // lean
uniform vec4 uMeta;      // stretch, axis, flood, grain
uniform vec4 uLogo;      // mark, markSize, cut, ringScale
uniform vec3 uBase;
uniform vec3 uShade;
uniform vec3 uHot;
uniform vec3 uPage;
uniform vec3 uRing;
uniform vec3 uInk;
uniform float uCount;
uniform sampler2D uAtlas;

out vec4 fragColor;

float sat(float v) { return clamp(v, 0.0, 1.0); }

float smin(float a, float b, float k) {
  float h = sat(0.5 + 0.5 * (b - a) / max(k, 0.01));
  return mix(b, a, h) - k * h * (1.0 - h);
}

vec2 rotatePoint(vec2 p, float a) {
  float c = cos(a);
  float s = sin(a);
  return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float circle(vec2 p, vec3 b) { return length(p - b.xy) - b.z; }

float coreDistance(vec2 p, vec4 c, float stretch, float axis) {
  vec2 q = rotatePoint(p - c.xy, -axis);
  q = vec2(q.x / max(0.7, stretch), q.y * max(0.7, stretch));
  return length(q) - c.z;
}

float pairField(vec2 p, vec4 c, vec4 b, float d, float stretch, float axis) {
  if (b.z < 0.05) return d;
  float reach = b.w;
  if (reach < 0.001) return smin(d, circle(p, b.xyz), 8.0);
  vec2 v = b.xy - c.xy;
  float len = max(length(v), 0.001);
  vec2 dir = v / len;
  vec2 start = c.xy + dir * c.z;
  vec2 end = b.xy - dir * b.z;
  vec2 segment = end - start;
  float u = sat(dot(p - start, segment) / max(dot(segment, segment), 0.001));
  float waist = 8.0;
  float taper = u < 0.62
    ? mix(min(c.z * 0.30, 24.0), waist, smoothstep(0.0, 0.62, u))
    : mix(waist, 14.0, smoothstep(0.62, 1.0, u));
  float neck = length(p - start - segment * u) - taper * reach;
  float blend = mix(8.0, 34.0, reach) * (0.62 + 0.38 * min(c.z / max(b.z, 1.0), 3.0) / 3.0);
  if (reach > 0.001) d = smin(d, neck + (1.0 - reach) * 70.0, blend);
  return smin(d, circle(p, b.xyz), blend);
}

float field(vec2 p, vec4 c, float stretch, float axis) {
  float d = coreDistance(p, c, stretch, axis);
  for (int i = 0; i < 6; i++) {
    if (float(i) >= uCount) break;
    d = pairField(p, c, uBodies[i], d, stretch, axis);
  }
  return d;
}

float lagPair(vec2 p, vec4 c, vec4 b, float stretch, float axis) {
  return pairField(p, c, b, coreDistance(p, c, stretch, axis), stretch, axis);
}

float neckCurvature(vec2 p, vec4 c, vec4 b, float stretch, float axis) {
  vec2 e = vec2(3.0, 0.0);
  return abs(lagPair(p + e, c, b, stretch, axis) + lagPair(p - e, c, b, stretch, axis) +
             lagPair(p + e.yx, c, b, stretch, axis) + lagPair(p - e.yx, c, b, stretch, axis) -
             4.0 * lagPair(p, c, b, stretch, axis)) / 9.0;
}

// The 7 x 128 SDF atlas (slot 0 the mark, 1...4 the tokens' glyphs).
float glyphDistance(vec2 uv, float slot) {
  if (abs(uv.x) > 0.5 || abs(uv.y) > 0.5) return 16.0;
  vec2 st = vec2((uv.x + 0.5) * 128.0 + slot * 128.0, (uv.y + 0.5) * 128.0) / vec2(896.0, 128.0);
  return (texture(uAtlas, st).r - 0.5) * 32.0;
}

float hash12(vec2 p) {
  vec3 q = fract(vec3(p.x, p.y, p.x) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
             mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
  return 0.5 * vnoise(p) + 0.25 * vnoise(p * 2.03 + 7.1) + 0.125 * vnoise(p * 4.1 + 3.3) +
         0.0625 * vnoise(p * 8.3 + 1.9);
}

vec3 render(vec2 xy) {
  vec4 core = uCore;
  vec4 meta = uMeta;
  vec4 logo = uLogo;
  vec2 p = (xy - uMapping.yz) / max(uMapping.x, 0.001);
  float d = field(p, core, meta.x, meta.y);
  float edge = 1.0 - smoothstep(-0.5, 0.5, d);
  float grain = fract(sin(dot(floor(xy), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  vec3 page = uPage;
  float distanceToCentre = length(p - vec2(201.0, 400.0));
  float ringD = 10000.0;
  ringD = min(ringD, abs(distanceToCentre - 162.0 * logo.w));
  ringD = min(ringD, abs(distanceToCentre - 240.0 * logo.w));
  ringD = min(ringD, abs(distanceToCentre - 320.0 * logo.w));
  ringD = min(ringD, abs(distanceToCentre - 406.0 * logo.w));
  page = mix(page, uRing, (1.0 - smoothstep(0.12, 0.85, ringD)) * 0.55);
  page *= 1.0 - 0.055 * sat(length((xy / uViewport - 0.5) * 1.2));
  // One luminous source: the fused violet body. Standalone tokens are flat and unlit.
  float dc = coreDistance(p, core, meta.x, meta.y);
  float halo = exp(-max(d, 0.0) / 14.0) * 0.16 * exp(-max(dc, 0.0) / 90.0);
  float coreHalo = exp(-max(dc, 0.0) / 40.0) * 0.10;
  page += uBase * (halo + coreHalo) * (1.0 - edge);
  if (d > 100.0) {
    return clamp(page + grain * 0.003, 0.0, 1.0);
  }
  vec2 e = vec2(0.8, 0.0);
  float xp = field(p + e, core, meta.x, meta.y);
  float xm = field(p - e, core, meta.x, meta.y);
  float yp = field(p + e.yx, core, meta.x, meta.y);
  float ym = field(p - e.yx, core, meta.x, meta.y);
  vec2 gradient = vec2(xp - xm, yp - ym) / 1.6;
  vec2 outward = gradient / max(length(gradient), 0.001);
  float depth = sat(-d / 40.0);
  vec2 local = (p - core.xy) / max(core.z, 1.0);
  float radial = sat(length(local));
  vec3 normal = normalize(vec3(outward * mix(0.85, 0.15, depth), sqrt(max(0.01, 1.0 - radial * radial))));
  float diffuse = dot(normal, normalize(vec3(-0.55, -0.65, 0.68)));
  float shade = sat(0.42 + 0.50 * local.x + 0.55 * local.y - 0.22 * diffuse);
  vec3 material = mix(uBase, uShade, shade * mix(0.50, 0.92, core.w));
  material += uHot * max(diffuse, 0.0) * 0.075 * core.w;
  float rim = exp(-abs(d) / 1.8) * max(0.0, dot(outward, normalize(vec2(-0.65, -0.76)))) * 0.10;
  material += uHot * rim;
  for (int i = 0; i < 6; i++) {
    if (float(i) >= uCount) break;
    vec4 b = uBodies[i];
    vec3 colour = uColors[i].rgb;
    float dyeI = uColors[i].a;
    if (b.z < 0.05 && dyeI < 0.001) continue;
    float db = circle(p, b.xyz);
    float coinCoverage = (1.0 - smoothstep(-1.0, 0.0, db)) * (1.0 - b.w * 0.72);
    material = mix(material, colour, coinCoverage);
    vec2 axis = b.xy - core.xy;
    float len = max(length(axis), 0.01);
    vec2 dir = axis / len;
    vec2 entry = core.xy + dir * min(core.z, len);
    float age01 = 1.0 - dyeI;
    float gone = 1.0 - sat(b.z / 12.0);
    float rc = min(core.z, 74.0);
    vec2 pd = p - core.xy;
    float tw = age01 * 3.4 * gone * (1.0 - sat(length(pd) / (rc * 1.5)));
    vec2 pr = rotatePoint(pd, tw);
    vec2 anchor = dir * rc * mix(1.0, 0.32, smoothstep(0.0, 0.85, age01) * gone);
    vec2 dv = pr - anchor;
    float stir = 0.65 + 0.7 * fbm(pr * 0.06 + float(i) * 3.7);
    float dyeDistance = mix(length(p - entry), length(dv), gone);
    float dye = exp(-dyeDistance / ((14.0 + 52.0 * age01) * stir)) * dyeI * b.w * mix(0.32, 0.85, gone) *
                (1.0 - sat(meta.z * 2.2));
    vec3 tint = colour / max(max(colour.r, colour.g), max(colour.b, 0.05));
    material = mix(material, mix(colour, mix(tint, uHot, 0.25), gone), dye);
    // Curvature at the delayed neck geometry controls the white heat, not a flash.
    vec4 lb = uLag[i];
    vec2 lv = lb.xy - core.xy;
    float ll = max(length(lv), 0.01);
    vec2 ld = lv / ll;
    float gap = max(ll - core.z - lb.z, 0.0);
    vec2 waist = core.xy + ld * (core.z + gap * 0.62);
    float heat = 0.0;
    if (lb.w > 0.001 && dot(p - waist, p - waist) < 3600.0) {
      float curvature = neckCurvature(p, core, lb, meta.x, meta.y);
      heat = exp(-dot(p - waist, p - waist) / (30.0 * 30.0)) * lb.w * sat(lb.z / 12.0) *
             sat(0.90 + curvature * 0.2) * 0.98;
    }
    material = mix(material, uHot, heat);
    // SDF glyphs remain clipped to their own body, including during capture.
    vec2 guv = rotatePoint(p - b.xy, -uLeans[i].x);
    float angle = atan(axis.y, axis.x);
    guv = rotatePoint(rotatePoint(guv, -angle) * vec2(1.0 + b.w * 0.15, 1.0), angle);
    float glyph = glyphDistance(guv / max(b.z * 1.5, 0.1), float(i + 1));
    float glyphAA = max(0.4, 128.0 / max(b.z * 1.5, 1.0)) * 0.5;
    float glyphAlpha = (1.0 - smoothstep(-glyphAA, glyphAA, glyph)) * sat((b.z - 10.0) / 8.0) *
                       (1.0 - smoothstep(-1.0, 0.0, db));
    material = mix(material, uInk, glyphAlpha);
  }
  // The flooded body: a slow marbling of the same gel, a pool of light, the rings as hairlines, a vignette.
  float fl = smoothstep(0.02, 0.6, meta.z);
  if (fl > 0.001) {
    vec2 qn = (p - core.xy) / max(core.z, 90.0);
    vec2 w1 = vec2(fbm(qn * 1.6 + 3.1), fbm(qn * 1.6 + 9.7));
    float n1 = fbm(qn * 2.3 + 1.9 * w1);
    float n2 = fbm(qn * 4.1 + 2.7 * w1 + 5.0);
    material = mix(material, uShade, fl * (1.0 - smoothstep(0.30, 0.64, n1)) * 0.13);
    material = mix(material, mix(uBase, uHot, 0.55), fl * smoothstep(0.40, 0.76, n1) * 0.12);
    material += uHot * fl * (n2 - 0.5) * 0.05;
    float pool = exp(-length(p - vec2(60.0, 120.0)) / 340.0);
    material = mix(material, uHot, fl * pool * 0.20);
    float rd = length(p - vec2(201.0, 400.0));
    float rings = 1.0;
    rings = min(rings, abs(rd - 162.0 * logo.w) / 1.2);
    rings = min(rings, abs(rd - 240.0 * logo.w) / 1.2);
    rings = min(rings, abs(rd - 320.0 * logo.w) / 1.2);
    rings = min(rings, abs(rd - 406.0 * logo.w) / 1.2);
    material = mix(material, uHot, fl * (1.0 - smoothstep(0.35, 1.0, rings)) * 0.07);
    material *= 1.0 - 0.10 * fl * sat(length((xy / uViewport - 0.5) * 1.25));
  }
  material += grain * meta.w;
  vec3 color = mix(page, material, edge);
  vec2 markUV = (p - core.xy) / max(logo.y * 1.333333, 1.0);
  float markD = glyphDistance(markUV, 0.0);
  float markAA = 64.0 / max(logo.y * 1.333333, 1.0);
  float markAlpha = (1.0 - smoothstep(-markAA, markAA, markD)) * logo.x * edge;
  color = mix(color, mix(uInk, uPage, logo.z), markAlpha);
  color += grain * 0.003;
  return clamp(color, 0.0, 1.0);
}

void main() {
  fragColor = vec4(render(FlutterFragCoord().xy), 1.0);
}
