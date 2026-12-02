#include <flutter/runtime_effect.glsl>

// Swift's IconEraScrubberMain colorEffect (a ray-marched icon tile over a dark room), in the page's points.
// The Metal version ends in a Display P3 conversion; Flutter's surface is sRGB, so it is dropped.
uniform vec4 uObj;  // icon centre x, y (pt), half size (pt), pixel ratio
uniform vec4 uEra;  // era 0…3, yaw, pitch, light phase
uniform vec4 uPage; // page width, height (pt), glow of the lights, -

out vec4 fragColor;

float iesSq(float v) { return v * v; }
float iesDot2(vec3 v) { return dot(v, v); }
float iesSmin(float a, float b, float k) {
  float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}
vec3 iesRx(vec3 p, float a) {
  float c = cos(a), s = sin(a);
  return vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}
vec3 iesRy(vec3 p, float a) {
  float c = cos(a), s = sin(a);
  return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}
float iesRrect(vec2 p, vec2 e, float r) {
  vec2 q = abs(p) - e + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float iesBox(vec3 p, vec3 e, float r) {
  vec3 q = abs(p) - e + r;
  return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}
float iesCap(vec3 p, vec3 a, vec3 b, float r) {
  vec3 pa = p - a, ba = b - a;
  float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h) - r;
}
float iesTri(vec3 p, vec3 a, vec3 b, vec3 c) {
  vec3 ba = b - a, pa = p - a, cb = c - b, pb = p - b, ac = a - c, pc = p - c;
  vec3 nor = cross(ba, ac);
  float s = sign(dot(cross(ba, nor), pa)) + sign(dot(cross(cb, nor), pb)) + sign(dot(cross(ac, nor), pc));
  float d;
  if (s < 2.0) {
    d = min(min(iesDot2(ba * clamp(dot(ba, pa) / iesDot2(ba), 0.0, 1.0) - pa),
                iesDot2(cb * clamp(dot(cb, pb) / iesDot2(cb), 0.0, 1.0) - pb)),
            iesDot2(ac * clamp(dot(ac, pc) / iesDot2(ac), 0.0, 1.0) - pc));
  } else {
    d = dot(nor, pa) * dot(nor, pa) / iesDot2(nor);
  }
  return sqrt(d);
}

// how much of each era is present at e (they cross over between neighbours)
vec4 iesWeights(float e) {
  float w0 = 1.0 - smoothstep(0.0, 1.0, clamp(e, 0.0, 1.0));
  float w3 = smoothstep(2.0, 3.0, e);
  float w1 = max(1.0 - w0 - smoothstep(1.0, 2.0, e), 0.0);
  float w2 = max(1.0 - w0 - w1 - w3, 0.0);
  return vec4(w0, w1, w2, w3);
}

// the slab: corner radius, half thickness and bevel per era
vec3 iesSlabOf(vec4 w) {
  return vec3(dot(w, vec4(0.34, 0.44, 0.46, 0.46)), dot(w, vec4(0.1, 0.02, 0.12, 0.15)),
              dot(w, vec4(0.08, 0.0, 0.11, 0.15)));
}

float iesSlab(vec3 p, vec3 s) {
  float d2 = iesRrect(p.xy, vec2(1.0), s.x);
  float b = max(s.z, 0.004);
  vec2 q = vec2(d2 + b, abs(p.z) - s.y + b);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - b;
}

