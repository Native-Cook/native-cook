#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// ReededGlassReveal.metal's glass pass. 93 floats packed in the Swift order (rgr-shaders.ts):
// 0 uImg, 4 uEdge[23], 27 uSeed[22], 49 uDepth[22], 71 uMag, 72 uMagAmt, 73 uMagC, 75 uS, 76 uFlatMix, 77 uKappa,
// 78 uTau, 79 uSlice, 80 uSpread, 81 uSag, 82 uBlur, 83 uEdgeK, 84 uChroma, 85 uGlintW, 86 uSeam, 87 uLight,
// 88 uSpec, 89 uRun, 90 uRunRib. Generated: array reads are unrolled with literal indices.
uniform vec4 U[24];
uniform sampler2D portrait;
uniform sampler2D portraitSoft;

out vec4 fragColor;

#define uImg U[0]
#define uMag U[17].w
#define uMagAmt U[18].x
#define uS U[18].w
#define uFlatMix U[19].x
#define uKappa U[19].y
#define uTau U[19].z
#define uSlice U[19].w
#define uSpread U[20].x
#define uSag U[20].y
#define uBlur U[20].z
#define uEdgeK U[20].w
#define uChroma U[21].x
#define uGlintW U[21].y
#define uSeam U[21].z
#define uLight U[21].w
#define uSpec U[22].x
#define uRun U[22].y
#define uMagC vec2(U[18].y, U[18].z)
#define uRunRib vec3(U[22].z, U[22].w, U[23].x)

float sstep(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}
vec3 decode(vec3 c) {
  vec3 lo = c / 12.92;
  vec3 hi = pow((max(c, 0.0) + 0.055) / 1.055, vec3(2.4));
  return mix(hi, lo, step(c, vec3(0.04045)));
}
vec3 encode(vec3 c) {
  vec3 lo = 12.92 * c;
  vec3 hi = 1.055 * pow(max(c, 0.0), vec3(1.0 / 2.4)) - 0.055;
  return mix(hi, lo, step(c, vec3(0.0031308)));
}
vec3 toP3(vec3 c) {
  vec3 l = decode(c);
  return encode(vec3(dot(l, vec3(0.8225, 0.1774, 0.0)),
                     dot(l, vec3(0.0332, 0.9669, 0.0)),
                     dot(l, vec3(0.0171, 0.0724, 0.9108))));
}
// The passes work in encoded Display P3 (as the RN and Swift targets do); this brings the result back to sRGB.
vec4 toSRGB(vec4 c) {
  float a = max(c.a, 0.0001);
  vec3 l = decode(c.rgb / a);
  vec3 s = vec3(dot(l, vec3(1.22494018, -0.22494018, 0.0)),
                dot(l, vec3(-0.04205695, 1.04205695, 0.0)),
                dot(l, vec3(-0.01963755, -0.07863605, 1.0982736)));
  return vec4(encode(s) * c.a, c.a) * step(0.0001, c.a);
}
float sq(float x) {
  return x * x;
}

float hash1(float n) {
  return fract(sin(n * 12.9898) * 43758.5453);
}
float vnoise(float y, float seed) {
  float i = floor(y);
  float f = y - i;
  float a = hash1(i + seed * 17.0);
  float b = hash1(i + 1.0 + seed * 17.0);
  float s = f * f * (3.0 - 2.0 * f);
  return mix(a, b, s);
}
vec2 imgUV(vec2 p) {
  return (clamp(p, uImg.xy + 0.5, uImg.xy + uImg.zw - 0.5) - uImg.xy) / uImg.zw;
}
vec3 img(vec2 p) {
  return toP3(texture(portrait, imgUV(p)).rgb);
}
vec3 softAt(vec2 p) {
  return toP3(texture(portraitSoft, imgUV(p)).rgb);
}
float wander(float yl, float k) {
  return 0.55 * sin(yl / 83.0 + k * 1.7) + 0.3 * sin(yl / 37.0 + k * 3.1);
}

