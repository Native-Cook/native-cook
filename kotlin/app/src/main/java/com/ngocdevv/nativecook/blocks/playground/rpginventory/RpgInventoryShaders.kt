package com.ngocdevv.nativecook.blocks.playground.rpginventory

// Faithful AGSL translation of StageFX PotionCanvasView.mm and its noise preamble.
internal object RpgShaders {
    val liquid = """
uniform shader mask;
uniform float uTime; layout(color) uniform float4 uTop; layout(color) uniform float4 uBase; uniform float4 uSurf; uniform float uFloor; uniform float2 uEnergy; uniform float uGlow; uniform float uLens;

float nhash(float2 p) {
  p = fract(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(float2 p) {
  float2 i = floor(p);
  float2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + float2(1.0, 0.0));
  float c = nhash(i + float2(0.0, 1.0));
  float d = nhash(i + float2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(float2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + float2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

half4 main(float2 fragCoord) {

float2 pos = fragCoord;
float t = uTime;
float3 top = uTop.rgb;
float3 base = uBase.rgb;
float3 white = float3(1.0, 1.0, 1.0);
float span = uSurf.w;
float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float m = pos.y - ys;
float2 uv = (pos - float2(uSurf.x, ys)) / span;

if (uLens > 0.5) {
  float k = clamp(-m / max(span * 0.09, 1.0), 0.0, 1.0);
  float3 lc = mix(mix(top, white, 0.3), mix(top, white, 0.52), k);
  float rip = vnoise(float2(pos.x / 16.0 - t * 0.9, k * 4.0 + t * 0.4));
  lc += white * smoothstep(0.62, 0.92, rip) * 0.16;
  float2 sp = (pos - float2(uSurf.x - span * 0.16, ys - span * 0.055)) / float2(span * 0.17, span * 0.028);
  lc = mix(lc, white, exp(-dot(sp, sp)) * 0.75);
  float lift = 1.0 - smoothstep(0.0, 0.2, k);
  lc = mix(lc, mix(top, white, 0.7), lift * 0.5);
  return float4(lc, 1.0);
}

float depth = clamp((pos.y - ys) / max(uFloor - uSurf.y, 40.0), 0.0, 1.2);
// Saturated through: light comes from the tint itself, white only at the very top.
float3 col = mix(top, base * 0.7, smoothstep(0.02, 1.0, depth));
// A violet sheen under the surface, as candy-coloured liquids catch the sky.
col = mix(col, mix(top, float3(0.7, 0.3, 1.0), 0.4), exp(-max(m, 0.0) / 34.0) * 0.32);

// Slow swirls, domain-warped so they fold into each other like syrup.
float2 sw = uv * 2.3 + float2(0.0, uEnergy.y * 7.0);
float2 warp = float2(fbm(sw + float2(t * 0.11, -t * 0.08)), fbm(sw + float2(5.2, 1.3) - float2(t * 0.09, -t * 0.12)));
float swirl = fbm(sw * 1.25 + warp * 2.4 + float2(uEnergy.x * 0.6, t * 0.16));
col = mix(col, mix(top, white, 0.12), smoothstep(0.48, 0.86, swirl) * 0.4);
col *= 0.86 + 0.24 * smoothstep(0.2, 0.75, swirl);

// Caustics: a bright net of light that wanders, strongest just under the surface.
// Soft, broad patches rather than thin veins: at bottle size veins read as cracks.
float2 cuv = uv * 2.8 + warp * 1.2;
float c1 = abs(vnoise(cuv + float2(t * 0.45, t * 0.2)) - vnoise(cuv * 1.6 - float2(t * 0.3, -t * 0.38)));
float caust = pow(1.0 - clamp(c1 * 1.7, 0.0, 1.0), 4.0);
col += mix(top, white, 0.25) * caust * (1.0 - smoothstep(0.0, 0.8, depth)) * (0.2 + uEnergy.x * 0.4);

// The heart of the potion glows.
float2 cc = (pos - float2(uSurf.x - span * 0.05, mix(ys, uFloor, 0.55))) / (span * 0.42);
float core = exp(-dot(cc, cc) * 1.5);
col += mix(top, white, 0.15) * core * 0.22 * uGlow;

// Meniscus: a bright band under the surface line, a soft shadow just below it.
col = mix(col, mix(top, white, 0.4), exp(-m * m / 50.0) * 0.34);
col *= 1.0 - 0.18 * exp(-(m - 16.0) * (m - 16.0) / 90.0);

// Round body: darker toward the sides, a lit rim where the liquid meets the glass.
float side = abs(pos.x - uSurf.x) / (span * 0.5);
col *= 1.0 - 0.32 * smoothstep(0.45, 1.05, side);
float e = 9.0;
float inner = min(min(mask.eval(pos - float2(e, 0.0)).a, mask.eval(pos + float2(e, 0.0)).a),
                  min(mask.eval(pos - float2(0.0, e)).a, mask.eval(pos + float2(0.0, e)).a));
float wall = 1.0 - inner;
col += mix(top, white, 0.25) * wall * 0.2;
// Light pooled in the bottom, refracted by the base of the bottle.
float pool = exp(-pow(abs(pos.y - uFloor + 26.0) / 22.0, 2.0)) * (1.0 - smoothstep(0.2, 0.8, side));
col += mix(top, white, 0.15) * pool * 0.26;
return float4(col, 1.0);

}
    """.trimIndent()
    val glass = """
uniform shader mask;
uniform float4 uSurf; uniform float uTopY;

half4 main(float2 fragCoord) {

float2 pos = fragCoord;
float c0 = mask.eval(pos).a;
if (c0 < 0.004) {
  return float4(0.0, 0.0, 0.0, 0.0);
}
float s1 = 0.0;
float s2 = 0.0;
float2 g = float2(0.0, 0.0);
for (int i = 0; i < 8; i++) {
  float a = float(i) * 0.7853982;
  float2 d = float2(cos(a), sin(a));
  float n1 = mask.eval(pos + d * 6.0).a;
  float n2 = mask.eval(pos + d * 17.0).a;
  s1 += n1;
  s2 += n2;
  g += d * (1.0 - n2);
}
s1 = s1 / 8.0;
s2 = s2 / 8.0;
float rim = clamp((1.0 - s1) * 1.5 + (1.0 - s2) * 0.55, 0.0, 1.0);
float2 nrm = g / max(length(g), 0.001);
float3 lav = float3(0.8, 0.78, 1.0);
float3 cyan = float3(0.78, 0.98, 1.0);
float3 rimCol = mix(lav, cyan, smoothstep(-0.1, 0.9, nrm.y));
float rimLight = 0.55 + 0.45 * max(nrm.y, 0.0) + 0.25 * max(-nrm.x, 0.0);

float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float above = smoothstep(-4.0, 10.0, ys - pos.y);
float span = uSurf.w;
float lean = uSurf.z * 40.0;
// A tall streak just inside the left wall.
float nearLeft = 1.0 - mask.eval(pos - float2(span * 0.13 + lean, 0.0)).a;
float deepLeft = mask.eval(pos - float2(span * 0.05, 0.0)).a;
float ty = (pos.y - uTopY) / max(uSurf.y - uTopY + span * 0.4, 40.0);
float streak = nearLeft * deepLeft * smoothstep(0.0, 0.2, ty) * (1.0 - smoothstep(0.55, 1.0, ty));
// A small soft window glint up and to the left.
float2 wp = (pos - float2(uSurf.x - span * 0.2 + lean, uTopY + span * 0.18)) / float2(span * 0.08, span * 0.05);
float glint = exp(-dot(wp, wp));

float a = rim * rimLight * 0.42 + above * 0.07 + streak * 0.26 + glint * 0.5;
float3 col = rimCol * rim * rimLight * 0.42 + lav * above * 0.07 + float3(1.0) * (streak * 0.26 + glint * 0.5);
a = clamp(a, 0.0, 0.95) * c0;
return float4(col * c0, a);

}
    """.trimIndent()

