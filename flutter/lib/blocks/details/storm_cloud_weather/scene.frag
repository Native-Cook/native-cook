#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 c;      // centre, px
uniform float S;       // px per scene unit
uniform float yaw;
uniform float t;       // seconds (drops fall with it)
uniform vec3 cloud;  // cloud colour
uniform float moon;    // 0..1 size of the moon
uniform float sun;     // 0..1 size of the sun
uniform float bolt;    // 0..1 size of the bolt
uniform float rain;    // 0..1 size of the drops
uniform float flash;   // 0..1 the bolt's light
uniform float puff;    // 0 storm cloud (wide, low), 1 fair cloud (rounder)

float smin(float a, float b, float k) {
  float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}
float sph(vec3 p, vec3 o, float r) { return length(p - o) - r; }
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
  vec3 pa = p - a; vec3 ba = b - a;
  float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h) - mix(ra, rb, h);
}

// returns distance; id: 0 cloud, 1 moon/sun, 2 bolt, 3 drop
vec2 scene(vec3 p) {
  float s = mix(1.0, 0.86, puff);
  p.y -= 0.05;
  float d = sph(p, vec3(-0.62, -0.05, 0.0) * s, 0.48 * s);
  d = smin(d, sph(p, vec3(-0.18, 0.28, 0.05) * s, 0.62 * s), 0.18);
  d = smin(d, sph(p, vec3(0.42, 0.12, 0.0) * s, 0.55 * s), 0.18);
  d = smin(d, sph(p, vec3(0.86, -0.12, 0.02) * s, 0.4 * s), 0.18);
  d = smin(d, sph(p, vec3(0.1, -0.28, 0.25) * s, 0.5 * s), 0.2);
  d = smin(d, sph(p, vec3(-0.35, -0.3, 0.22) * s, 0.42 * s), 0.2);
  d = smin(d, sph(p, vec3(0.55, -0.32, 0.2) * s, 0.4 * s), 0.2);
  vec2 res = vec2(d, 0.0);
  // moon: a thick crescent up and to the right, behind the cloud
  if (moon > 0.01) {
    // a puffy crescent above the cloud: a 2D crescent extruded and rounded, opening to the right
    vec3 q = p - vec3(0.52, 0.95, -0.3);
    float r = 0.42 * moon;
    float c2 = max(length(q.xy) - r, -(length(q.xy - vec2(0.2, 0.12) * moon) - r * 0.84));
    float th = 0.07 * moon;
    vec2 w2 = vec2(c2 + 0.06 * moon, abs(q.z) - th);
    float m = min(max(w2.x, w2.y), 0.0) + length(max(w2, 0.0)) - 0.07 * moon;
    if (m < res.x) res = vec2(m, 1.0);
  }
  if (sun > 0.01) {
    float m = sph(p, vec3(0.62, 0.72, -0.4), 0.42 * sun);
    if (m < res.x) res = vec2(m, 1.5);
  }
  if (bolt > 0.01) {
    float b = bolt;
    vec3 o = vec3(0.12, -0.52, 0.36);
    float m = cap(p, o, o + vec3(-0.24, -0.4, 0.0) * b, 0.085 * b, 0.07 * b);
    m = min(m, cap(p, o + vec3(-0.26, -0.37, 0.0) * b, o + vec3(0.06, -0.44, 0.0) * b, 0.065 * b, 0.065 * b));
    m = min(m, cap(p, o + vec3(0.04, -0.43, 0.0) * b, o + vec3(-0.16, -1.0, 0.0) * b, 0.065 * b, 0.012 * b));
    if (m < res.x) res = vec2(m, 2.0);
  }
  if (rain > 0.01) {
    for (int i = 0; i < 4; i++) {
      float fi = float(i);
      float x = -0.62 + fi * 0.42 + (fi == 2.0 ? 0.08 : 0.0);
      float k = fract(t * 0.7777778 + fi * 0.37); // 7 falls per 9 s loop
      float y = -0.6 - k * 0.75;
      float sz = rain * 0.09 * smoothstep(0.0, 0.15, k) * (1.0 - smoothstep(0.75, 1.0, k));
      if (sz > 0.002) {
        vec3 q = p - vec3(x, y, 0.3 - fi * 0.05);
        q.y *= 0.62;
        float m = (length(q) - sz) * 0.7;
        if (m < res.x) res = vec2(m, 3.0);
      }
    }
  }
  return res;
}

vec3 normalAt(vec3 p) {
  float e = 0.002;
  return normalize(vec3(
    scene(p + vec3(e, 0, 0)).x - scene(p - vec3(e, 0, 0)).x,
    scene(p + vec3(0, e, 0)).x - scene(p - vec3(0, e, 0)).x,
    scene(p + vec3(0, 0, e)).x - scene(p - vec3(0, 0, e)).x));
}