vec3 glass(vec2 xy, float fixedDepth) {
  float yl = xy.y / uS;
  float xw = xy.x;
  float idx = 0.0;
  if (xw >= U[1].y + uS * wander(yl, 1.0)) { idx = 1.0; }
  if (xw >= U[1].z + uS * wander(yl, 2.0)) { idx = 2.0; }
  if (xw >= U[1].w + uS * wander(yl, 3.0)) { idx = 3.0; }
  if (xw >= U[2].x + uS * wander(yl, 4.0)) { idx = 4.0; }
  if (xw >= U[2].y + uS * wander(yl, 5.0)) { idx = 5.0; }
  if (xw >= U[2].z + uS * wander(yl, 6.0)) { idx = 6.0; }
  if (xw >= U[2].w + uS * wander(yl, 7.0)) { idx = 7.0; }
  if (xw >= U[3].x + uS * wander(yl, 8.0)) { idx = 8.0; }
  if (xw >= U[3].y + uS * wander(yl, 9.0)) { idx = 9.0; }
  if (xw >= U[3].z + uS * wander(yl, 10.0)) { idx = 10.0; }
  if (xw >= U[3].w + uS * wander(yl, 11.0)) { idx = 11.0; }
  if (xw >= U[4].x + uS * wander(yl, 12.0)) { idx = 12.0; }
  if (xw >= U[4].y + uS * wander(yl, 13.0)) { idx = 13.0; }
  if (xw >= U[4].z + uS * wander(yl, 14.0)) { idx = 14.0; }
  if (xw >= U[4].w + uS * wander(yl, 15.0)) { idx = 15.0; }
  if (xw >= U[5].x + uS * wander(yl, 16.0)) { idx = 16.0; }
  if (xw >= U[5].y + uS * wander(yl, 17.0)) { idx = 17.0; }
  if (xw >= U[5].z + uS * wander(yl, 18.0)) { idx = 18.0; }
  if (xw >= U[5].w + uS * wander(yl, 19.0)) { idx = 19.0; }
  if (xw >= U[6].x + uS * wander(yl, 20.0)) { idx = 20.0; }
  if (xw >= U[6].y + uS * wander(yl, 21.0)) { idx = 21.0; }
  float e0 = 0.0;
  float e1 = 1.0;
  float a = 1.0;
  float aL = -9.0;
  float aR = -9.0;
  float sd = 0.5;
  if (abs(idx - 0.0) < 0.5) { e0 = U[1].x; e1 = U[1].y; a = U[12].y; sd = U[6].w; aL = -9.0; aR = U[12].z; }
  if (abs(idx - 1.0) < 0.5) { e0 = U[1].y; e1 = U[1].z; a = U[12].z; sd = U[7].x; aL = U[12].y; aR = U[12].w; }
  if (abs(idx - 2.0) < 0.5) { e0 = U[1].z; e1 = U[1].w; a = U[12].w; sd = U[7].y; aL = U[12].z; aR = U[13].x; }
  if (abs(idx - 3.0) < 0.5) { e0 = U[1].w; e1 = U[2].x; a = U[13].x; sd = U[7].z; aL = U[12].w; aR = U[13].y; }
  if (abs(idx - 4.0) < 0.5) { e0 = U[2].x; e1 = U[2].y; a = U[13].y; sd = U[7].w; aL = U[13].x; aR = U[13].z; }
  if (abs(idx - 5.0) < 0.5) { e0 = U[2].y; e1 = U[2].z; a = U[13].z; sd = U[8].x; aL = U[13].y; aR = U[13].w; }
  if (abs(idx - 6.0) < 0.5) { e0 = U[2].z; e1 = U[2].w; a = U[13].w; sd = U[8].y; aL = U[13].z; aR = U[14].x; }
  if (abs(idx - 7.0) < 0.5) { e0 = U[2].w; e1 = U[3].x; a = U[14].x; sd = U[8].z; aL = U[13].w; aR = U[14].y; }
  if (abs(idx - 8.0) < 0.5) { e0 = U[3].x; e1 = U[3].y; a = U[14].y; sd = U[8].w; aL = U[14].x; aR = U[14].z; }
  if (abs(idx - 9.0) < 0.5) { e0 = U[3].y; e1 = U[3].z; a = U[14].z; sd = U[9].x; aL = U[14].y; aR = U[14].w; }
  if (abs(idx - 10.0) < 0.5) { e0 = U[3].z; e1 = U[3].w; a = U[14].w; sd = U[9].y; aL = U[14].z; aR = U[15].x; }
  if (abs(idx - 11.0) < 0.5) { e0 = U[3].w; e1 = U[4].x; a = U[15].x; sd = U[9].z; aL = U[14].w; aR = U[15].y; }
  if (abs(idx - 12.0) < 0.5) { e0 = U[4].x; e1 = U[4].y; a = U[15].y; sd = U[9].w; aL = U[15].x; aR = U[15].z; }
  if (abs(idx - 13.0) < 0.5) { e0 = U[4].y; e1 = U[4].z; a = U[15].z; sd = U[10].x; aL = U[15].y; aR = U[15].w; }
  if (abs(idx - 14.0) < 0.5) { e0 = U[4].z; e1 = U[4].w; a = U[15].w; sd = U[10].y; aL = U[15].z; aR = U[16].x; }
  if (abs(idx - 15.0) < 0.5) { e0 = U[4].w; e1 = U[5].x; a = U[16].x; sd = U[10].z; aL = U[15].w; aR = U[16].y; }
  if (abs(idx - 16.0) < 0.5) { e0 = U[5].x; e1 = U[5].y; a = U[16].y; sd = U[10].w; aL = U[16].x; aR = U[16].z; }
  if (abs(idx - 17.0) < 0.5) { e0 = U[5].y; e1 = U[5].z; a = U[16].z; sd = U[11].x; aL = U[16].y; aR = U[16].w; }
  if (abs(idx - 18.0) < 0.5) { e0 = U[5].z; e1 = U[5].w; a = U[16].w; sd = U[11].y; aL = U[16].z; aR = U[17].x; }
  if (abs(idx - 19.0) < 0.5) { e0 = U[5].w; e1 = U[6].x; a = U[17].x; sd = U[11].z; aL = U[16].w; aR = U[17].y; }
  if (abs(idx - 20.0) < 0.5) { e0 = U[6].x; e1 = U[6].y; a = U[17].y; sd = U[11].w; aL = U[17].x; aR = U[17].z; }
  if (abs(idx - 21.0) < 0.5) { e0 = U[6].y; e1 = U[6].z; a = U[17].z; sd = U[12].x; aL = U[17].y; aR = -9.0; }
  if (idx > 0.5) { e0 += uS * wander(yl, idx); }
  if (idx < 20.5) { e1 += uS * wander(yl, idx + 1.0); }
  if (aL < -8.0) { aL = a; }
  if (aR < -8.0) { aR = a; }
  if (fixedDepth >= 0.0) { a = fixedDepth; aL = fixedDepth; aR = fixedDepth; }
  float hw = 0.5 * (e1 - e0);
  float cx = e0 + hw;
  float u = clamp((xw - cx) / hw, -1.0, 1.0);
  float r1 = fract(sd * 7.13 + 0.17);
  float r2 = fract(sd * 13.71 + 0.53);
  float r3 = fract(sd * 29.3 + 0.81);
  float da = clamp(a, 0.0, 1.0);
  float al = clamp(a, -0.3, 1.3);

  float mag = 1.0 + uMagAmt * clamp(fixedDepth >= 0.0 ? fixedDepth : uMag, 0.0, 1.0);
  float sx0 = 1.0 / (mag * (1.0 + uSpread * al));
  float cp = uMagC.x + (cx - uMagC.x) * sx0;
  float hW = hw * sx0;
  float ph = uTau * u;
  float t1 = sin(uTau) / cos(uTau);
  float tt = sin(ph) / cos(ph) / t1;
  float dtt = uTau / (cos(ph) * cos(ph) * t1);
  float edgeD = abs(cx - uMagC.x) / (0.5 * uImg.z);
  float kap = uKappa * (0.92 + 0.16 * r1) * (1.0 + uEdgeK * edgeD * edgeD);
  float lensX = cp + hW * (kap * tt + uSlice * (2.0 * r2 - 1.0));
  float sx = mix(xy.x, lensX, al);
  float foot = abs(mix(1.0, sx0 * kap * dtt, al));
  float sp = clamp(uBlur * foot, 0.3, 14.0) * uS;
  float sy = uMagC.y + (xy.y - uMagC.y) * (1.0 - uSag * al * pow(abs(u), 4.0) * (0.6 + 0.8 * r3));
  vec2 p = vec2(sx, sy);

  vec3 soft = (softAt(p - vec2(2.0 * sp, 0.0)) + 4.0 * softAt(p - vec2(sp, 0.0)) + 6.0 * softAt(p) +
               4.0 * softAt(p + vec2(sp, 0.0)) + softAt(p + vec2(2.0 * sp, 0.0))) * 0.0625;
  float off = uChroma * uS * sstep(0.2, 0.6, abs(aR - aL));
  // Sampled always (a texture read inside an if reads 0 under flutter_test), used only past 0.05.
  float useOff = step(0.05, off);
  float offR = softAt(p + vec2(off * foot, 0.0)).r;
  float offB = softAt(p - vec2(off * foot, 0.0)).b;
  soft.r = mix(soft.r, offR, useOff);
  soft.b = mix(soft.b, offB, useOff);
  vec3 col = mix(img(p), soft, sstep(0.0, 0.5, da));

  float lum = dot(col, vec3(0.299, 0.587, 0.114));
  vec3 straight = softAt(xy);
  float wallBoth = sstep(0.66, 0.80, lum) * sstep(0.66, 0.80, dot(straight, vec3(0.299, 0.587, 0.114)));
  col = mix(col, straight, wallBoth * 0.85 * da);
  lum = dot(col, vec3(0.299, 0.587, 0.114));
  float subject = 1.0 - sstep(0.56, 0.78, lum);
  vec3 neutral = mix(col, vec3(lum), 0.32);
  vec3 toned = max(vec3(0.012), (neutral - vec3(0.28)) * 1.5 + vec3(0.30 - 0.08 * (1.0 - sstep(0.1, 0.3, lum))));
  col = mix(col, toned, da * subject * (1.0 - sstep(0.40, 0.60, lum)));

  float flank = sstep(0.45, 1.0, abs(u));
  float sub = 0.05 + 0.95 * subject;
  col *= 1.0 - da * (0.04 + 0.26 * flank) * sub;
  col += vec3(0.05 * da * exp(-sq((u + 0.42) / 0.36)) * subject);

  float ed = (1.0 - abs(u)) * hw;
  float lam = (220.0 + 160.0 * r1) * uS;
  float ug = -0.34 + 0.30 * uLight + 0.12 * sin(6.2832 * xy.y / lam + 6.2832 * r2) + 0.10 * (vnoise(yl / 83.0, r3 * 5.0) - 0.5);
  float gs = max(uGlintW * uS, 0.05);
  float g1 = exp(-sq((u - ug) * hw / gs));
  float box = 0.30 + 0.70 * exp(-sq((yl - 250.0) / 170.0));
  float lit = (0.35 + 0.65 * r3) * (0.55 + 0.45 * vnoise(yl / 95.0 + r2 * 3.0, r1 * 9.0 + 1.0));
  float lam2 = (110.0 + 70.0 * r2) * uS;
  float ug2 = 0.80 * sin(6.2832 * xy.y / lam2 + 6.2832 * r3);
  float g2 = exp(-sq((u - ug2) * hw / gs));
  float lit2 = sstep(0.62, 0.86, vnoise(yl / 55.0 + r3 * 4.0, r2 * 7.0 + 2.0));
  float seamL = exp(-sq((ed - 1.4 * uS) / (0.5 * uS))) * sstep(0.1, -0.3, u);
  float litS = sstep(0.38, 0.78, vnoise(yl / 45.0 + r1 * 5.0, r3 * 3.0 + 4.0));
  float gl = clamp(g1 * lit * box + 0.5 * g2 * lit2 * box + 0.8 * seamL * litS * box, 0.0, 1.0);
  vec3 glintCol = vec3(0.95, 0.95, 0.98);
  col = mix(col, glintCol, gl * (0.25 + 0.75 * subject) * 0.95 * da * uSpec);
  col *= 1.0 - 0.85 * exp(-sq(ed / (uSeam * uS))) * da * (0.3 + 0.7 * subject);

  float fs = exp(-sq((a - 0.5) / 0.2)) * step(0.0, a) * step(a, 1.0);
  col = mix(col, vec3(1.0), 0.8 * fs * exp(-sq((u + 0.30) * hw / uS)) * uSpec);

  float isRun = 0.0;
  if (abs(idx - uRunRib.x) < 0.5 || abs(idx - uRunRib.y) < 0.5 || abs(idx - uRunRib.z) < 0.5) { isRun = 1.0; }
  float y0 = mix(-40.0, 470.0, clamp(uRun, 0.0, 1.0)) * uS;
  float pulse = exp(-sq((xy.y - y0) / (55.0 * uS))) * step(0.0, uRun) * sin(3.1416 * clamp(uRun, 0.0, 1.0));
  col = mix(col, glintCol, isRun * pulse * exp(-sq((u - ug) * hw / (1.1 * uS))) * 0.55 * (0.4 + 0.6 * subject) * da);
  return col;
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec3 col;
  if (uFlatMix < 0.0) {
    col = glass(xy, -1.0);
  } else {
    // Reduce Motion: no moving refraction, magnification or spring; only opacity changes.
    col = mix(glass(xy, 1.0), img(xy), clamp(uFlatMix, 0.0, 1.0));
  }
  fragColor = toSRGB(vec4(col, 1.0));
}
