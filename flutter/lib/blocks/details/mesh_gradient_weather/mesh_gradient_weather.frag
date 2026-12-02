#version 460 core
#include <flutter/runtime_effect.glsl>

// The sky behind Soft Weather: a 4 x 4 Catmull-Rom mesh gradient in OKLab and rain on the glass
// (drizzle streaks, beads, sliding drops and their trails, each drop refracting the mesh), in one
// pass. A port of MeshGradientWeather.metal. Coordinates are logical points (FlutterFragCoord is local).

uniform vec4 uHead;     // width, height, rain, phase
uniform vec4 uView;     // dpr, page offset, unused, unused (a vec4 so every uniform is 16-byte aligned on Impeller)
// Control-point offsets (x, y), two points per vec4, row by row; then OKLab, 48 floats in 12 vec4s.
uniform vec4 uO0;
uniform vec4 uO1;
uniform vec4 uO2;
uniform vec4 uO3;
uniform vec4 uO4;
uniform vec4 uO5;
uniform vec4 uO6;
uniform vec4 uO7;
uniform vec4 uL0;
uniform vec4 uL1;
uniform vec4 uL2;
uniform vec4 uL3;
uniform vec4 uL4;
uniform vec4 uL5;
uniform vec4 uL6;
uniform vec4 uL7;
uniform vec4 uL8;
uniform vec4 uL9;
uniform vec4 uL10;
uniform vec4 uL11;


out vec4 fragColor;

const float G = 3.0;
const float TAU = 6.2831853;

float cr(float x) {
  x = abs(x);
  if (x < 1.0) return (1.5 * x - 2.5) * x * x + 1.0;
  if (x < 2.0) return ((-0.5 * x + 2.5) * x - 4.0) * x + 2.0;
  return 0.0;
}

float wt(float g, int i) {
  float w = cr(g - float(i));
  if (i == 0) w += cr(g + 1.0);
  if (i == 3) w += cr(g - 4.0);
  return w;
}

vec4 weights(float g) { return vec4(wt(g, 0), wt(g, 1), wt(g, 2), wt(g, 3)); }

vec2 disp(vec2 uv) {
  vec2 g = clamp(uv, 0.0, 1.0) * G;
  vec4 wx = weights(g.x), wy = weights(g.y);
  return (wx.x * wy.x) * uO0.xy
    + (wx.y * wy.x) * uO0.zw
    + (wx.z * wy.x) * uO1.xy
    + (wx.w * wy.x) * uO1.zw
    + (wx.x * wy.y) * uO2.xy
    + (wx.y * wy.y) * uO2.zw
    + (wx.z * wy.y) * uO3.xy
    + (wx.w * wy.y) * uO3.zw
    + (wx.x * wy.z) * uO4.xy
    + (wx.y * wy.z) * uO4.zw
    + (wx.z * wy.z) * uO5.xy
    + (wx.w * wy.z) * uO5.zw
    + (wx.x * wy.w) * uO6.xy
    + (wx.y * wy.w) * uO6.zw
    + (wx.z * wy.w) * uO7.xy
    + (wx.w * wy.w) * uO7.zw;
}

vec3 meshLab(vec2 uv) {
  vec2 g = clamp(uv, 0.0, 1.0) * G;
  vec4 wx = weights(g.x), wy = weights(g.y);
  return (wx.x * wy.x) * vec3(uL0.x, uL0.y, uL0.z)
    + (wx.y * wy.x) * vec3(uL0.w, uL1.x, uL1.y)
    + (wx.z * wy.x) * vec3(uL1.z, uL1.w, uL2.x)
    + (wx.w * wy.x) * vec3(uL2.y, uL2.z, uL2.w)
    + (wx.x * wy.y) * vec3(uL3.x, uL3.y, uL3.z)
    + (wx.y * wy.y) * vec3(uL3.w, uL4.x, uL4.y)
    + (wx.z * wy.y) * vec3(uL4.z, uL4.w, uL5.x)
    + (wx.w * wy.y) * vec3(uL5.y, uL5.z, uL5.w)
    + (wx.x * wy.z) * vec3(uL6.x, uL6.y, uL6.z)
    + (wx.y * wy.z) * vec3(uL6.w, uL7.x, uL7.y)
    + (wx.z * wy.z) * vec3(uL7.z, uL7.w, uL8.x)
    + (wx.w * wy.z) * vec3(uL8.y, uL8.z, uL8.w)
    + (wx.x * wy.w) * vec3(uL9.x, uL9.y, uL9.z)
    + (wx.y * wy.w) * vec3(uL9.w, uL10.x, uL10.y)
    + (wx.z * wy.w) * vec3(uL10.z, uL10.w, uL11.x)
    + (wx.w * wy.w) * vec3(uL11.y, uL11.z, uL11.w);
}

vec3 meshAt(vec2 q) {
  vec2 uv = q - disp(q);
  uv = q - disp(uv);
  return meshLab(uv);
}