// the symbol on the face: an envelope that folds into a paper plane (fold 0…1)
float iesSymbol(vec3 p, float zf, float fold, float printed) {
  float h = mix(0.04, 0.012, printed);
  float env = iesBox(p - vec3(0.0, -0.02, zf + h), vec3(0.6, 0.41, h), min(0.03, h));
  vec3 fa = vec3(-0.58, 0.39, zf + 2.0 * h), fb = vec3(0.0, -0.02, zf + 2.0 * h), fc = vec3(0.58, 0.39, zf + 2.0 * h);
  float folds = min(iesCap(p, fa, fb, 0.022), iesCap(p, fb, fc, 0.022));
  env = iesSmin(env, folds, 0.02);
  if (fold <= 0.001) return env;
  vec3 N = vec3(0.6, 0.42, zf + 0.16), A = vec3(-0.62, 0.0, zf + 0.2), C = vec3(-0.16, -0.12, zf + 0.1),
       B = vec3(-0.36, -0.58, zf + 0.04);
  float plane = min(iesTri(p, N, A, C), iesTri(p, N, C, B)) - 0.022;
  if (fold >= 0.999) return plane;
  return mix(env, plane, fold) - 0.06 * sin(3.14159265 * fold);
}

float iesSceneD(vec3 p, vec4 w, vec3 s, float fold, out float which) {
  float t = iesSlab(p, s);
  float m = iesSymbol(p, s.y - 0.004, fold, w.y);
  which = m < t ? 1.0 : 0.0;
  return min(t, m);
}
float iesSd(vec3 p, vec4 w, vec3 s, float fold) {
  float k;
  return iesSceneD(p, w, s, fold, k);
}