    val haze = """
uniform float3 uSize; uniform float uTime; uniform float2 uI; layout(color) uniform float4 uA; layout(color) uniform float4 uB; uniform float uRadius; uniform float4 uParams;

float roundBox(float2 p, float2 b, float r) {
  float2 q = abs(p) - b + float2(r, r);
  return length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
float ringLine(float d, float w, float px) {
  return 1.0 - smoothstep(w, w + px * 1.5, abs(d));
}
float wrapAngle(float a) {
  return mod(a + 3.14159265, 6.2831853) - 3.14159265;
}

float nhash(float2 p) {
  p = fract(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(float2 p) {
  float2 i = floor(p);
  float2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + float2(1.0, 0.0));
  float c = nhash(i + float2(0.0, 1.0));
  float d = nhash(i + float2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(float2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + float2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

half4 main(float2 fragCoord) {

float2 pos = fragCoord;
float2 size = uSize.xy;
float d = roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float fade = smoothstep(0.0, 30.0, -d);
float2 uv = pos / 92.0 + float2(uParams.y * 7.0, 0.0);
float t = uTime * 0.07;
float2 w = float2(fbm(uv + float2(t, -t * 0.6)), fbm(uv * 1.3 + float2(-t * 0.8, t * 0.5) + float2(4.0, 1.3)));
float n = fbm(uv * 1.6 + w * 1.9 + float2(t * 0.5, 0.0));
float mist = smoothstep(0.36, 0.86, n);
float streak = smoothstep(0.58, 0.95, fbm(float2(uv.x * 0.5 - t * 1.4, uv.y * 3.2)));
float3 col = mix(uA.rgb, uB.rgb, smoothstep(0.3, 0.85, w.x));
float a = clamp((mist * 0.8 + streak * 0.35) * fade * inside * uI.x * (1.0 + uI.y * 0.8), 0.0, 1.0);
return float4(col * a, a);

}
    """.trimIndent()