vec3 labToLinear(vec3 c) {
  float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
  float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
  float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
  l = l * l * l; m = m * m * m; s = s * s * s;
  return vec3(
     4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

// The reference build writes Display P3 numbers that are shown as sRGB; the video matches this matrix.
vec3 encode(vec3 lin) {
  lin = clamp(lin, 0.0, 1.0);
  lin = vec3(
    dot(lin, vec3(0.8225, 0.1774, 0.0)),
    dot(lin, vec3(0.0332, 0.9669, 0.0)),
    dot(lin, vec3(0.0171, 0.0724, 0.9108)));
  vec3 lo = lin * 12.92;
  vec3 hi = 1.055 * pow(max(lin, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055;
  return mix(lo, hi, step(vec3(0.0031308), lin));
}

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

float sstep(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

vec4 lensDrop(vec2 p, vec2 c, float r, float sy, float pres) {
  vec2 d = (p - c) / vec2(r, r * sy);
  return vec4(d, r, pres);
}

void main() {
  float dpr = uView.x;
  vec2 p = FlutterFragCoord().xy; // local (logical) coordinates on Skia and Impeller
  p.y += uView.y;
  vec2 size = uHead.xy;
  float rain = uHead.z;
  float phase = uHead.w;
  vec2 q = p / size;
  vec3 lin = labToLinear(meshAt(q));

  if (rain > 0.002) {
    float slant = p.x + p.y * 0.16;
    float col = floor(slant / 6.0);
    float hc = h21(vec2(col, 3.7));
    float speed = 3.0 + floor(hc * 3.0);
    float y = p.y / size.y - phase * speed + hc * 7.0;
    float sg = fract(y * 5.0);
    float streak = sstep(0.0, 0.04, sg) * (1.0 - sstep(0.08, 0.30, sg));
    float across = 1.0 - abs(fract(slant / 6.0) - 0.5) * 2.0;
    streak *= sstep(0.55, 1.0, across) * step(0.45, hc);
    lin += vec3(streak * 0.055 * rain);

    vec2 cell = vec2(30.0, 30.0);
    vec2 ci = floor(p / cell);
    float hb = h21(ci);
    float hb2 = h21(ci + 17.3);
    float life = fract(phase * 2.0 + hb * 5.0);
    float vis = sstep(0.0, 0.1, life) * (1.0 - sstep(0.75, 1.0, life));
    vec2 cb = (ci + 0.25 + 0.5 * vec2(hb, fract(hb2 * 7.0))) * cell;
    vec4 best = lensDrop(p, cb, 2.2 + 3.0 * fract(hb * 13.0), 1.0, vis * step(hb2, 0.6 * rain));

    float colW = 52.0;
    float cx = floor(p.x / colW);
    float hs = h21(vec2(cx, 9.1));
    float turns = 1.0 + floor(hs * 2.0);
    float fy = fract(phase * turns + hs * 3.0);
    float sy = -60.0 + fy * (size.y + 120.0);
    float slide = step(0.3, hs) * sstep(0.25, 0.6, rain);
    float sx = (cx + 0.3 + 0.4 * hs) * colW + sin(sy * 0.03 + hs * TAU) * 5.0;
    vec4 sd = lensDrop(p, vec2(sx, sy), 5.0 + 3.0 * fract(hs * 11.0), 1.18, slide);
    if (sd.w > 0.0 && length(sd.xy) < length(best.xy) + 0.6) best = sd;

    float ty = floor(p.y / 13.0);
    float ht = h21(vec2(cx, ty));
    float tcy = (ty + 0.5) * 13.0;
    float behind = sy - tcy;
    float tx = (cx + 0.3 + 0.4 * hs) * colW + sin(tcy * 0.03 + hs * TAU) * 5.0 + (ht - 0.5) * 4.0;
    float tr = (1.0 + 1.6 * ht) * (1.0 - clamp(behind / 190.0, 0.0, 1.0));
    float tpres = slide * step(ht, 0.6) * step(12.0, behind) * step(behind, 190.0);
    vec4 td = lensDrop(p, vec2(tx, tcy), max(tr, 0.4), 1.0, tpres);
    if (td.w > 0.0 && length(td.xy) < length(best.xy)) best = td;

    float len = length(best.xy);
    float r = best.z;
    float cover = (1.0 - sstep(1.0 - 1.2 / r, 1.0, len)) * best.w;
    vec2 dsh = best.xy - vec2(0.0, 0.32);
    float shade = (1.0 - sstep(0.9, 1.35, length(dsh))) * best.w * (1.0 - cover);
    lin *= 1.0 - 0.10 * shade;
    if (cover > 0.001) {
      vec2 rq = (p - best.xy * r * 7.0) / size;
      vec3 seen = labToLinear(meshAt(rq));
      float rim = sstep(0.62, 1.0, len);
      float top = clamp(-best.y, 0.0, 1.0);
      float low = clamp(best.y, 0.0, 1.0);
      vec3 glass = seen * (1.1 - 0.42 * rim * top) + vec3(0.10 * sstep(0.35, 0.95, len) * low);
      vec2 hl = best.xy - vec2(-0.34, -0.44);
      glass += vec3(0.75 * exp(-dot(hl, hl) * 38.0));
      lin = mix(lin, glass, cover);
    }
  }

  vec3 rgb = encode(lin);
  vec2 px = p * dpr;
  float n = ign(px) + ign(px + vec2(41.0, 17.0)) - 1.0;
  float g = h21(floor(px)) - 0.5;
  rgb += n / 255.0 + g * 0.022;
  fragColor = vec4(rgb, 1.0);
}