// the page: a dark room with two soft lights drifting slowly
vec3 iesPage(vec2 xy) {
  vec2 u = xy / uPage.xy;
  float t = uEra.w;
  vec2 a = vec2(0.22 + 0.04 * sin(t), 0.3 + 0.03 * cos(t));
  vec2 b = vec2(0.8 + 0.03 * cos(t + 2.0), 0.52 + 0.04 * sin(t + 1.0));
  float ar = uPage.x / uPage.y;
  float da = length((u - a) * vec2(ar, 1.0)), db = length((u - b) * vec2(ar, 1.0));
  vec3 c = vec3(0.035, 0.037, 0.06);
  c += vec3(1.0, 0.45, 0.2) * 0.45 * exp(-iesSq(da / 0.24)) * uPage.z;
  c += vec3(0.2, 0.6, 1.0) * 0.45 * exp(-iesSq(db / 0.26)) * uPage.z;
  return c;
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec3 bg = iesPage(xy);
  float S = uObj.z;
  vec2 uv = (xy - uObj.xy) / S;
  uv.y = -uv.y;
  float e = clamp(uEra.x, 0.0, 3.0);
  vec4 w = iesWeights(e);
  vec3 s = iesSlabOf(w);
  float fold = smoothstep(2.15, 2.85, e);
  float sh = (1.0 - smoothstep(-0.2, 0.55, iesRrect(uv - vec2(0.04, -0.12), vec2(0.98), 0.5))) * (0.5 - 0.4 * w.y);
  bg *= 1.0 - sh * 0.7;
  if (max(abs(uv.x), abs(uv.y)) > 1.35) {
    fragColor = vec4(bg, 1.0);
    return;
  }
  float pxo = 1.0 / (uObj.w * S);
  float yaw = uEra.y, pitch = uEra.z;
  float best = 1e4, bestZ = 0.6;
  bool hit = false;
  float z = 0.6;
  for (int i = 0; i < 48; i++) {
    vec3 p = iesRy(iesRx(vec3(uv, z), pitch), yaw);
    float d = iesSd(p, w, s, fold);
    if (d < best) {
      best = d;
      bestZ = z;
    }
    if (d < 0.3 * pxo) {
      hit = true;
      break;
    }
    z -= max(d * 0.9, 0.35 * pxo);
    if (z < -0.5) break;
  }
  float cover = hit ? 1.0 : 1.0 - smoothstep(0.3 * pxo, 1.3 * pxo, best);
  if (cover <= 0.0) {
    fragColor = vec4(bg, 1.0);
    return;
  }
  vec3 p = iesRy(iesRx(vec3(uv, bestZ), pitch), yaw);
  float which;
  iesSceneD(p, w, s, fold, which);
  float ee = max(0.003, 1.0 * pxo);
  vec2 k = vec2(1.0, -1.0);
  vec3 n = normalize(k.xyy * iesSd(p + k.xyy * ee, w, s, fold) + k.yyx * iesSd(p + k.yyx * ee, w, s, fold) +
                     k.yxy * iesSd(p + k.yxy * ee, w, s, fold) + k.xxx * iesSd(p + k.xxx * ee, w, s, fold));
  vec3 V = iesRy(iesRx(vec3(0.0, 0.0, 1.0), pitch), yaw);
  vec3 key = normalize(vec3(-0.45, 0.7, 0.8));
  float nl = clamp((dot(n, key) + 0.35) / 1.35, 0.0, 1.0);
  float ndv = max(dot(n, V), 0.0);
  vec3 H = normalize(key + V);
  float hn = max(dot(n, H), 0.0);
  vec3 col;
  if (which < 0.5) {
    // the tile
    float gy = 0.5 + 0.5 * p.y;
    vec3 glossy = mix(vec3(0.03, 0.22, 0.7), vec3(0.25, 0.58, 1.0), gy) * (0.55 + 0.6 * nl);
    float arc = step(0.1 + 0.32 * p.x * p.x, p.y);
    glossy = mix(glossy, vec3(1.0), 0.32 * arc * smoothstep(1.0, 0.2, p.y));
    glossy += vec3(1.0) * 0.7 * pow(hn, 50.0);
    vec3 flatC = mix(vec3(0.07, 0.45, 1.0), vec3(0.3, 0.75, 1.0), gy);
    vec3 soft = mix(vec3(0.1, 0.42, 0.98), vec3(0.38, 0.72, 1.0), gy) * (0.7 + 0.42 * nl) +
                vec3(1.0) * 0.25 * pow(hn, 24.0);
    // glass: the room's lights bent through it, a cool tint, a bright rim
    vec2 bend = n.xy * S * 0.9 + uv * S * 0.12;
    vec3 through = iesPage(xy - vec2(bend.x, -bend.y)) * 1.6 + vec3(0.06, 0.1, 0.18);
    vec3 glass = mix(through, vec3(0.8, 0.9, 1.0), 0.12) + vec3(0.8, 0.9, 1.0) * pow(1.0 - ndv, 2.5) * 0.8 +
                 vec3(1.0) * 0.8 * pow(hn, 90.0);
    col = glossy * w.x + flatC * w.y + soft * w.z + glass * w.w;
  } else {
    // the symbol
    vec2 q = p.xy - vec2(0.0, -0.02);
    float edge = iesRrect(q, vec2(0.6, 0.41), 0.03);
    float band = step(-0.075, edge);
    float stripe = step(0.5, fract((q.x + q.y) * 5.0));
    vec3 paper = mix(vec3(0.99, 0.96, 0.88), mix(vec3(0.85, 0.15, 0.18), vec3(0.15, 0.3, 0.8), stripe),
                     band * (1.0 - fold));
    float stamp = step(iesRrect(q - vec2(0.38, 0.2), vec2(0.1, 0.12), 0.02), 0.0) * (1.0 - fold);
    paper = mix(paper, vec3(0.9, 0.25, 0.2), stamp * 0.9);
    vec3 glossyS = paper * (0.6 + 0.5 * nl) + vec3(1.0) * 0.4 * pow(hn, 40.0);
    vec3 flatS = vec3(1.0);
    vec3 softS = vec3(1.0) * (0.75 + 0.3 * nl) + vec3(1.0) * 0.15 * pow(hn, 30.0);
    vec3 glassS = vec3(0.92, 0.96, 1.0) * (0.72 + 0.3 * nl) + vec3(0.7, 0.85, 1.0) * pow(1.0 - ndv, 2.0) * 0.5 +
                  vec3(1.0) * 0.6 * pow(hn, 80.0);
    col = glossyS * w.x + flatS * w.y + softS * w.z + glassS * w.w;
  }
  vec3 ex = max(col - 0.9, 0.0);
  col = min(col, vec3(0.9)) + ex / (1.0 + ex / 0.1);
  col = mix(bg, col, cover);
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