    val sheen = """
uniform float3 uSize; uniform float uTime; uniform float2 uI; layout(color) uniform float4 uA; layout(color) uniform float4 uB; uniform float uRadius; uniform float4 uParams;

float roundBox(float2 p, float2 b, float r) {
  float2 q = abs(p) - b + float2(r, r);
  return length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
float ringLine(float d, float w, float px) {
  return 1.0 - smoothstep(w, w + px * 1.5, abs(d));
}
float wrapAngle(float a) {
  return mod(a + 3.14159265, 6.2831853) - 3.14159265;
}

float nhash(float2 p) {
  p = fract(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(float2 p) {
  float2 i = floor(p);
  float2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + float2(1.0, 0.0));
  float c = nhash(i + float2(0.0, 1.0));
  float d = nhash(i + float2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(float2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + float2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

half4 main(float2 fragCoord) {

float2 pos = fragCoord;
float2 size = uSize.xy;
float d = roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float phase = fract(uTime / max(uParams.x, 0.5) + uParams.y);
float travel = phase * 1.9 - 0.45;
float sx = travel * (size.x + size.y) - size.y * 0.5;
float bx = (pos.x + (pos.y - size.y * 0.5) * 0.7 - sx) / max(size.x * 0.085, 6.0);
float band = exp(-bx * bx);
float core = exp(-bx * bx * 9.0);
float rim = ringLine(d + 1.0, 0.45, uSize.z) * (1.0 - smoothstep(0.0, size.y * 0.75, pos.y));
float glowRim = exp(-max(-d, 0.0) / 4.0) * (1.0 - smoothstep(0.0, size.y, pos.y)) * 0.25;
float a = clamp((band * 0.22 + core * 0.18) * (1.0 + uI.y * 2.0) + rim * 0.55 + glowRim, 0.0, 1.0) * inside * uI.x;
float3 col = mix(uA.rgb, float3(1.0), 0.6);
return float4(col * a, a);

}
    """.trimIndent()

