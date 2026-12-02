#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// CoinPileCollect.metal (itself cpc-shaders.ts), the pile of coins in the teal tile. The Display-P3 round trip is left out.

uniform float uPx;
uniform vec4 uA[26];
uniform vec4 uB[26];
uniform sampler2D uEmb;

out vec4 fragColor;

const float PI = 3.14159265;
const vec3 LIGHT = vec3(-0.5238, -0.5926, 0.6104);
const vec3 CYAN = vec3(0.25, 0.91, 1.0);
const float uCell = 192.0;
const float uR = 35.0;
const float uH = 4.2;
const float uK = 1.0;
const vec3 uAlbA = vec3(29.0, 86.0, 102.0) / 255.0;
const vec3 uAlbB = vec3(10.0, 36.0, 45.0) / 255.0;
const vec3 uAlbRim = vec3(47.0, 124.0, 150.0) / 255.0;
const vec3 uEnvKey = vec3(0.72, 0.95, 1.0);
const vec3 uEnvBounce = vec3(0.14, 0.3, 0.8);
const vec3 uEnvRoom = vec3(0.01, 0.04, 0.06);
const vec3 uBg = vec3(30.0, 84.0, 122.0) / 255.0;
const vec2 uTile = vec2(174.0, 340.0);
const float uAmp = 1.0;
const vec4 uCoin = vec4(88.0, 54.0, 5.0, 1.0);
vec2 glslMod(vec2 x, vec2 y) { return x - y * floor(x / y); }
vec4 finish(vec3 c, float alpha) {
  vec3 o = vec3(clamp(c, vec3(0.0), vec3(1.0)));
    return vec4(o * float(alpha), float(alpha));
}
float sm(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0.0, 1.0); return k * k * (3.0 - 2.0 * k); }
float dsm(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0.0, 1.0); return 6.0 * k * (1.0 - k) / (b - a); }
float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bayer(vec2 p) { return fract(dot(floor(p * 3.0), vec2(0.7548776662, 0.5698402910))); }

// studio the satin metal reflects: a soft box up-left, a coloured bounce low-right, a dark room
vec3 envAt(vec3 r) {
  vec3 room = mix(uEnvRoom, uEnvRoom * 3.2, sm(-0.7, 0.9, r.z));
  float kb = sm(0.50, 0.93, dot(r, normalize(vec3(-0.5, -0.62, 0.6))));
  vec3 key = uEnvKey * kb * 0.95;
  float bb = sm(0.15, 0.85, dot(r, normalize(vec3(0.62, 0.5, 0.45))));
  vec3 blue = uEnvBounce * bb * 0.55;
  float rim = sm(0.2, 0.9, dot(r, normalize(vec3(0.1, -0.9, 0.3)))) * 0.25;
  return room + key + blue + (uEnvKey * 0.5 + uEnvBounce * 0.3) * rim;
}

// mesh face: hexagonal perforation. returns the height 0..1 (1 on the ridges between holes)
float meshH(vec2 q) {
  vec2 rr = vec2(1.0, 1.7320508);
  vec2 hh = rr * 0.5;
  vec2 a = glslMod(q, rr) - hh;
  vec2 b = glslMod(q - hh, rr) - hh;
  vec2 g = dot(a, a) < dot(b, b) ? a : b;
  float e = 0.5 - max(dot(abs(g), normalize(vec2(1.0, 1.7320508))), abs(g.x));
  return sm(0.04, 0.17, e);
}

// emblem ridge height from the atlas (cell index), l in pt, ext = half extent of the cell in pt
float embH(vec2 l, float cellIdx, float ext) {
  if (abs(l.x) > ext || abs(l.y) > ext) { return 0.0; }
  vec2 px = vec2((l.x / ext * 0.5 + 0.5) * uCell + cellIdx * uCell, (l.y / ext * 0.5 + 0.5) * uCell);
  return texture(uEmb, px / vec2(576.0, 192.0)).a;
}