vec4 effect(vec2 xy) {
  vec2 uv = (xy - c) / S;
  uv.y = -uv.y;
  // a camera 4.2 units away, turned about the vertical axis
  float cy = cos(yaw); float sy = sin(yaw);
  vec3 ro = vec3(4.2 * sy, 0.05, 4.2 * cy);
  vec3 fw = normalize(-ro);
  vec3 rt = normalize(cross(fw, vec3(0, 1, 0)));
  vec3 up = cross(rt, fw);
  vec3 rd = normalize(fw * 3.6 + rt * uv.x + up * uv.y);
  // quick reject outside the bounding sphere
  float bb = dot(ro, rd);
  float cc = dot(ro, ro) - 2.3 * 2.3;
  if (bb * bb - cc < 0.0) return vec4(0.0);
  float tt = max(0.0, -bb - sqrt(max(bb * bb - cc, 0.0)));
  float dmin = 9.0;
  float id = -1.0;
  vec3 p = ro;
  for (int i = 0; i < 64; i++) {
    p = ro + rd * tt;
    vec2 h = scene(p);
    dmin = min(dmin, h.x);
    if (h.x < 0.0015) { id = h.y; break; }
    tt += h.x;
    if (tt > 8.0) break;
  }
  float px = 1.0 / S;
  if (id < 0.0) {
    // antialiased edge from the closest approach
    float a = 1.0 - smoothstep(0.0, px * 1.5, dmin);
    if (a <= 0.0) return vec4(0.0);
    return vec4(vec3(0.12, 0.14, 0.2) * a, a * 0.6);
  }
  vec3 n = normalAt(p);
  vec3 L = normalize(vec3(-0.55, 0.75, 0.55));
  float dif = clamp(dot(n, L) * 0.6 + 0.4, 0.0, 1.0);
  float sky = 0.5 + 0.5 * n.y;
  float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.5);
  float ao = clamp(scene(p + n * 0.12).x / 0.12, 0.0, 1.0);
  ao = 0.55 + 0.45 * ao;
  vec3 base;
  vec3 col;
  if (id < 0.5) {
    base = cloud;
    col = base * (0.35 + 0.75 * dif) * ao + vec3(0.25, 0.3, 0.45) * sky * 0.18 + rim * vec3(0.5, 0.55, 0.75) * 0.35;
    // the bolt's light on the underside
    col += vec3(1.0, 0.7, 0.25) * flash * clamp(-n.y, 0.0, 1.0) * 0.6;
    // a glossy clay highlight
    col += vec3(1.0) * pow(max(dot(reflect(-L, n), -rd), 0.0), 18.0) * 0.5;
  } else if (id < 1.2) {
    base = vec3(0.42, 0.36, 0.98);
    col = base * (0.45 + 0.7 * dif) * ao + rim * vec3(0.75, 0.7, 1.0) * 0.5;
    col += vec3(1.0) * pow(max(dot(reflect(-L, n), -rd), 0.0), 30.0) * 0.45;
  } else if (id < 1.8) {
    base = vec3(1.0, 0.78, 0.25);
    col = base * (0.7 + 0.45 * dif) + rim * vec3(1.0, 0.6, 0.2) * 0.4;
  } else if (id < 2.5) {
    base = mix(vec3(1.0, 0.72, 0.12), vec3(1.0, 0.86, 0.3), clamp(p.y + 1.2, 0.0, 1.0));
    col = base * (0.6 + 0.5 * dif) + vec3(1.0, 0.9, 0.5) * flash * 0.7 + rim * 0.2;
  } else {
    base = vec3(0.25, 0.62, 1.0);
    col = base * (0.5 + 0.6 * dif) + vec3(0.8, 0.9, 1.0) * pow(max(dot(reflect(-L, n), -rd), 0.0), 20.0) * 0.8;
  }
  col = vec3(1.0) - exp(-col * 1.25);
  return vec4(vec3(col), 1.0);
}

out vec4 fragColor;

// The reference wrote these raw values into a Display P3 surface; the Swift build bridges them to
// sRGB once. Same here: P3-encoded -> linear -> linear sRGB -> sRGB-encoded (clamped to the gamut).
vec3 p3ToSrgb(vec3 e) {
  vec3 lo = e / 12.92;
  vec3 hi = pow((max(e, vec3(0.0)) + 0.055) / 1.055, vec3(2.4));
  vec3 l = mix(lo, hi, step(vec3(0.04045), e));
  vec3 r = vec3(1.224940176 * l.r - 0.224940176 * l.g, -0.042056955 * l.r + 1.042056955 * l.g,
    -0.019637555 * l.r - 0.078636046 * l.g + 1.098273601 * l.b);
  r = clamp(r, 0.0, 1.0);
  vec3 lo2 = r * 12.92;
  vec3 hi2 = 1.055 * pow(r, vec3(1.0 / 2.4)) - 0.055;
  return mix(lo2, hi2, step(vec3(0.0031308), r));
}

void main() {
  vec4 c0 = effect(FlutterFragCoord().xy);
  float a = c0.a;
  vec3 e = c0.rgb / max(a, 1e-5);
  fragColor = a <= 0.0 ? vec4(0.0) : vec4(p3ToSrgb(e) * a, a);
}