    val seal = """
uniform float3 uSize; uniform float uTime; uniform float2 uI; layout(color) uniform float4 uA; layout(color) uniform float4 uB; uniform float uRadius; uniform float4 uParams;

float roundBox(float2 p, float2 b, float r) {
  float2 q = abs(p) - b + float2(r, r);
  return length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
float ringLine(float d, float w, float px) {
  return 1.0 - smoothstep(w, w + px * 1.5, abs(d));
}
float wrapAngle(float a) {
  return mod(a + 3.14159265, 6.2831853) - 3.14159265;
}

float nhash(float2 p) {
  p = fract(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(float2 p) {
  float2 i = floor(p);
  float2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + float2(1.0, 0.0));
  float c = nhash(i + float2(0.0, 1.0));
  float d = nhash(i + float2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(float2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + float2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

half4 main(float2 fragCoord) {

float2 pos = fragCoord;
float2 size = uSize.xy;
float R = min(size.x, size.y) * 0.5;
float2 q = (pos - size * 0.5) / R;
float r = length(q);
float ang = atan(q.y, q.x);
float px = uSize.z / R;
float t = uTime;
float swell = 1.0 + uI.y * 0.04;
r /= swell;

float lines = 0.0;
lines += ringLine(r - 0.95, 0.006, px);
lines += ringLine(r - 0.875, 0.004, px) * 0.8;
lines += ringLine(r - 0.64, 0.005, px);
lines += ringLine(r - 0.56, 0.003, px) * 0.7;
lines += ringLine(r - 0.2, 0.004, px) * 0.8;

// Ticks between the outer rings, turning clockwise.
float a1 = (ang + t * 0.12) / 6.2831853 * 90.0;
float tick = 1.0 - smoothstep(0.12, 0.12 + px * 30.0, abs(fract(a1) - 0.5));
float tickBand = step(0.885, r) * step(r, 0.94);
float major = step(0.5, fract(a1 / 5.0 + 0.1)) ;
lines += tick * tickBand * mix(0.45, 0.9, major);

// Runes: dashes of random length in the middle band, turning the other way.
float a2 = (ang - t * 0.07) / 6.2831853 * 28.0;
float cell = floor(a2);
float f = fract(a2);
float h1 = nhash(float2(cell, 3.1));
float h2 = nhash(float2(cell, 7.7));
float rr = (r - 0.66) / 0.19;
float glyphA = step(0.12, f) * step(f, 0.88) * (1.0 - smoothstep(0.06, 0.06 + px * 6.0, abs(rr - 0.3 - h1 * 0.4)));
float glyphB = (1.0 - smoothstep(0.04, 0.04 + px * 30.0, abs(f - 0.2 - h2 * 0.6))) * step(0.15, rr) * step(rr, 0.85);
float glyphs = clamp(glyphA * step(0.3, h2) + glyphB * step(0.45, h1), 0.0, 1.0) * step(0.0, rr) * step(rr, 1.0);
lines += glyphs * 0.75;

// Hexagram: two triangles inscribed in the inner ring, turning slowly.
float rot = t * 0.05;
float hex = 0.0;
for (int k = 0; k < 6; k++) {
  float th = rot + float(k) * 1.0471976;
  float dl = dot(q / swell, float2(cos(th), sin(th))) - 0.32;
  hex += ringLine(dl, 0.0035, px);
}
lines += hex * step(r, 0.64) * 0.85;

// A comet of light circling the rim, and a slow pulse travelling outward.
float da = wrapAngle(ang - t * 0.9);
float comet = exp(-da * da / 0.18) * exp(-(r - 0.915) * (r - 0.915) / 0.0012);
float trail = exp(-max(-da, 0.0) * 2.2) * step(da, 0.0) * exp(-(r - 0.915) * (r - 0.915) / 0.0006) * 0.4;
float wave = fract(t * 0.18);
float pulse = exp(-(r - wave) * (r - wave) / 0.004) * (1.0 - wave) * 0.35;

float breath = 0.75 + 0.25 * sin(t * 1.3);
float glow = exp(-abs(r - 0.64) / 0.05) * 0.18 + exp(-abs(r - 0.95) / 0.04) * 0.14;
float energy = clamp(lines, 0.0, 1.0) * breath * (1.0 + uI.y) + (comet + trail) * 0.9 + pulse + glow * breath;
energy *= 1.0 - smoothstep(0.97, 1.0, r);
float a = clamp(energy * uI.x, 0.0, 1.0);
float3 col = mix(uA.rgb, uB.rgb, smoothstep(0.2, 0.95, r));
col = mix(col, float3(1.0), clamp(comet * 0.7 + lines * 0.25, 0.0, 1.0));
return float4(col * a, a);

}
    """.trimIndent()
}