// everything the cap of a coin looks like: returns a local normal (xy = -gradient) in .xyz, and albedo tweak in w
vec4 capSurface(vec2 l, float rho, float meshFace, float cellIdx, float emblemHalf) {
  float R = uR;
  float dep = 0.55 * uK;
  float cham = 1.15 * uK;
  float dh = dep * dsm(0.80, 0.862, rho) - cham * dsm(0.925, 1.0, rho);
  float slope = dh / R;
  float rr = max(length(l), 1e-4);
  float gx = slope * l.x / rr;
  float gy = slope * l.y / rr;
  float tweak = 0.0;
  if (rho < 0.80) {
    if (meshFace > 0.5) {
      // hexagonal mesh, ~21 cells across the face
      float k = 21.0 / (2.0 * R);
      vec2 q = l * k;
      float h0 = meshH(q);
      float e = 0.05;
      float hx = meshH(q + vec2(e, 0.0)) - meshH(q - vec2(e, 0.0));
      float hy = meshH(q + vec2(0.0, e)) - meshH(q - vec2(0.0, e));
      float amp = 0.5 * k / (2.0 * e);
      gx += hx * amp * 0.55;
      gy += hy * amp * 0.55;
      tweak = h0 - 0.55;
    } else {
      float e = 1.1;
      float step_pt = (2.0 * emblemHalf) / uCell;
      float c0 = embH(l, cellIdx, emblemHalf);
      float cx1 = embH(l + vec2(e * step_pt, 0.0), cellIdx, emblemHalf);
      float cx0 = embH(l - vec2(e * step_pt, 0.0), cellIdx, emblemHalf);
      float cy1 = embH(l + vec2(0.0, e * step_pt), cellIdx, emblemHalf);
      float cy0 = embH(l - vec2(0.0, e * step_pt), cellIdx, emblemHalf);
      float amp = 0.85 * uK / (2.0 * e * step_pt);
      gx += (cx1 - cx0) * amp;
      gy += (cy1 - cy0) * amp;
      tweak = c0;
    }
  }
  return vec4(-gx, -gy, 1.0, tweak);
}

// light a point of a coin. n world normal, v = (0,0,1); returns colour
vec3 lightIt(vec3 n, vec3 alb, float metalness, float shadow, float ao, float spec1, float spec2) {
  vec3 V = vec3(0.0, 0.0, 1.0);
  float ndl = dot(n, LIGHT);
  float dif = clamp((ndl + 0.30) / 1.30, 0.0, 1.0);
  vec3 H = normalize(LIGHT + V);
  float ndh = max(dot(n, H), 0.0);
  float sp = pow(ndh, spec1) * 1.0 + pow(ndh, spec2) * 0.10;
  float ndv = max(dot(n, V), 0.0);
  float fres = pow(1.0 - ndv, 4.0);
  vec3 r = 2.0 * dot(n, V) * n - V;
  vec3 env = envAt(r);
  vec3 f0 = alb * 0.55 + 0.05;
  vec3 refl = env * (f0 + (1.0 - f0) * fres * 0.9) * mix(0.35, 0.8, metalness);
  vec3 body = alb * (0.10 * ao + 0.50 * dif * shadow * ao) + vec3(0.010, 0.03, 0.07) * (1.0 - dif) * ao;
  vec3 col = body * (1.0 - 0.35 * metalness) + refl * ao + (uEnvKey * 0.55 + 0.1) * sp * 0.55 * shadow * ao;
  return col;
}

