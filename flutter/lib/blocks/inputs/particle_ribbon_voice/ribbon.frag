#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The ribbon of Particle Ribbon Voice (the Kotlin AGSL / Swift Metal shader, the same maths): a sheet of
// particles that twists along its length, found by inverting each column's quantile function, with
// out-of-focus discs, the string of beads along the lower edge and the bloom. Uniforms are packed into
// one vec4 array (Metal's buffer limit); the loops over pulses, windows and bumps are unrolled so every
// uniform index is a literal. The Display-P3 round trip of the sources is an identity and is left out.

uniform vec4 U[26];

#define uRes U[0].xy
#define uS U[0].z
#define uOY U[0].w
#define uPh U[1].x
#define uLine U[2]
#define uSheet U[3]
#define uTwA U[4]
#define uTwB U[5]
#define uThink U[6]
#define uOpt U[21]
#define uExtra U[22]
#define uC0 U[23].xyz
#define uC1 U[24].xyz
#define uC2 U[25].xyz

out vec4 fragColor;

const float TAU = 6.2831853;

float sq(float x) { return x * x; }

float h11(float p) {
  p = fract(p * 0.1031);
  p *= p + 33.33;
  p *= p + p;
  return fract(p);
}
float h21(vec2 p) {
  vec3 q = fract(vec3(p.x, p.y, p.x) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float vn(float x) {
  float i = floor(x);
  float f = fract(x);
  f = f * f * (3.0 - 2.0 * f);
  return mix(h11(i), h11(i + 1.0), f);
}

float winShape(float ad, float h) {
  return 1.0 - smoothstep(h, h + 46.0, ad);
}

float pulTerm(float u, vec4 p) {
  float x = (u - p.x) / max(p.z, 1.0);
  return p.y * exp(-x * x);
}

float winTwist(float a, float u, vec4 f) {
  float d = u - f.x;
  float ad = abs(d);
  float s = f.y * winShape(ad, f.w);
  float psi = f.z + 1.5707963 * (d >= 0.0 ? 1.0 : -1.0) * pow(min(ad / max(f.w, 1.0), 1.0), 2.4);
  return mix(a, psi, s);
}

// the twist angle along the ribbon
float twistAt(float u) {
  float a = uTwA.x * sin(TAU * u / uTwA.y + uTwA.z) + uTwA.w * ((u - 200.0) / 402.0);
  a += uTwB.x * exp(-sq(u / uTwB.z)) + uTwB.y * exp(-sq((402.0 - u) / uTwB.z));
  a += uThink.x * (u - uThink.y) * uThink.z;
  a += pulTerm(u, U[7]);
  a += pulTerm(u, U[8]);
  a += pulTerm(u, U[9]);
  a += pulTerm(u, U[10]);
  a += pulTerm(u, U[11]);
  a += pulTerm(u, U[12]);
  a += pulTerm(u, U[13]);
  a += pulTerm(u, U[14]);
  a = winTwist(a, u, U[15]);
  a = winTwist(a, u, U[16]);
  return a;
}

float bumpTerm(float u, vec4 bp) {
  float bd = (u - bp.x) / max(bp.z, 1.0);
  return bp.y * exp(-bd * bd);
}

float winPull(float y, float u, vec4 f, vec4 b) {
  float s = f.y * winShape(abs(u - f.x), f.w);
  float pull = b.z * (b.x - y);
  return y + s * pull / (1.0 + abs(pull) / 34.0);
}

float lineAt(float u) {
  float y = uLine.x + uLine.y * cos(TAU * (u / uLine.z - uLine.w));
  y += bumpTerm(u, U[19]);
  y += bumpTerm(u, U[20]);
  y = winPull(y, u, U[15], U[17]);
  y = winPull(y, u, U[16], U[18]);
  return y;
}

float widthAt(float u) {
  float wd = uSheet.x;
  wd += U[15].y * winShape(abs(u - U[15].x), U[15].w) * U[17].y;
  wd += U[16].y * winShape(abs(u - U[16].x), U[16].w) * U[18].y;
  return wd;
}

vec3 rampAt(float u) {
  vec3 c = mix(uC0, uC1, smoothstep(0.30, 0.47, u));
  return mix(c, uC2, smoothstep(0.49, 0.66, u));
}

const float MU = 0.42;

// the line's profile across the sheet: a crisp edge, an exponential body (scale L) toward the dust, a soft outside
float lineProfile(float t, float L, float sg) {
  float pa = (t >= 0.0 ? exp(-t / L) : exp(-sq(t / sg) * 0.5)) / (L + 1.25 * sg);
  float pg = 0.3989 / sg * exp(-sq(t - L) / (2.0 * sg * sg));
  return mix(pa, pg, 1.0 - smoothstep(0.25 * sg, 1.5 * sg, L));
}

float flowN(float x, float y, float tph, float k) {
  return sin(0.037 * x + 0.029 * y + tph * k + 0.6 * sin(0.021 * y - tph)) + 0.7 * sin(0.017 * x - 0.043 * y - 2.0 * tph * k + 1.3);
}

vec4 effect(vec2 fc) {
  vec2 q = fc / uS;
  float x = q.x;
  float y = q.y + uOY;
  float tph = TAU * uPh;

  float ph0 = twistAt(x);
  float cp0 = cos(ph0);
  float c0 = lineAt(x);
  float sc0 = widthAt(x) * cp0;
  float sg0 = sc0 >= 0.0 ? 1.0 : -1.0;
  float t0 = (c0 + sc0 - y) * sg0;

  // stateless fringe: a flow that loosens the dust (not the edge); whole cycles per loop
  float loose = uOpt.y * smoothstep(3.0, 28.0, t0) * smoothstep(0.0, 10.0, abs(sc0));
  float fx = sin(0.036 * x + 0.022 * y + tph) + 0.6 * sin(0.014 * x - 0.043 * y - 2.0 * tph + 1.3);
  float fy = sin(0.033 * x - 0.026 * y + 2.0 * tph + 0.7) + 0.6 * sin(-0.016 * x - 0.037 * y + tph + 2.1);
  x += loose * 6.0 * fx;
  y += loose * 6.0 * fy;

  vec3 hdr = vec3(0.0);
  vec3 colX = rampAt(x / 402.0);
  float cc = lineAt(x);
  float sc = widthAt(x) * cos(twistAt(x));
  float sg = sc >= 0.0 ? 1.0 : -1.0;
  float t = (cc + sc - y) * sg;
  float L = MU * abs(sc);
  float sgF = 2.1;
  bool inBand = (t > -12.0) && (t < 9.0 * L + 60.0);

  // ---- sparks: 1 pt columns, strata each ----
  float nA = 11.0;
  float r0 = 0.85;
  vec3 dcol = vec3(0.0);
  if (inBand) {
    for (int a = -1; a <= 1; a++) {
      float jc = floor(x) + float(a);
      float xj = jc + 0.5;
      float phj = twistAt(xj);
      float cpj = cos(phj);
      float spj = sin(phj);
      float cj = lineAt(xj);
      float cd = lineAt(xj + 0.5) - lineAt(xj - 0.5);
      float wj = widthAt(xj);
      float scj = wj * cpj;
      float estar = (cj + scj - y) * scj / (scj * scj + sgF * sgF);
      float pstar = 1.0 - exp(-max(estar, 0.0) / MU);
      float kstar = floor(nA * pstar);
      for (int b = -1; b <= 1; b++) {
        float kk = clamp(kstar + float(b), 0.0, nA - 1.0);
        float h1 = h21(vec2(jc, kk));
        float h2 = h21(vec2(jc + 311.0, kk + 17.0));
        float h3 = h21(vec2(jc + 57.0, kk + 91.0));
        float h4 = h21(vec2(jc + 713.0, kk + 5.0));
        float pk = (kk + 0.12 + 0.76 * h1) / nA;
        float e = -MU * log(1.0 - pk);
        float xk = xj + (h2 - 0.5);
        float yk = cj + cd * (xk - xj) + scj - scj * e + (h3 - 0.5) * 2.0 * sgF;
        float zk = wj * spj * (e - 1.0);
        float rk = r0 + 0.012 * abs(zk);
        float dd = length(vec2(x - xk, y - yk));
        float prof = exp(-sq(dd / rk) * 1.8);
        float tws = 0.65 + 0.35 * sin(TAU * (floor(2.0 + 4.0 * h3) * uPh + h1));
        float amp = (0.34 * (0.3 + 0.7 * h4) + (h4 > 0.86 ? 1.7 : 0.0)) * sq(r0 / rk) * tws;
        dcol += rampAt(xk / 402.0) * amp * prof;
      }
    }
  }
  // analytic density at this pixel once many particles would overlap
  float rho = nA * lineProfile(t, max(L, 0.02), sgF);
  float cover = rho * 3.1416 * 0.55 * r0 * r0;
  float wA = smoothstep(0.7, 2.2, cover);
  float meanAmp = 0.34 * 0.65 + 0.14 * 1.7;
  float boost = 1.0 + 3.0 * (1.0 - smoothstep(1.5, 12.0, L));
  hdr += mix(dcol, colX * (rho * meanAmp * 0.52), wA) * (1.0 + 0.6 * (boost - 1.0));

  // ---- out-of-focus discs: 6 pt columns, from the lower edge up ----
  float nB = 10.0;
  if (inBand) {
    for (int a2 = -1; a2 <= 1; a2++) {
      float jc = floor(x / 6.0) + float(a2);
      float xj = jc * 6.0 + 3.0;
      float phj = twistAt(xj);
      float cpj = cos(phj);
      float spj = sin(phj);
      float cj = lineAt(xj);
      float cd = (lineAt(xj + 3.0) - lineAt(xj - 3.0)) / 6.0;
      float wj = widthAt(xj);
      float scj = wj * cpj;
      float vstar = (cj - y) * scj / (scj * scj + 6.76);
      float pstar = 1.0 / (1.0 + exp(-((vstar + 1.0) - 1.05) / 0.3));
      float kstar = floor(nB * pstar);
      for (int b2 = -2; b2 <= 2; b2++) {
        float kk = clamp(kstar + float(b2), 0.0, nB - 1.0);
        float h1 = h21(vec2(jc + 1000.0, kk));
        float h2 = h21(vec2(jc + 1311.0, kk + 17.0));
        float h3 = h21(vec2(jc + 1057.0, kk + 91.0));
        float pk = (kk + 0.12 + 0.76 * h1) / nB;
        float v = max(-1.0 + 1.05 + 0.3 * log(pk / (1.0 - pk)), -0.85);
        float xk = xj + (h2 - 0.5) * 6.0;
        float yk = cj + cd * (xk - xj) - scj * v;
        float zk = wj * spj * v;
        float rk = 1.8 + 3.8 * h3 * h3 + 0.03 * abs(zk);
        float dd = length(vec2(x - xk, y - yk));
        float disc = exp(-sq(dd / rk) * 1.7) + 0.18 * exp(-sq((dd - 0.8 * rk) / (0.3 * rk)));
        float clump = 0.08 + 1.8 * smoothstep(-0.3, 1.3, flowN(xk, yk, tph, 1.0));
        float amp = 0.6 * sq(2.6 / rk) * uOpt.x * (0.4 + h1) * clump * (0.6 + 1.5 * smoothstep(0.2, 0.55, xk / 402.0));
        hdr += rampAt(xk / 402.0) * amp * disc;
      }
    }
  }

  // ---- the lower edge: a string of beads ----
  float beads = 0.3 + 1.7 * sq(vn(x / 2.6 + 11.0));
  hdr += colX * lineProfile(t, 1.0 + 0.07 * abs(sc), 0.9) * beads * 4.5 * boost;

  // ---- bloom: the same density, widened ----
  float kc = smoothstep(0.0, 8.0, abs(sc));
  hdr += colX * (lineProfile(t, L + 1.5 * kc, 6.0) * 0.55 + lineProfile(t, L * 1.5 + 6.0 * kc, 18.0) * 1.1) * uSheet.w * (1.0 + 0.35 * (boost - 1.0));

  hdr *= uSheet.z * (1.0 + 0.5 * uExtra.x * (1.0 - 2.0 * q.x / 402.0)) * smoothstep(2.0, 30.0, q.x) * (1.0 - smoothstep(372.0, 400.0, q.x));
  vec3 lit = 1.0 - exp(-hdr * (1.0 + uOpt.w));
  float stripH = uRes.y / uS;
  lit *= smoothstep(0.0, 14.0, q.y) * (1.0 - smoothstep(stripH - 14.0, stripH, q.y));
  vec3 bg = vec3(uExtra.y, uExtra.z, uExtra.w);
  vec3 outc = bg + (1.0 - bg) * lit;
  float dith = (h21(fc) - 0.5) / 255.0 * smoothstep(0.0, 0.01, max(lit.r, max(lit.g, lit.b)));
  return vec4(outc + dith, 1.0);
}

void main() {
  fragColor = effect(FlutterFragCoord().xy);
}
