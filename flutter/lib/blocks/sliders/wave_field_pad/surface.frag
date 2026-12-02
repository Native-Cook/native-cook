#include <flutter/runtime_effect.glsl>

// Swift's waveFieldPadSurface colorEffect, in design points (the canvas is scaled to the design).
// Uniforms packed into vec4s to stay far under Metal's buffer limit.
uniform vec4 U[9];
#define uPad U[0]
#define uRad U[1].x
#define uPx U[1].y
#define uPuckR U[1].z
#define uDepth U[1].w
#define uPuck U[2].xy
#define uDent U[2].zw
#define uRip0 U[3]
#define uRip1 U[4]
#define uSettle U[5].x
#define uRing U[5].y
#define uMode U[5].zw
#define uWall U[6].xy
#define uScatter U[6].zw
#define uVel U[7].xy
#define uJit U[7].z
#define uCells U[7].w
#define uSmallR U[8].x
#define uLight U[8].y
#define uAdv U[8].z

out vec4 fragColor;

const float SIG = 70.0;
const float PI = 3.14159265;

float wfp_hash2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float wfp_sdBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 wfp_ripple(vec2 p, vec4 r, vec4 pad) {
  vec3 acc = vec3(0.0);
  if (r.w <= 0.001) return acc;
  float rr = 520.0 * r.z;
  for (int i = 0; i < 5; i++) {
    vec2 o = r.xy;
    float a = r.w;
    if (i == 1) { o.x = -o.x; a *= 0.55; }
    if (i == 2) { o.x = 2.0 * pad.z - o.x; a *= 0.55; }
    if (i == 3) { o.y = -o.y; a *= 0.55; }
    if (i == 4) { o.y = 2.0 * pad.w - o.y; a *= 0.55; }
    if (i > 0 && length(o - r.xy) < 1.0) a = 0.0;
    vec2 d = p - o;
    float l = length(d) + 0.001;
    float x = (l - rr) / 12.0;
    float g = a * exp(-x * x);
    acc += vec3(d / l * g, g);
  }
  return acc;
}

vec2 wfp_warp(vec2 p, vec2 dent, float depth, vec4 rip0, vec4 rip1, vec4 pad) {
  vec2 d = p - dent;
  float e = exp(-dot(d, d) / (2.0 * SIG * SIG));
  vec2 q = p - d * (depth * 1.65 / SIG) * e;
  q -= wfp_ripple(p, rip0, pad).xy + wfp_ripple(p, rip1, pad).xy;
  return q;
}

float wfp_cov(float d, float halfW, float px) { return clamp((halfW - d) / px + 0.5, 0.0, 1.0); }

vec3 wfp_chladni(vec2 q, vec4 pad, vec2 mode) {
  vec2 uv = q / pad.zw;
  float n = mode.x;
  float m = mode.y;
  float cnu = cos(n * PI * uv.x);
  float cmv = cos(m * PI * uv.y);
  float cmu = cos(m * PI * uv.x);
  float cnv = cos(n * PI * uv.y);
  float F = cnu * cmv - cmu * cnv;
  float dFu = -n * PI * sin(n * PI * uv.x) * cmv + m * PI * sin(m * PI * uv.x) * cnv;
  float dFv = -m * PI * cnu * sin(m * PI * uv.y) + n * PI * cmu * sin(n * PI * uv.y);
  return vec3(F, dFu / pad.z, dFv / pad.w);
}

vec2 wfp_gather(vec2 q, vec4 pad, vec2 mode, float settle, float advCap) {
  vec3 c = wfp_chladni(q, pad, mode);
  float g = max(length(c.yz), 0.012);
  float d = abs(c.x) / g;
  float k = mix(1.0, 0.3, settle);
  float sh = min(d * (1.0 / k - 1.0), advCap) * smoothstep(0.006, 0.022, length(c.yz));
  return (c.x / (abs(c.x) + 0.0001)) * (c.yz / g) * sh;
}