// the colour of one coin at one pixel. A = [x, y, z, _], B = [ax, ay, phi, _]; tHit and kind (1 cap, 2 wall) come from
// the ray test. albCap is the cap's albedo; meshFace 1 draws the hexagonal mesh, else the emblem of cell cellIdx.
vec3 coinShade(vec2 p, vec4 A, vec4 B, float tHit, float kind, float shadow, float ao, float halo, float amp,
                 float glow, vec3 albCap, float meshFace, float cellIdx) {
  float R = uR;
  float Hh = uH;
  float az = sqrt(max(1.0 - B.x * B.x - B.y * B.y, 0.0004));
  vec3 a3 = vec3(B.x, B.y, az);
  vec3 ref0 = abs(a3.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
  vec3 u0 = normalize(cross(ref0, a3));
  vec3 v0 = cross(a3, u0);
  float cs = cos(B.z);
  float sn = sin(B.z);
  vec3 uu = cs * u0 + sn * v0;
  vec3 vv = -sn * u0 + cs * v0;
  vec3 q3 = vec3(p - A.xy, tHit);
  float lu = dot(q3, uu);
  float lv = dot(q3, vv);
  vec2 l = vec2(lu, lv);
  float rr = max(length(l), 1e-4);
  float rho = rr / R;

  vec3 nW;
  vec3 alb;
  float metalness = 0.55;
  float spec1 = 34.0;
  float spec2 = 7.0;
  if (kind < 1.5) {
    vec4 cs4 = capSurface(l, rho, meshFace, cellIdx, R * 0.62);
    vec3 nl = normalize(cs4.xyz);
    nW = uu * nl.x + vv * nl.y + a3 * nl.z;
    alb = meshFace > 0.5 ? uAlbB : albCap;
    if (meshFace > 0.5) {
      alb *= 0.72 + 0.55 * clamp(cs4.w + 0.55, 0.0, 1.0);
      spec1 = 60.0;
    } else {
      alb *= 1.0 + 0.55 * cs4.w;
    }
    if (rho > 0.86) { alb = mix(alb, uAlbRim, 0.55 * sm(0.86, 0.93, rho)); }
    // a faint spun-metal grain
    float ang = atan(lv, lu);
    alb *= 0.97 + 0.03 * sin(ang * 3.0 + rho * 90.0);
  } else {
    float th = atan(lv, lu);
    float kn = th * 92.0;
    float c1 = cos(kn);
    vec2 radial = l / rr;
    vec2 tang = vec2(-radial.y, radial.x);
    vec3 nl = normalize(vec3(radial + tang * 0.30 * c1, 0.0));
    // the top edge of the wall rolls over into the cap's chamfer
    float roll = sm(Hh - 1.1 * uK, Hh, dot(q3, a3));
    nl = normalize(vec3(nl.xy, 0.0) * (1.0 - 0.55 * roll) + vec3(0.0, 0.0, 0.55 * roll));
    nW = uu * nl.x + vv * nl.y + a3 * nl.z;
    alb = uAlbRim * (0.84 + 0.16 * c1);
    metalness = 0.8;
    spec1 = 28.0;
  }
  nW = normalize(nW);
  vec3 col = lightIt(nW, alb, metalness, shadow, ao, spec1, spec2);

  // emission: the coin lights up from inside, and its neighbours catch the spill
  float rimF = 1.0 - max(nW.z, 0.0);
  float relief = clamp(dot(nW, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
  // lit from inside: the cyan follows the relief (the mark and the chamfer stay readable), a white-hot core in the middle
  vec3 emit = CYAN * (0.20 + 0.62 * relief + 0.42 * rimF) + vec3(0.55, 0.95, 1.0) * 0.34 * pow(max(nW.z, 0.0), 5.0);
  col = mix(col, emit, clamp(glow, 0.0, 1.0) * 0.82);
  col += CYAN * halo * 0.09 * amp * (1.0 - glow);
  return col;
}


vec4 renderPile(vec2 p) {
  float R = uR;
  float Hh = uH;
  float zBest = -1e4;
  int bi = -1;
  vec4 bA = vec4(0.0);
  vec4 bB = vec4(0.0, 0.0, 0.0, 1.0);
  float tBest = 0.0;
  float kindBest = 0.0;
  float edgeBest = 1.0;
  float dith = bayer(p / max(uPx, 1e-4));
  for (int i = 0; i < 26; i++) {
    vec4 A = uA[i];
    vec4 B = uB[i];
    if (B.w < 0.02) { continue; }
    if (B.w < 0.999 && B.w < dith) { continue; }
    vec2 d = p - A.xy;
    float d2 = dot(d, d);
    float rb = R + Hh;
    if (d2 > rb * rb) { continue; }
    float az = sqrt(max(1.0 - B.x * B.x - B.y * B.y, 0.0004));
    float s0 = B.x * d.x + B.y * d.y;
    float tCap = (Hh - s0) / az;
    float tHit = -1e4;
    float kind = 0.0;
    float edge = 1.0;
    float inCap = R * R - (d2 + tCap * tCap - Hh * Hh);
    if (inCap >= 0.0) { tHit = tCap; kind = 1.0; edge = inCap / (2.0 * R); }
    float a2 = 1.0 - az * az;
    if (a2 > 0.003) {
      float bq = s0 * az;
      float cq = d2 - s0 * s0 - R * R;
      float disc = bq * bq - a2 * cq;
      if (disc >= 0.0) {
        float tS = (bq + sqrt(disc)) / a2;
        float sS = s0 + az * tS;
        if (abs(sS) <= Hh && tS > tHit) { tHit = tS; kind = 2.0; edge = sqrt(disc) / 4.0; }
      }
    }
    if (kind > 0.0) {
      float zh = A.z + tHit;
      if (zh > zBest) { zBest = zh; bi = i; bA = A; bB = B; tBest = tHit; kindBest = kind; edgeBest = edge; }
    }
  }

  // light pool + shadows that every coin throws on what is under it (the tile floor, or another coin)
  float zp = bi >= 0 ? zBest : 0.0;
  float shadow = 1.0;
  float occ = 0.0;
  float halo = 0.0;
  for (int j = 0; j < 26; j++) {
    vec4 A = uA[j];
    vec4 B = uB[j];
    if (B.w < 0.02) { continue; }
    if (j == bi) { continue; }
    float azj = sqrt(max(1.0 - B.x * B.x - B.y * B.y, 0.0004));
    float rj = R * (0.60 + 0.40 * azj);
    float topj = A.z + Hh + R * sqrt(B.x * B.x + B.y * B.y) * 0.5;
    float dz = topj - zp;
    float glow = A.w - 2.0 * step(1.5, A.w);
    if (dz > 0.5) {
      vec2 q = p + LIGHT.xy * (dz / LIGHT.z);
      float dq = length(q - A.xy);
      float pen = 1.2 + 0.30 * dz;
      shadow *= 1.0 - 0.82 * (1.0 - sm(rj - pen, rj + pen, dq)) * B.w;
      float dc = length(p - A.xy);
      occ += (1.0 - sm(rj * 0.55, rj * 1.25, dc)) * sm(0.0, 7.0, dz) * 0.5 * B.w;
    }
    float dh2 = length(p - A.xy);
    halo += glow * exp(-max(dh2 - rj * 0.6, 0.0) / (R * 0.55));
  }
  float ao = clamp(1.0 - occ * 0.55, 0.35, 1.0);

  vec3 floorCol = uBg * (1.0 + 0.10 * (p.y / uTile.y - 0.5));
  floorCol *= mix(0.42, 1.0, shadow) * mix(0.55, 1.0, ao);
  floorCol += CYAN * halo * 0.11 * uAmp;
  // a hair of grain so the flat teal does not band
  floorCol += (hash21(p / max(uPx, 1e-4)) - 0.5) * (2.2 / 255.0);
  if (bi < 0) { return finish(floorCol, 1.0); }

  vec4 A = bA;
  vec4 B = bB;
  float face = step(1.5, A.w);
  float glow = A.w - 2.0 * face;
  vec3 col = coinShade(p, A, B, tBest, kindBest, shadow, ao, halo, uAmp, glow, uAlbA, face, 0.0);
  // coverage of the silhouette against the floor (the pile's own coin-on-coin edges carry a rim and a shadow)
  float cov = clamp(edgeBest / max(uPx * 0.9, 1e-4) + 0.5, 0.0, 1.0);
  col = mix(floorCol, col, cov);
  return finish(col, 1.0);
}



void main() { fragColor = renderPile(FlutterFragCoord().xy); }
