#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 uview;
uniform vec4 uanchor;
uniform vec4 ubulb;
uniform vec4 uglow;
uniform vec4 ulight;
uniform vec4 uaccent;
uniform vec4 uarc;
uniform vec4 ucard;
uniform vec4 uchips;
uniform vec4 umisc;
const float TAU = 6.2831853;
const float PI = 3.14159265;
// the bulb, in R, down from the socket's top
const float Y_SOCKET = 0.5;
const float Y_NECK = 1.12;
const float Y_GLOBE = 2.74;
const float Y_TOP = 2.16;     // the cage's top ring of hooks
const float Y_BOT = 2.98;     // its bottom ring
const float R_TOP = 0.27;
const float R_BOT = 0.43;
const float R_FIL = 0.012;
const float R_WIRE = 0.0065;
const float GLASS = 0.022;    // the envelope's thickness

float sstep(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0.0, 1.0); return k * k * (3.0 - 2.0 * k); }
float sq(float v) { return v * v; }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

float seg2(vec2 p, vec2 a, vec2 b) {
  vec2 pa = p - a; vec2 ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
float smin(float a, float b, float k) {
  float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}
float sdRound(vec2 p, vec4 r, float rad) {
  vec2 c = r.xy + r.zw * 0.5;
  vec2 q = abs(p - c) - r.zw * 0.5 + vec2(rad);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rad;
}

/* ------------------------------------------------------------------ the page and the light on it */

vec3 pageBase(vec2 p) {
  // the pin's page, #262630, a touch warmer towards the top left
  vec3 c = vec3(0.149, 0.149, 0.188);
  float ty = 1.0 - sstep(0.0, 0.5, p.y / uview.y);
  float tx = 1.0 - sstep(0.0, 0.8, p.x / uview.x);
  c = mix(c, vec3(0.173, 0.149, 0.188), ty * tx * 0.8);
  return lin(c);
}

vec2 filamentAt() {
  float R = uanchor.z;
  return ubulb.xy + vec2(sin(ubulb.z), cos(ubulb.z)) * 2.55 * R;
}

// the light falling on the page (and on anything flat on it) at p
float irradiance(vec2 p) {
  float R = uanchor.z;
  float zl = uanchor.w;
  vec2 d = p - filamentAt();
  float d2 = dot(d, d);
  float e = zl * zl * zl / pow(d2 + zl * zl, 1.5);
  // the socket shades the light upwards a little
  float up = sstep(0.5, -1.0, d.y / max(sqrt(d2), 1.0));
  return e * (1.0 - 0.3 * up) + 0.035 * exp(-sqrt(d2) / (6.0 * R));
}

vec3 pageLit(vec2 p) {
  vec3 L = ulight.xyz * uglow.z;
  return pageBase(p) + L * 0.075 * irradiance(p);
}

// what the glass and the brass reflect when they look back at the page: the page and the app on it
vec3 pageSeen(vec2 p) {
  vec3 c = pageLit(p);
  vec3 L = ulight.xyz * uglow.z * irradiance(p);
  if (sdRound(p, ucard, 24.0) < 0.0) { c = lin(vec3(0.239, 0.22, 0.247)) * (1.0 + 2.0 * L); }
  vec4 chip = vec4(0.0, uchips.z, uchips.w, umisc.x);
  if (sdRound(p, vec4(uchips.x, chip.yzw), 16.0) < 0.0 || sdRound(p, vec4(uchips.y, chip.yzw), 16.0) < 0.0) {
    c = lin(vec3(0.169, 0.165, 0.196)) * (1.0 + 2.0 * L);
  }
  // the dial's band glows in the accent colour, its disc is white
  vec2 q = p - uarc.xy;
  float rm = (uarc.z + uarc.w) * 0.5;
  float bw = (uarc.z - uarc.w) * 0.5;
  float band = 1e5;
  if (q.y < 0.0) { band = abs(length(q) - rm) - bw; } else { band = length(vec2(abs(abs(q.x) - rm), max(q.y - umisc.z, 0.0))) - bw; }
  c += uaccent.xyz * ulight.w * 1.6 * (1.0 - sstep(-1.0, 1.0, band)) + uaccent.xyz * ulight.w * 0.25 * exp(-max(band, 0.0) / 14.0);
  if (length(q - vec2(0.0, -12.0)) < umisc.y) { c = vec3(0.85); }
  return c;
}

// the room in front of the screen: dark, a tall soft window up on the left, a cool fill on the right
vec3 roomFront(vec3 r, float hi) {
  // a dim warm room: brighter overhead, a soft floor bounce
  vec3 c = mix(lin(vec3(0.1, 0.095, 0.11)), lin(vec3(0.34, 0.31, 0.32)), sstep(0.3, -0.8, r.y));
  vec3 k = normalize(vec3(-0.46, -0.62, 0.64));
  vec3 u = normalize(cross(k, vec3(0.0, 1.0, 0.0)));
  vec3 v = cross(u, k);
  vec2 a = vec2(dot(r, u), dot(r, v)) / max(dot(r, k), 0.05);
  float win = (1.0 - sstep(0.15, 0.2, abs(a.x))) * (1.0 - sstep(0.27, 0.33, abs(a.y))) * step(0.0, dot(r, k));
  // a tall window in two panes
  c += vec3(1.0, 0.97, 0.93) * 16.0 * hi * win * sstep(0.012, 0.03, abs(a.x));
  // a broad soft glow round it, and a cool fill on the right
  c += lin(vec3(0.5, 0.48, 0.5)) * 0.6 * sstep(0.7, 0.97, dot(r, k));
  vec3 f = normalize(vec3(0.85, -0.05, 0.52));
  c += lin(vec3(0.45, 0.5, 0.62)) * 1.2 * sstep(0.88, 0.99, dot(r, f));
  return c;
}

vec3 env(vec3 o, vec3 r, float hi) {
  if (r.z < -0.02) {
    float t = -o.z / r.z;
    return pageSeen(o.xy + r.xy * t);
  }
  return roomFront(r, hi);
}

/* ------------------------------------------------------------------ the cord */

float cordDist(vec2 p) {
  vec2 a = uanchor.xy;
  vec2 b = ubulb.xy;
  vec2 c = (a + b) * 0.5 + vec2(0.0, uglow.x * 2.0);
  float dmin = 1e5;
  vec2 prev = a;
  for (int i = 1; i <= 10; i++) {
    float t = float(i) / 10.0;
    vec2 q = mix(mix(a, c, t), mix(c, b, t), t);
    dmin = min(dmin, seg2(p, prev, q));
    prev = q;
  }
  return dmin;
}

/* ------------------------------------------------------------------ the bulb, in its own frame (R) */

float glassProfile(float r, float y) {
  float sph = length(vec2(r, y - Y_GLOBE)) - 1.0;
  float neck = seg2(vec2(r, y), vec2(0.0, Y_NECK), vec2(0.0, Y_GLOBE - 0.5)) - 0.3;
  return max(smin(sph, neck, 0.45), Y_NECK - 0.02 - y);
}
float glassSdf(vec3 p) { return glassProfile(length(p.xz), p.y); }
vec3 glassNormal(vec3 p) {
  float r = max(length(p.xz), 1e-4);
  float e = 0.002;
  float gr = glassProfile(r + e, p.y) - glassProfile(r - e, p.y);
  float gy = glassProfile(r, p.y + e) - glassProfile(r, p.y - e);
  return normalize(vec3(gr * p.x / r, gy, gr * p.z / r));
}

// the socket (0) and the threaded cap (1): x distance, y material
vec2 metalSdf(vec3 p) {
  float r = length(p.xz);
  float a = atan(p.z, p.x);
  float rs = 0.4;
  rs += 0.007 * sstep(0.09, 0.1, p.y) * (1.0 - sstep(0.19, 0.2, p.y)) * abs(sin(a * 28.0));
  rs -= 0.014 * (exp(-sq((p.y - 0.33) / 0.012)) + exp(-sq((p.y - 0.42) / 0.012)));
  vec2 qs = vec2(r - (rs - 0.06), abs(p.y - 0.25) - 0.19);
  float socket = length(max(qs, vec2(0.0))) + min(max(qs.x, qs.y), 0.0) - 0.06;
  float th = 1.0 - abs(fract((p.y - Y_SOCKET) * 9.0 + a / TAU) * 2.0 - 1.0);
  float rc = 0.322 + 0.026 * sstep(0.12, 0.88, th);
  vec2 qc = vec2(r - rc, abs(p.y - 0.81) - 0.31);
  float cap = length(max(qc, vec2(0.0))) + min(max(qc.x, qc.y), 0.0);
  if (socket < cap) { return vec2(socket, 0.0); }
  return vec2(cap, 1.0);
}
vec3 metalNormal(vec3 p) {
  float e = 0.0025;
  vec3 k1 = vec3(1.0, -1.0, -1.0); vec3 k2 = vec3(-1.0, -1.0, 1.0); vec3 k3 = vec3(-1.0, 1.0, -1.0); vec3 k4 = vec3(1.0, 1.0, 1.0);
  return normalize(k1 * metalSdf(p + k1 * e).x + k2 * metalSdf(p + k2 * e).x + k3 * metalSdf(p + k3 * e).x + k4 * metalSdf(p + k4 * e).x);
}

// the closest approach of a ray (o + t d, |d| = 1) to the segment a-b: (distance, t)
vec2 raySeg(vec3 o, vec3 dir, vec3 a, vec3 b) {
  vec3 ba = b - a; vec3 oa = o - a;
  float dd = dot(dir, ba); float bb = dot(ba, ba);
  float od = dot(oa, dir); float ob = dot(oa, ba);
  float u = clamp((ob - od * dd) / max(bb - dd * dd, 1e-6), 0.0, 1.0);
  float t = u * dd - od;
  return vec2(length(oa + dir * t - ba * u), t);
}
vec3 hookTop(int i) { float a = float(i) * TAU / 8.0; return vec3(R_TOP * cos(a), Y_TOP, R_TOP * sin(a)); }
vec3 hookBot(int i) { float a = (float(i) + 0.5) * TAU / 8.0; return vec3(R_BOT * cos(a), Y_BOT, R_BOT * sin(a)); }
vec3 strandA(int k) { if ((k - (k / 2) * 2) == 0) { return hookTop(k / 2); } return hookBot(k / 2); }
vec3 strandB(int k) { if ((k - (k / 2) * 2) == 0) { return hookBot(k / 2); } return hookTop((k / 2 + 1) - ((k / 2 + 1) / 8) * 8); }

struct Inside { vec3 col; float hit; };

// what a ray sees between t0 and t1 inside the globe: strands, wires, stem, and the glow round them
Inside inside(vec3 o, vec3 dir, float t0, float t1, float E, vec3 Lc, float lum) {
  float tHit = t1;
  int kind = 0;
  float glow = 0.0;
  float near = 1e5;
  for (int k = 0; k < 16; k++) {
    vec2 h = raySeg(o, dir, strandA(k), strandB(k));
    if (h.y > t0 && h.y < t1) {
      glow += exp(-h.x / 0.035);
      if (h.x < R_FIL && h.y < tHit) { tHit = h.y; kind = 1; near = h.x; }
    }
  }
  for (int i = 0; i < 8; i++) {
    float a = float(i) * TAU / 8.0;
    float b = (float(i) + 0.5) * TAU / 8.0;
    vec2 w1 = raySeg(o, dir, vec3(0.05 * cos(a), Y_TOP - 0.03, 0.05 * sin(a)), hookTop(i));
    if (w1.x < R_WIRE && w1.y > t0 && w1.y < tHit) { tHit = w1.y; kind = 2; }
    vec2 w2 = raySeg(o, dir, vec3(0.05 * cos(b), Y_BOT + 0.02, 0.05 * sin(b)), hookBot(i));
    if (w2.x < R_WIRE && w2.y > t0 && w2.y < tHit) { tHit = w2.y; kind = 2; }
  }
  vec3 col = vec3(0.0);
  if (kind == 1) {
    // the strand's core: white-hot in its middle when hot
    float core = 1.0 - near / R_FIL;
    col = mix(Lc, vec3(1.0, 0.96, 0.9), 0.45 * uglow.y * core) * E * (0.55 + 0.45 * core);
  } else if (kind == 2) {
    vec3 pw = o + dir * tHit;
    float hot = exp(-abs(pw.y - (Y_TOP + Y_BOT) * 0.5) * 1.5);
    col = lin(vec3(0.22, 0.2, 0.19)) * 0.25 + Lc * (0.4 * lum + 0.05 * E) * hot;
  }
  // the glass stem in the middle, from the neck to the bottom ring: bright along its edges
  vec2 st = raySeg(o, dir, vec3(0.0, 1.32, 0.0), vec3(0.0, Y_BOT + 0.04, 0.0));
  if (st.x < 0.045 && st.y > t0 && st.y < tHit) {
    float c = sqrt(max(1.0 - sq(st.x / 0.045), 0.0));
    float fr = 0.04 + 0.96 * pow(1.0 - c, 5.0);
    col = col * (1.0 - 0.3 * fr) + (Lc * (0.06 * E + 0.6 * lum) + vec3(0.2)) * fr;
  }
  col += Lc * E * glow * 0.012;
  Inside r;
  r.col = col;
  r.hit = (kind != 0 ? 1.0 : 0.0);
  return r;
}

// the filament mirrored in the inner face of the glass
vec3 mirrored(vec3 o, vec3 dir, float E, vec3 Lc) {
  float md = 1e5;
  for (int k = 0; k < 16; k++) {
    vec2 h = raySeg(o, dir, strandA(k), strandB(k));
    if (h.y > 0.01) { md = min(md, h.x); }
  }
  return Lc * E * (0.7 * (1.0 - sstep(R_FIL * 0.6, R_FIL * 2.0, md)) + 0.05 * exp(-md / 0.05));
}

struct Hit { vec3 col; float a; };

Hit bulb(vec2 p) {
  Hit result;
  result.col = vec3(0.0);
  result.a = 0.0;
  float R = uanchor.z;
  float zl = uanchor.w;
  float tilt = ubulb.z;
  float ct = cos(tilt); float st = sin(tilt);
  vec2 axis2 = vec2(st, ct);
  vec2 side2 = vec2(ct, -st);
  vec2 lp = p - ubulb.xy;
  float lx = dot(lp, side2) / R;
  float ly = dot(lp, axis2) / R;
  if (abs(lx) > 1.12 || ly < -0.05 || ly > 3.82) { return result; }

  // world: x right, y down, z towards the viewer; the bulb hangs zl in front of the page
  float cb = cos(ubulb.w); float sb = sin(ubulb.w);
  vec3 axis = vec3(axis2, 0.0);
  vec3 side = vec3(side2, 0.0) * cb + vec3(0.0, 0.0, 1.0) * sb;
  vec3 fwd = vec3(side2, 0.0) * -sb + vec3(0.0, 0.0, 1.0) * cb;
  vec3 H = vec3(ubulb.xy, zl);
  vec3 centre = H + axis * Y_GLOBE * R;
  float D = 14.0 * R;
  vec3 row = vec3(centre.xy, centre.z + D);
  vec3 rdw = normalize(vec3(p - centre.xy, -D));
  vec3 toL = row - H;
  vec3 o = vec3(dot(toL, side), dot(toL, axis), dot(toL, fwd)) / R;
  vec3 dir = normalize(vec3(dot(rdw, side), dot(rdw, axis), dot(rdw, fwd)));
  // the bounding cylinder round the axis
  float qa = dir.x * dir.x + dir.z * dir.z;
  float qb = 2.0 * (o.x * dir.x + o.z * dir.z);
  float qc = o.x * o.x + o.z * o.z - 1.1 * 1.1;
  float disc = qb * qb - 4.0 * qa * qc;
  if (disc < 0.0) { return result; }
  float sd = sqrt(disc);
  float t = max((-qb - sd) / (2.0 * qa), 0.0);
  float tEnd = (-qb + sd) / (2.0 * qa);
  float mat = -1.0;
  float md = 0.0;
  for (int i = 0; i < 48; i++) {
    vec3 q = o + dir * t;
    vec2 m = metalSdf(q);
    float g = glassSdf(q);
    float dist = min(m.x, g);
    if (dist < 0.0012) { if (m.x < g) { mat = m.y; } else { mat = 2.0; } md = dist; break; }
    t += max(dist * 0.8, 0.0015);
    if (t > tEnd) { break; }
  }
  if (mat < 0.0) { return result; }

  mat3 toWorld = mat3(side, axis, fwd);
  vec3 q = o + dir * t;
  vec3 qw = H + toWorld * (q * R);
  vec3 Lc = ulight.xyz;
  float lum = uglow.z;
  float E = uglow.w;
  vec3 fil = vec3(0.0, 2.55, 0.0);
  result.a = 1.0;
  if (mat < 1.5) {
    // brass: the cap bright and new, the socket aged; lit by the filament below through the neck
    vec3 n = metalNormal(q);
    vec3 nw = toWorld * n;
    vec3 v = -rdw;
    vec3 F0 = (mat > 0.5 ? lin(vec3(0.98, 0.8, 0.5)) : lin(vec3(0.62, 0.46, 0.3)));
    vec3 fr = F0 + (vec3(1.0) - F0) * pow(1.0 - max(dot(nw, v), 0.0), 5.0);
    vec3 rw = reflect(rdw, nw);
    vec3 c = env(qw, rw, 1.0) * fr;
    vec3 toF = fil - q;
    vec3 lf = normalize(toF);
    float att = 1.0 / (1.0 + sq(length(toF) * 0.9));
    float diff = max(dot(n, lf), 0.0);
    float spec = pow(max(dot(reflect(-lf, n), normalize(vec3(dot(v, side), dot(v, axis), dot(v, fwd)))), 0.0), 30.0);
    c += F0 * Lc * (0.03 * E + 0.6 * lum) * diff * att + Lc * (0.04 * E + 0.6 * lum) * spec * att;
    // the threads' grooves stay dark
    c *= 0.72 + 0.28 * sstep(0.0, 0.02, metalSdf(q + n * 0.02).x);
    result.col = c;
    return result;
  }

  // glass: reflect the room, see in, see the far side
  vec3 n1 = glassNormal(q);
  vec3 n1w = toWorld * n1;
  float cos1 = abs(dot(n1w, rdw));
  float F1 = 0.04 + 0.96 * pow(1.0 - cos1, 5.0);
  vec3 refl = env(qw, reflect(rdw, n1w), 3.0);
  // through the shell into the bulb, then result through its far wall
  float t2 = t + GLASS * 2.0;
  for (int i = 0; i < 32; i++) {
    float d2 = -(glassSdf(o + dir * t2) + GLASS);
    if (d2 < 0.001) { break; }
    t2 += max(d2 * 0.9, 0.002);
    if (t2 > tEnd + 1.0) { break; }
  }
  vec3 q2 = o + dir * t2;
  Inside inn = inside(o, dir, t, t2, E, Lc, lum);
  vec3 tint = vec3(0.985, 0.965, 0.93);
  vec3 c = inn.col;
  if (inn.hit < 0.5) {
    vec3 n2 = glassNormal(q2);
    float F2 = 0.04 + 0.96 * pow(1.0 - abs(dot(n2, dir)), 5.0);
    vec3 back = mirrored(q2, reflect(dir, n2), E, Lc);
    vec3 q2w = H + toWorld * (q2 * R);
    vec2 S = q2w.xy + rdw.xy * (q2w.z / -rdw.z);
    vec3 behind = pageLit(S) * tint;
    // looking up the neck: the dark cement under the cap
    behind = mix(behind, lin(vec3(0.12, 0.09, 0.07)) * (0.2 + Lc * (0.5 * lum)), sstep(Y_NECK + 0.35, Y_NECK + 0.05, q2.y));
    c += F2 * back + (1.0 - F2) * behind;
  }
  vec3 shell = Lc * lum * (0.012 + 0.16 * pow(1.0 - cos1, 3.0)) + Lc * E * 0.0015;
  result.col = F1 * refl + (1.0 - F1) * tint * c + shell;
  // the cap's rim where it meets the glass catches the light
  return result;
}


vec4 effect(vec2 p) {
 vec3 c=pageLit(p);float R=uanchor.z;float lum=uglow.z;vec3 Lc=ulight.xyz;
 float cd=cordDist(p);float px=1.0/uview.z;
 c=mix(c,lin(vec3(.36,.345,.38))+Lc*lum*.04,(1.0-sstep(.62-px,.62+px,cd))*.92);
 Hit b=bulb(p);c=mix(c,b.col,b.a);
 float h=length(p-filamentAt());c+=Lc*lum*.022*R/(h+.32*R)*exp(-h/(7.0*R));
 // Cheap broad glow replaces the six HDR bloom levels on Android.
 c+=Lc*lum*.018*exp(-h/(.65*R));
 float m=max(c.r,max(c.g,c.b));if(m>.75){float m2=.75+.25*(1.0-exp(-(m-.75)/.25));c*=m2/m;c=mix(c,vec3(m2),clamp((m-1.0)/6.0,0.0,1.0)*.8);}
 return vec4(pow(max(c,vec3(0)),vec3(1.0/2.2)),1);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
