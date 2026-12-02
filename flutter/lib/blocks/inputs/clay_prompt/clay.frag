#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 uO0;   // object 0: centre x, y (pt), size (pt), presence 0…1
uniform vec4 uO1;
uniform vec4 uO2;
uniform vec4 uO3;
uniform vec4 uP0;   // object 0: kind (0 cat, 1 sofa, 2 moon, 3 plant), turn, squash, glow
uniform vec4 uP1;
uniform vec4 uP2;
uniform vec4 uP3;
uniform vec4 uMerge; // blob centre x, y (pt), smooth-union radius (pt), pull to a blob 0…1
uniform vec4 uCard;  // result card x, y, w, h (pt)
uniform vec2 uReveal; // card opened 0…1, night light 0…1
uniform float uBlobR;   // blob radius (pt)
uniform float uFade;    // the card's opacity (the wipe)
uniform float uTime;
uniform float uPixelRatio;

const float PI = 3.14159265;
float sq(float v) { return v*v; }
float smin(float a, float b, float k) { if (k <= 0.0) return min(a, b); float h = clamp(0.5 + 0.5*(b - a)/k, 0.0, 1.0); return mix(b, a, h) - k*h*(1.0 - h); }
float smax(float a, float b, float k) { float h = clamp(0.5 - 0.5*(b - a)/k, 0.0, 1.0); return mix(b, a, h) + k*h*(1.0 - h); }
vec3 rx(vec3 p, float a) { float c = cos(a), s = sin(a); return vec3(p.x, c*p.y - s*p.z, s*p.y + c*p.z); }
vec3 ry(vec3 p, float a) { float c = cos(a), s = sin(a); return vec3(c*p.x + s*p.z, p.y, -s*p.x + c*p.z); }
vec3 rz(vec3 p, float a) { float c = cos(a), s = sin(a); return vec3(c*p.x - s*p.y, s*p.x + c*p.y, p.z); }
float ell(vec3 p, vec3 r) { float k0 = length(p/r); float k1 = length(p/(r*r)); return k0*(k0 - 1.0)/max(k1, 1e-5); }
float box(vec3 p, vec3 e, float r) { vec3 q = abs(p) - e + r; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
float cap(vec3 p, vec3 a, vec3 b, float r) { vec3 pa = p - a, ba = b - a; float h = clamp(dot(pa, ba)/dot(ba, ba), 0.0, 1.0); return length(pa - ba*h) - r; }
float rcone(vec3 p, vec3 a, vec3 b, float ra, float rb) {
  vec3 pa = p - a, ba = b - a; float h = clamp(dot(pa, ba)/dot(ba, ba), 0.0, 1.0);
  return length(pa - ba*h) - mix(ra, rb, h);
}

// a coloured distance: the body and its details
struct Part { float d; vec3 rgb; float gloss; float glow; };
Part partG(float d, vec3 rgb, float gloss, float glow) { Part p; p.d = d; p.rgb = rgb; p.gloss = gloss; p.glow = glow; return p; }
Part part(float d, vec3 rgb, float gloss) { return partG(d, rgb, gloss, 0.0); }
Part nearer(Part a, Part b) { return a.d < b.d ? a : b; }

const vec3 GINGER = vec3(0.98, 0.56, 0.22);
const vec3 CREAM = vec3(1.0, 0.9, 0.78);
const vec3 INK = vec3(0.13, 0.09, 0.12);
const vec3 PINK = vec3(1.0, 0.52, 0.62);
const vec3 SOFA = vec3(0.27, 0.55, 0.92);
const vec3 WOOD = vec3(0.45, 0.27, 0.18);
const vec3 MOON = vec3(1.0, 0.84, 0.36);
const vec3 POT = vec3(0.88, 0.46, 0.30);
const vec3 LEAF = vec3(0.36, 0.76, 0.40);

Part cat(vec3 p) {
  float body = ell(p - vec3(0.0, -0.38, 0.0), vec3(0.56, 0.5, 0.46));
  float head = ell(p - vec3(0.0, 0.3, 0.1), vec3(0.46, 0.39, 0.41));
  float ears = min(rcone(vec3(abs(p.x), p.y, p.z), vec3(0.22, 0.52, 0.08), vec3(0.34, 0.86, 0.06), 0.15, 0.035),
                   1e3);
  float tail = cap(p, vec3(0.38, -0.78, -0.05), vec3(0.78, -0.42, 0.0), 0.1);
  tail = smin(tail, cap(p, vec3(0.78, -0.42, 0.0), vec3(0.74, -0.08, 0.05), 0.09), 0.06);
  float paws = ell(vec3(abs(p.x), p.y, p.z) - vec3(0.19, -0.84, 0.34), vec3(0.15, 0.1, 0.14));
  float d = smin(body, head, 0.14);
  d = smin(d, ears, 0.05);
  d = smin(d, tail, 0.08);
  d = smin(d, paws, 0.06);
  Part c = part(d, GINGER, 0.5);
  // a cream muzzle and chest, printed into the body
  float muzzle = ell(p - vec3(0.0, 0.2, 0.38), vec3(0.2, 0.13, 0.12));
  float chest = ell(p - vec3(0.0, -0.3, 0.3), vec3(0.26, 0.32, 0.2));
  if (min(muzzle, chest) < 0.012) c.rgb = CREAM;
  Part eyes = part(length(vec3(abs(p.x), p.y, p.z) - vec3(0.16, 0.36, 0.43)) - 0.062, INK, 0.9);
  Part nose = part(ell(p - vec3(0.0, 0.25, 0.5), vec3(0.055, 0.04, 0.04)), PINK, 0.7);
  return nearer(nearer(c, eyes), nose);
}

Part sofa(vec3 p) {
  float base = box(p - vec3(0.0, -0.42, 0.0), vec3(0.98, 0.22, 0.46), 0.13);
  float back = box(p - vec3(0.0, 0.14, -0.3), vec3(0.9, 0.34, 0.15), 0.15);
  float arms = cap(vec3(abs(p.x), p.y, p.z), vec3(0.94, -0.12, -0.38), vec3(0.94, -0.12, 0.4), 0.21);
  float seat = box(vec3(abs(p.x), p.y, p.z) - vec3(0.43, -0.16, 0.06), vec3(0.41, 0.1, 0.36), 0.1);
  float d = smin(base, back, 0.06);
  d = smin(d, arms, 0.05);
  d = smin(d, seat, 0.04);
  Part s = part(d, SOFA, 0.45);
  Part legs = part(cap(vec3(abs(p.x), p.y, abs(p.z)), vec3(0.76, -0.66, 0.3), vec3(0.76, -0.8, 0.3), 0.065), WOOD, 0.5);
  return nearer(s, legs);
}

Part moon(vec3 p) {
  // a crescent drawn in 2D, then puffed into a clay pillow
  vec2 q = p.xy;
  float d2 = smax(length(q) - 0.74, -(length(q - vec2(0.36, 0.26)) - 0.6), 0.05);
  vec2 w = vec2(d2 + 0.16, abs(p.z) - 0.1);
  float d = min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - 0.16;
  // two soft craters pressed into the front
  d = smax(d, -(length(p - vec3(-0.48, -0.08, 0.3)) - 0.11), 0.04);
  d = smax(d, -(length(p - vec3(-0.2, -0.46, 0.3)) - 0.08), 0.03);
  return partG(d, MOON, 0.55, 1.0);
}

Part plant(vec3 p) {
  float pot = rcone(p, vec3(0.0, -0.86, 0.0), vec3(0.0, -0.28, 0.0), 0.3, 0.42);
  pot = max(pot, abs(p.y + 0.57) - 0.31);
  float rim = length(vec2(length(p.xz) - 0.42, p.y + 0.26)) - 0.075;
  Part pp = part(smin(pot, rim, 0.04), POT, 0.4);
  vec3 q = p - vec3(0.0, -0.22, 0.0);
  float l1 = ell(rz(q, 0.0) - vec3(0.0, 0.5, 0.0), vec3(0.17, 0.5, 0.09));
  float l2 = ell(rz(q, 0.62) - vec3(0.0, 0.42, 0.04), vec3(0.15, 0.42, 0.08));
  float l3 = ell(rz(q, -0.62) - vec3(0.0, 0.42, -0.04), vec3(0.15, 0.42, 0.08));
  Part leaves = part(smin(l1, smin(l2, l3, 0.05), 0.05), LEAF, 0.55);
  return nearer(pp, leaves);
}

// one object in its own space: tilted a little towards the camera, turned, squashed
Part object(vec3 p, vec4 o, vec4 a) {
  if (o.w <= 0.001) { return part(1e4, vec3(0.0), 0.0); }
  float s = o.z*o.w;
  vec3 q = (p - vec3(o.x, -o.y, 0.0))/s;
  float sq0 = a.z;
  q.y /= 1.0 - sq0; q.xz /= 1.0 + 0.5*sq0;
  q = rx(q, -0.32);
  q = ry(q, a.y);
  Part r;
  if (a.x < 0.5) r = cat(q); else if (a.x < 1.5) r = sofa(q); else if (a.x < 2.5) r = moon(q); else r = plant(q);
  r.d *= s*(1.0 - 0.5*abs(sq0));
  r.glow *= a.w;
  return r;
}

float boundOf(vec3 p, vec4 o) { return o.w <= 0.001 ? 1e4 : length(p - vec3(o.x, -o.y, 0.0)) - 1.2*o.z*o.w; }

// the whole clay world: objects joined by a smooth union of radius uMerge.z, pulled into a blob
float sceneD(vec3 p) {
  float k = uMerge.z;
  float d = 1e4;
  if (boundOf(p, uO0) < k + 4.0) d = smin(d, object(p, uO0, uP0).d, k);
  else d = smin(d, boundOf(p, uO0) + 2.0, k);
  if (boundOf(p, uO1) < k + 4.0) d = smin(d, object(p, uO1, uP1).d, k);
  else d = smin(d, boundOf(p, uO1) + 2.0, k);
  if (boundOf(p, uO2) < k + 4.0) d = smin(d, object(p, uO2, uP2).d, k);
  else d = smin(d, boundOf(p, uO2) + 2.0, k);
  if (boundOf(p, uO3) < k + 4.0) d = smin(d, object(p, uO3, uP3).d, k);
  else d = smin(d, boundOf(p, uO3) + 2.0, k);
  if (uMerge.w > 0.0) {
    float b = length(p - vec3(uMerge.x, -uMerge.y, 0.0)) - uBlobR;
    d = mix(d, smin(d, b, k), uMerge.w);
  }
  return d;
}

vec3 toLab(vec3 c) {
  c = pow(max(c, vec3(0.0)), vec3(2.2));
  vec3 l = vec3(dot(c, vec3(0.412221, 0.536333, 0.051446)), dot(c, vec3(0.211903, 0.680700, 0.107397)), dot(c, vec3(0.088302, 0.281719, 0.629979)));
  l = pow(max(l, vec3(0.0)), vec3(0.333333));
  return vec3(dot(l, vec3(0.210454, 0.793618, -0.004072)), dot(l, vec3(1.977998, -2.428592, 0.450594)), dot(l, vec3(0.025904, 0.782772, -0.808676)));
}
vec3 fromLab(vec3 c) {
  vec3 l = vec3(c.x + 0.396338*c.y + 0.215804*c.z, c.x - 0.105561*c.y - 0.063854*c.z, c.x - 0.089484*c.y - 1.291486*c.z);
  l = l*l*l;
  vec3 rgb = vec3(dot(l, vec3(4.076742, -3.307712, 0.230970)), dot(l, vec3(-1.268438, 2.609757, -0.341319)), dot(l, vec3(-0.004196, -0.703419, 1.707615)));
  return pow(max(rgb, vec3(0.0)), vec3(1.0/2.2));
}

// colour where the clay is: the nearest object's colour, mixed with its neighbours where they melt
Part surfaceAt(vec3 p) {
  Part a = object(p, uO0, uP0), b = object(p, uO1, uP1), c = object(p, uO2, uP2), e = object(p, uO3, uP3);
  float k = max(uMerge.z, 0.5);
  // while the clay melts the colours do not average to mud: they marble, like kneaded plasticine
  float marble = smoothstep(0.05, 0.6, uMerge.w)*k*0.9;
  vec3 q = p/18.0;
  float na = sin(q.x*1.7 + sin(q.y*2.3 + q.z)*2.0), nb = sin(q.y*1.9 + sin(q.z*2.1 + q.x)*2.0);
  float nc = sin(q.z*2.2 + sin(q.x*1.6 + q.y)*2.0), ne = sin((q.x + q.y)*1.3 + sin(q.z*1.7)*2.0);
  float ad = a.d + na*marble, bd = b.d + nb*marble, cd = c.d + nc*marble, ed = e.d + ne*marble;
  float m = min(min(a.d, b.d), min(c.d, e.d));
  float mm = min(min(ad, bd), min(cd, ed));
  float soft = mix(0.5*k, 0.22*k + 1.0, smoothstep(0.05, 0.4, uMerge.w));
  float wa = exp(-(ad - mm)/soft), wb = exp(-(bd - mm)/soft), wc = exp(-(cd - mm)/soft), we = exp(-(ed - mm)/soft);
  float W = wa + wb + wc + we;
  vec3 lab = (toLab(a.rgb)*wa + toLab(b.rgb)*wb + toLab(c.rgb)*wc + toLab(e.rgb)*we)/W;
  Part r;
  r.d = m;
  r.rgb = fromLab(lab);
  r.gloss = (a.gloss*wa + b.gloss*wb + c.gloss*wc + e.gloss*we)/W;
  r.glow = (a.glow*wa + b.glow*wb + c.glow*wc + e.glow*we)/W;
  return r;
}

vec3 nrm(vec3 p, float e) {
  const vec2 k = vec2(1.0, -1.0);
  return normalize(k.xyy*sceneD(p + k.xyy*e) + k.yyx*sceneD(p + k.yyx*e) + k.yxy*sceneD(p + k.yxy*e) + k.xxx*sceneD(p + k.xxx*e));
}

vec4 premul(vec3 rgb, float a) {
  if (a <= 0.0) return vec4(0.0);
  return vec4(clamp(rgb, 0.0, 1.0)*a, a);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)))*43758.5453); }