vec2 wfp_wallHop(vec2 p, vec4 r, vec4 pad) {
  if (r.w <= 0.001) return vec2(0.0);
  vec2 wn = vec2(0.0);
  float wd = 1.0e4;
  if (abs(r.x - pad.z) < 1.0) { wn = vec2(1.0, 0.0); wd = pad.z - p.x; }
  else if (r.x < 1.0) { wn = vec2(-1.0, 0.0); wd = p.x; }
  else if (r.y < 1.0) { wn = vec2(0.0, -1.0); wd = p.y; }
  else if (abs(r.y - pad.w) < 1.0) { wn = vec2(0.0, 1.0); wd = pad.w - p.y; }
  float hk = sin(PI * clamp(r.z / 0.32, 0.0, 1.0));
  float t = dot(p - r.xy, vec2(wn.y, wn.x)) / 110.0;
  return wn * 6.0 * hk * exp(-max(wd, 0.0) / 26.0) * exp(-t * t);
}

vec4 effect(vec2 xy) {
  float W = uPad.z;
  float H = uPad.w;
  vec2 p = xy - uPad.xy;
  vec2 mid = vec2(W, H) * 0.5;

  float wy = (p.y - uPuck.y) / 56.0;
  float wx = (p.x - uPuck.x) / 56.0;
  float gy = exp(-wy * wy);
  float gx = exp(-wx * wx);
  vec2 pb = p;
  pb.x -= (p.x > W * 0.5 ? max(uWall.x, 0.0) : min(uWall.x, 0.0)) * gy;
  pb.y -= (p.y > H * 0.5 ? max(uWall.y, 0.0) : min(uWall.y, 0.0)) * gx;
  float sd = wfp_sdBox(pb - mid, mid, uRad);

  float sdS = wfp_sdBox(pb - mid - vec2(0.0, 8.0), mid, uRad);
  float shA = 0.42 * exp(-max(sdS, 0.0) / 9.0);
  if (sd > 0.5 * uPx) {
    return vec4(0.0, 0.0, 0.0, shA);
  }

  float e = 0.5;
  vec2 q = wfp_warp(p, uDent, uDepth, uRip0, uRip1, uPad);
  vec2 qx = wfp_warp(p + vec2(e, 0.0), uDent, uDepth, uRip0, uRip1, uPad);
  vec2 qy = wfp_warp(p + vec2(0.0, e), uDent, uDepth, uRip0, uRip1, uPad);
  vec2 gqx = vec2(qx.x - q.x, qy.x - q.x) / e;
  vec2 gqy = vec2(qx.y - q.y, qy.y - q.y) / e;
  float det = gqx.x * gqy.y - gqx.y * gqy.x;
  float crest = clamp((wfp_ripple(p, uRip0, uPad).z + wfp_ripple(p, uRip1, uPad).z) / 10.0, 0.0, 1.0);

  vec2 toL = uPuck - p;
  float dl = sqrt(dot(toL, toL) + 14.0 * 14.0);
  float lit = 1.0 / (1.0 + (dl / 110.0) * (dl / 110.0));
  float near = 1.0 - smoothstep(60.0, 220.0, dl);

  vec3 base = mix(vec3(0.137, 0.133, 0.153), vec3(0.133, 0.125, 0.145), 1.0 - smoothstep(0.0, 200.0, length(p - mid)));
  base += 0.012 * (1.0 - p.y / H);
  vec3 ember = vec3(1.0, 0.698, 0.353);
  vec3 warm = vec3(0.941, 0.502, 0.118);
  vec3 col = mix(base, warm, 0.22 * exp(-dot(toL, toL) / (2.0 * 80.0 * 80.0)) * uLight);
  col += (ember * 0.4 * lit + vec3(0.05)) * clamp((1.0 - det) * 1.3, -0.25, 0.4);
  col = mix(col, mix(vec3(1.0), ember, lit), 0.3 * crest);

  float pitchX = W / uCells;
  float pitchY = H / uCells;
  float gx0 = q.x / pitchX;
  float kx = floor(gx0 + 0.5);
  float sx = (gx0 - kx) * pitchX / max(length(gqx), 0.2);
  float lineX = kx * pitchX;
  float gy0 = q.y / pitchY;
  float ky = floor(gy0 + 0.5);
  float sy = (gy0 - ky) * pitchY / max(length(gqy), 0.2);
  float lineY = ky * pitchY;
  float inX = step(0.5, kx) * step(kx, uCells - 0.5);
  float inY = step(0.5, ky) * step(ky, uCells - 0.5);
  float cX = wfp_cov(abs(sx), 0.75, uPx) * inX;
  float cY = wfp_cov(abs(sy), 0.75, uPx) * inY;
  float shX = wfp_cov(abs(sx + sign(uPuck.x - lineX) * 1.1), 0.4, uPx) * inX;
  float shY = wfp_cov(abs(sy + sign(uPuck.y - lineY) * 1.1), 0.4, uPx) * inY;
  col = mix(col, col * 0.6, max(shX, shY) * 0.8);
  float nlX = 0.35 + 0.65 * abs(uPuck.x - lineX) / dl;
  float nlY = 0.35 + 0.65 * abs(uPuck.y - lineY) / dl;
  float aX = cX * (0.10 + 0.5 * lit * nlX * uLight);
  float aY = cY * (0.10 + 0.5 * lit * nlY * uLight);
  vec3 litCol = mix(vec3(1.0), ember, smoothstep(0.05, 0.3, lit * uLight));
  col = mix(col, litCol, clamp(max(aX, aY), 0.0, 1.0));

  vec2 cL = vec2(0.0, H * 0.5);
  vec2 cR = vec2(W, H * 0.5);
  float rL = length(uPuck - cL) - uPuckR;
  float rR = length(uPuck - cR) - uPuckR;
  float dLp = length(p - cL);
  float dRp = length(p - cR);
  float arcs = max(wfp_cov(abs(dLp - rL), 1.0, uPx), wfp_cov(abs(dRp - rR), 1.0, uPx)) * 0.28;
  float small = max(wfp_cov(abs(dLp - uSmallR), 1.0, uPx), wfp_cov(abs(dRp - uSmallR), 1.0, uPx)) * 0.24;
  float inside = max(step(dLp, uSmallR), step(dRp, uSmallR)) * 0.03;
  col = mix(col, vec3(1.0), inside);
  col = mix(col, mix(vec3(1.0), ember, lit * uLight), clamp(max(arcs, small) * (1.0 + lit * 1.5), 0.0, 1.0));

  vec2 rel = p - uPuck;
  float dP = length(rel) + 0.001;
  float ringR = 420.0 * (1.0 - pow(1.0 - uRing, 1.6));
  float rk = (dP - ringR) / 22.0;
  float ringFade = min(uRing / 0.06, 1.0) * (1.0 - uRing * uRing);
  float ring = uRing > 0.0 ? exp(-rk * rk) * ringFade : 0.0;
  float ek = (dP - ringR - 14.0) / 5.0;
  float edge = uRing > 0.0 ? exp(-ek * ek) * ringFade : 0.0;
  col = mix(col, ember, 0.34 * ring);
  col = mix(col, vec3(1.0, 0.86, 0.62), 0.38 * edge);
  float sp = length(uVel);
  float wake = 0.0;
  if (sp > 60.0) {
    vec2 dir = uVel / sp;
    float along = -dot(rel, dir);
    float perp = dot(rel, vec2(-dir.y, dir.x));
    float L = clamp(sp * 0.09, 0.0, 130.0);
    wake = smoothstep(uPuckR * 0.5, uPuckR + 6.0, along) * (1.0 - smoothstep(L * 0.4, L + uPuckR, along)) * exp(-perp * perp / (2.0 * 13.0 * 13.0)) * min(sp / 700.0, 1.0);
  }
  vec2 adv = wfp_gather(q, uPad, uMode, uSettle, uAdv);
  vec2 hop = wfp_wallHop(p, uRip0, uPad) + wfp_wallHop(p, uRip1, uPad);
  vec2 look = q + uScatter + adv + hop - rel / dP * 3.0 * ring;
  float Fl = wfp_chladni(look - uScatter, uPad, uMode).x;
  float bw = mix(0.9, uAdv > 0.0 ? 0.32 : 0.1, uSettle);
  float dens = clamp((0.3 / bw) * (1.0 - smoothstep(0.0, bw, abs(Fl))) + 0.5 * wake, 0.0, 1.0);
  vec2 ax = (wfp_gather(q + vec2(0.5, 0.0), uPad, uMode, uSettle, uAdv) - adv) / 0.5;
  vec2 ay = (wfp_gather(q + vec2(0.0, 0.5), uPad, uMode, uSettle, uAdv) - adv) / 0.5;
  vec2 c1 = vec2(gqx.x, gqy.x);
  vec2 c2 = vec2(gqx.y, gqy.y);
  vec2 j1 = c1 + ax * c1.x + ay * c1.y;
  vec2 j2 = c2 + ax * c2.x + ay * c2.y;
  float jd = j1.x * j2.y - j2.x * j1.y;
  float aF = abs(wfp_chladni(q, uPad, uMode).x);
  float shimK = smoothstep(0.25, 0.8, aF) * step(0.001, uAdv);
  float cell = 3.4;
  vec2 b0 = floor(look / cell);
  float speck = 0.0;
  float tone = 0.0;
  for (int iy = -1; iy <= 1; iy++) {
    for (int ix = -1; ix <= 1; ix++) {
      vec2 ci = b0 + vec2(float(ix), float(iy));
      float h = wfp_hash2(ci);
      if (h < dens) {
        vec2 jit = vec2(wfp_hash2(ci + 17.0), wfp_hash2(ci + 41.0)) * 0.6 + 0.2;
        vec2 shim = (vec2(wfp_hash2(ci + uJit * 1.37), wfp_hash2(ci + uJit * 2.11 + 5.0)) - 0.5) * 3.0 * shimK;
        vec2 ol = (ci + jit) * cell + shim - look;
        vec2 os = abs(jd) > 0.02 ? vec2(j2.y * ol.x - j2.x * ol.y, -j1.y * ol.x + j1.x * ol.y) / jd : ol;
        float c = wfp_cov(length(os), 1.0, uPx);
        if (c > speck) { speck = c; tone = wfp_hash2(ci + 7.0); }
      }
    }
  }
  vec3 gold = vec3(1.0, 0.788, 0.471);
  vec3 cream = vec3(0.965, 0.886, 0.745);
  vec3 sand = mix(cream, gold, near * (0.3 + 0.7 * uSettle));
  sand = mix(sand, ember, ring * 0.6);
  float hopLit = clamp(length(hop) / 6.0, 0.0, 1.0);
  float bright = (mix(0.62, 0.98, near) + 0.6 * ring + 0.35 * hopLit) * (0.8 + 0.2 * tone);
  float pile = 0.13 * smoothstep(1.2, 3.0, dens * min(abs(jd), 3.4)) * step(0.001, uAdv);
  col = mix(col, sand, clamp(pile * bright, 0.0, 1.0));
  col = mix(col, sand, clamp(speck * bright, 0.0, 1.0));

  float sdT = wfp_sdBox(pb - mid - vec2(0.0, 2.0), mid, uRad);
  float sdB = wfp_sdBox(pb - mid + vec2(0.0, 1.0), mid, uRad);
  col = mix(col, vec3(0.0), 0.4 * smoothstep(-1.5, 0.5, sdT));
  col = mix(col, vec3(1.0), 0.08 * smoothstep(-0.5, 0.3, sdB) * step(H * 0.5, p.y));

  float a = clamp(0.5 - sd / uPx, 0.0, 1.0);
  return vec4(col * a, a + shA * (1.0 - a));
}

void main() { fragColor = effect(FlutterFragCoord().xy); }