float rrect(vec2 p, vec2 e, float r) { vec2 q = abs(p) - e + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

// the result card: a night room with a window of stars and a warm floor
vec4 card(vec2 xy) {
  vec2 c = uCard.xy + uCard.zw*0.5;
  float d = rrect(xy - c, uCard.zw*0.5, 28.0);
  float open = uReveal.x;
  if (open <= 0.0) return vec4(0.0);
  vec2 bc = uMerge.xy;
  float far = length(max(abs(bc - uCard.xy), abs(bc - uCard.xy - uCard.zw)));
  float circle = length(xy - bc) - open*far*1.05;
  float inside = (1.0 - smoothstep(-0.6, 0.6, max(d, circle)))*uFade;
  if (inside <= 0.0) return vec4(0.0);
  vec2 u = (xy - uCard.xy)/uCard.zw;
  vec3 wall = mix(vec3(0.22, 0.19, 0.42), vec3(0.13, 0.11, 0.27), u.y);
  // the window, with the night sky
  vec2 wc = vec2(0.72, 0.27);
  float wd = rrect((u - wc)*uCard.zw, vec2(0.2, 0.17)*uCard.zw, 18.0);
  vec3 sky = mix(vec3(0.10, 0.12, 0.30), vec3(0.20, 0.22, 0.48), u.y*2.0);
  vec2 st = floor(xy/9.0);
  vec2 sp = (st + 0.2 + 0.6*vec2(hash(st + 1.7), hash(st + 5.3)))*9.0;
  float star = step(0.93, hash(st))*(1.0 - smoothstep(0.3, 1.3, length(xy - sp)))*(0.65 + 0.35*sin(uTime*2.0 + hash(st + 3.1)*6.28));
  sky += vec3(1.0, 0.95, 0.85)*star*0.8;
  vec3 col = mix(wall, sky, 1.0 - smoothstep(-0.6, 0.6, wd));
  // the frame of the window
  col = mix(col, vec3(0.32, 0.27, 0.52), (1.0 - smoothstep(0.0, 1.2, abs(wd + 3.0) - 3.0))*0.9);
  // moonlight on the wall, a warm floor
  col += vec3(0.18, 0.16, 0.3)*exp(-sq(length((u - wc)*vec2(1.0, 0.8))/0.35))*uReveal.y;
  float floorY = 0.78;
  col = mix(col, mix(vec3(0.42, 0.25, 0.22), vec3(0.30, 0.17, 0.16), (u.y - floorY)*4.0), smoothstep(floorY - 0.002, floorY + 0.002, u.y));
  // a soft vignette
  col *= 1.0 - 0.25*sq(length(u - 0.5));
  // a rim of light along the edge while it opens
  col += vec3(1.0, 0.8, 0.6)*0.5*(1.0 - smoothstep(0.0, 6.0, abs(circle)))*(1.0 - open);
  return vec4(col, inside);
}

float shadowOf(vec2 xy, vec4 o, vec4 a) {
  if (o.w <= 0.001 || (a.x > 1.5 && a.x < 2.5)) return 0.0;
  float s = o.z*o.w;
  vec2 q = (xy - vec2(o.x, o.y + 0.92*s))/(s*vec2(0.85, 0.16));
  return exp(-dot(q, q)*1.4)*0.5;
}

vec4 effect(vec2 deviceXY) {
  vec2 xy = deviceXY;
  float px = 1.0/uPixelRatio;
  vec4 bg = card(xy);
  vec3 under = bg.rgb*bg.a;
  float underA = bg.a;
  // contact shadows (on the composer or on the card's floor)
  float sh = shadowOf(xy, uO0, uP0) + shadowOf(xy, uO1, uP1) + shadowOf(xy, uO2, uP2) + shadowOf(xy, uO3, uP3);
  sh = clamp(sh, 0.0, 0.65)*(1.0 - uMerge.w);
  under = under*(1.0 - sh);
  underA = underA + sh*(1.0 - underA);

  // is any clay near this pixel?
  vec3 p0 = vec3(xy.x, -xy.y, 0.0);
  float reach = 1e4;
  reach = min(reach, length(xy - uO0.xy) - 1.25*uO0.z*uO0.w - uMerge.z - (uO0.w > 0.001 ? 0.0 : 1e4));
  reach = min(reach, length(xy - uO1.xy) - 1.25*uO1.z*uO1.w - uMerge.z - (uO1.w > 0.001 ? 0.0 : 1e4));
  reach = min(reach, length(xy - uO2.xy) - 1.25*uO2.z*uO2.w - uMerge.z - (uO2.w > 0.001 ? 0.0 : 1e4));
  reach = min(reach, length(xy - uO3.xy) - 1.25*uO3.z*uO3.w - uMerge.z - (uO3.w > 0.001 ? 0.0 : 1e4));
  if (uMerge.w > 0.0) reach = min(reach, length(xy - uMerge.xy) - uBlobR - uMerge.z);
  if (reach > 0.0) return premul(under/max(underA, 1e-4), underA);

  float zTop = 200.0;
  float t = 0.0;
  float best = 1e4, bestT = 0.0;
  bool hit = false;
  for (int i = 0; i < 64; i++) {
    vec3 p = vec3(xy.x, -xy.y, zTop - t);
    float d = sceneD(p);
    if (d < best) { best = d; bestT = t; }
    if (d < 0.25*px) { hit = true; break; }
    t += max(d*0.9, 0.3*px);
    if (t > 2.0*zTop) break;
  }
  float cover = hit ? 1.0 : 1.0 - smoothstep(0.25*px, 1.2*px, best);
  if (cover <= 0.0) return premul(under/max(underA, 1e-4), underA);
  vec3 p = vec3(xy.x, -xy.y, zTop - bestT);
  float e = 0.35;
  vec3 n = nrm(p, e);
  Part s = surfaceAt(p);
  // ambient occlusion from the field
  float ao = 0.0;
  for (int i = 0; i < 3; i++) {
    float h = 1.5 + float(i)*3.5;
    ao += max(0.0, h - sceneD(p + n*h))/h/(1.0 + float(i));
  }
  ao = clamp(1.0 - ao*0.9, 0.5, 1.0);
  vec3 V = vec3(0.0, 0.0, 1.0);
  float night = uReveal.y;
  vec3 key = normalize(mix(vec3(-0.6, 0.75, 0.9), vec3(0.55, 0.6, 0.7), night));
  vec3 fill = normalize(vec3(0.8, 0.1, 0.5));
  float nl = clamp((dot(n, key) + 0.42)/1.42, 0.0, 1.0);
  vec3 base = s.rgb;
  vec3 shadowTint = mix(base*vec3(0.7, 0.6, 0.72), base, 0.35);
  vec3 col = mix(shadowTint, base, nl)*(0.66 + 0.38*nl)*ao;
  col += base*vec3(0.1, 0.13, 0.2)*max(dot(n, fill), 0.0);
  vec3 H = normalize(key + V);
  float hn = max(dot(n, H), 0.0);
  col += vec3(1.0, 0.95, 0.86)*((0.1 + 0.22*s.gloss)*pow(hn, 18.0) + 0.3*s.gloss*pow(hn, 110.0))*ao;
  float rim = pow(1.0 - max(dot(n, V), 0.0), 3.0);
  col += mix(vec3(0.45, 0.6, 0.95), vec3(0.7, 0.75, 1.0), night)*rim*(0.2 + 0.25*night)*max(dot(n, normalize(vec3(0.8, 0.4, -0.2))), 0.2);
  // at night the room is blue and the moon glows
  col = mix(col, col*vec3(0.62, 0.66, 0.95) + base*0.05, night*0.6*(1.0 - s.glow));
  col += base*s.glow*(0.28 + 0.4*night);
  // the shoulder keeps saturated clay from clipping flat
  vec3 ex = max(col - 0.86, 0.0);
  col = min(col, vec3(0.86)) + ex/(1.0 + ex/0.14);
  vec3 outC = col*cover + under*(1.0 - cover);
  float outA = cover + underA*(1.0 - cover);
  return premul(outC/max(outA, 1e-4), outA);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
