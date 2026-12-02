#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 uPx;     // x: pt per device pixel, y: lens gain (0 replica … 1)
uniform vec4 uA[8];   // amber trail: centre, radius
uniform vec4 uR[8];   // red trail
uniform vec4 uLt;     // frost amber, frost red, dock (0 rest colours … 1 mark), fuse k (pt)
uniform vec3 uH0;     // inverse homography rows: screen pt -> centred card-local pt
uniform vec3 uH1;
uniform vec3 uH2;
uniform vec4 uCard;   // half width, half height, corner radius, glass whiteness
uniform vec4 uFx;     // lens flash, page brighten, sheen travel (-1 none), glint
uniform vec4 uFx2;    // rim crawl phase 0..1, slab edge 0..1, pools gain, lens core gain
uniform vec2 uLayer;  // x: 0 = page, lights behind and the glass (opaque); 1 = only the lights on top (premultiplied)

vec3 toP3(vec3 c) { return clamp(c, 0.0, 1.0); }
float sq(float x) { return x * x; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float smin(float a, float b, float k) {
  float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

// a capsule whose radius runs from a.z to b.z (exact "uneven capsule" distance; when one end
// swallows the other, the larger circle)
float seg2(vec2 p, vec3 a, vec3 b) {
  vec2 q0 = p - a.xy;
  vec2 pb = b.xy - a.xy;
  float h = dot(pb, pb);
  float rb0 = b.z - a.z;
  if (h <= rb0 * rb0 + 0.01) {
    return min(length(q0) - a.z, length(p - b.xy) - b.z);
  }
  vec2 q = vec2(abs(dot(q0, vec2(pb.y, -pb.x))), dot(q0, pb)) / h;
  float bb = a.z - b.z;
  vec2 c = vec2(sqrt(h - bb * bb), bb);
  float k = c.x * q.y - c.y * q.x;
  float m = dot(c, q);
  float n = dot(q, q);
  if (k < 0.0) { return sqrt(h * n) - a.z; }
  if (k > c.x) { return sqrt(h * (n + 1.0 - 2.0 * q.y)) - b.z; }
  return m - a.z;
}
float fieldA(vec2 p) {
  float d = seg2(p, uA[0].xyz, uA[1].xyz);
  for (int i = 1; i < 7; i++) { d = min(d, seg2(p, uA[i].xyz, uA[i + 1].xyz)); }
  return d;
}
float fieldR(vec2 p) {
  float d = seg2(p, uR[0].xyz, uR[1].xyz);
  for (int i = 1; i < 7; i++) { d = min(d, seg2(p, uR[i].xyz, uR[i + 1].xyz)); }
  return d;
}

vec3 amberCol(vec2 p) {
  float r = uA[0].z;
  float g = clamp(0.5 + dot(p - uA[0].xy, vec2(0.7071, 0.7071)) / (2.0 * r), 0.0, 1.0);
  vec3 rest = mix(vec3(0.957, 0.733, 0.345), vec3(0.933, 0.651, 0.208), g);
  return mix(rest, vec3(0.910, 0.624, 0.122), uLt.z);
}
vec3 redCol(vec2 p) {
  float r = uR[0].z;
  float g = clamp(0.5 + dot(p - uR[0].xy, vec2(0.7071, 0.7071)) / (2.0 * r), 0.0, 1.0);
  vec3 rest = mix(vec3(0.898, 0.157, 0.310), vec3(0.839, 0.016, 0.200), g);
  float gx = clamp(0.5 + (p.x - uR[0].x) / (2.0 * r), 0.0, 1.0);
  vec3 dock = mix(vec3(0.839, 0.0, 0.169), vec3(0.871, 0.043, 0.227), gx);
  return mix(rest, dock, uLt.z);
}

vec3 page(vec2 p) {
  vec3 c = vec3(0.106, 0.129, 0.208);
  float hz = 1.0 - smoothstep(0.0, 460.0, length(p - vec2(40.0, 150.0)));
  c = mix(c, vec3(0.150, 0.176, 0.255), hz);
  float sh = 1.0 - smoothstep(0.0, 520.0, length(p - vec2(402.0, 874.0)));
  c = mix(c, vec3(0.090, 0.102, 0.180), 0.6 * sh);
  return c;
}

// Everything behind the glass at q: the page, the light pools, and the lights that are behind
// (crisp, or frosted where seen through the glass: ins = 1).
vec3 backD(vec2 q, float ins, float dA, float dR) {
  vec3 c = page(q);
  float pg = uFx2.z * (1.0 + 0.4 * ins);
  float pa = 1.0 - smoothstep(0.0, 1.2 * uA[0].z, max(dA, 0.0));
  float pr = 1.0 - smoothstep(0.0, 1.2 * uR[0].z, max(dR, 0.0));
  c += pg * 0.14 * (pa * pa * amberCol(q) + pr * pr * redCol(q));
  // seen through the glass a light loses its edge and some of its strength (the pin's amber reads
  // #CE9B48 40 pt inside, against #F4BB58 beside the glass)
  float S = 48.0;
  float px = uPx.x;
  float cA = mix(clamp(0.5 - dA / px, 0.0, 1.0), 0.8 * smoothstep(S, -S, dA + 0.3 * S), ins) * uLt.x;
  float cR = mix(clamp(0.5 - dR / px, 0.0, 1.0), 0.86 * smoothstep(S, -S, dR + 0.3 * S), ins) * uLt.y;
  c = mix(c, redCol(q), cR);
  c = mix(c, amberCol(q), cA);
  return c;
}
vec3 back(vec2 q, float ins) { return backD(q, ins, fieldA(q), fieldR(q)); }

vec2 toLocal(vec2 p) {
  vec3 v = vec3(p, 1.0);
  vec3 q = vec3(dot(uH0, v), dot(uH1, v), dot(uH2, v));
  return q.xy / q.z;
}
float rrect(vec2 l, vec2 hs, float r) {
  vec2 q = abs(l) - hs + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 over(vec4 dst, vec3 c, float a) { return vec4(c * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a)); }

// The lights on top of the glass: crisp, fused where they meet (smooth-min), the overlap is the lens.
// Premultiplied.
vec4 front(vec2 p, float dA, float dR) {
  float px = uPx.x;
  float fa = 1.0 - uLt.x;
  float fr = 1.0 - uLt.y;
  vec4 o = vec4(0.0);
  if (fa + fr <= 0.0) { return o; }
  float covA = clamp(0.5 - dA / px, 0.0, 1.0) * fa;
  float covR = clamp(0.5 - dR / px, 0.0, 1.0) * fr;
  float k = max(uLt.w * fa * fr, 0.001);
  float covU = clamp(0.5 - smin(dA, dR, k) / px, 0.0, 1.0) * fa * fr;
  float fill = max(0.0, covU - max(covA, covR));
  float h = clamp(0.5 + 0.5 * (dR - dA) / max(k, 1.0), 0.0, 1.0);
  vec3 colA = amberCol(p);
  vec3 colR = redCol(p);
  vec3 lens = mix(colR, colA, 0.76);
  float core = smoothstep(3.0, 14.0, min(-dA, -dR)) * uFx2.w;
  lens = mix(lens, vec3(1.0, 0.698, 0.227), clamp(0.35 * core + uFx.x, 0.0, 1.0));
  o = over(o, colR, covR);
  o = over(o, colA, covA * (1.0 - covR));
  o = over(o, lens, covA * covR);
  o = over(o, mix(colR, colA, h), fill);
  return o;
}

vec4 effect(vec2 p) {
  if (uLayer.x > 0.5) {
    vec4 f = front(p, fieldA(p), fieldR(p));
    if (f.a <= 0.0) { return vec4(0.0); }
    vec3 col = f.rgb / f.a * (1.0 + 0.06 * uFx.y);
    return vec4(vec3(toP3(col) * f.a), float(f.a));
  }
  float px = uPx.x;
  vec2 hs = uCard.xy;
  float rr = min(uCard.z, min(hs.x, hs.y));
  vec2 l = toLocal(p);
  float d = rrect(l, hs, rr);
  float d1 = rrect(toLocal(p + vec2(px, 0.0)), hs, rr);
  float d2 = rrect(toLocal(p + vec2(0.0, px)), hs, rr);
  vec2 g = vec2(d1 - d, d2 - d) / px;
  float gl = max(length(g), 0.0001);
  float dS = d / gl;        // signed distance to the glass's edge, screen pt (negative inside)
  vec2 n = g / gl;        // outward normal, screen
  float ins = clamp(0.5 - dS / px, 0.0, 1.0);

  float dA = fieldA(p);
  float dR = fieldR(p);
  vec3 c = backD(p, 0.0, dA, dR);

  if (ins > 0.0) {
    // rim lens: inside a 14 pt band the glass shows what lies further out, so an edge hooks as it
    // crosses the rim; R and B split a little in that band only
    float band = smoothstep(-14.0, 0.0, dS);
    float disp = 9.0 * band * band * uPx.y;
    vec3 cin;
    if (disp > 0.05) {
      vec2 q = p + n * disp;
      float ch = 1.2 * band * uPx.y;
      cin.g = back(q, 1.0).g;
      cin.r = back(q + n * ch, 1.0).r;
      cin.b = back(q - n * ch, 1.0).b;
    } else {
      cin = backD(p, 1.0, dA, dR);
    }
    // the glass itself: a little whiteness, a thin highlight inside the top edge, shade inside the bottom
    cin = mix(cin, vec3(1.0), uCard.w);
    float inner3 = 1.0 - smoothstep(0.0, 3.0, -dS);
    float inner4 = 1.0 - smoothstep(0.0, 4.0, -dS);
    cin = mix(cin, vec3(1.0), 0.10 * inner3 * clamp(-n.y, 0.0, 1.0));
    cin = mix(cin, vec3(0.0), 0.12 * inner4 * clamp(n.y, 0.0, 1.0));
    // specular band across the printed face as it comes round (right to left, 20 deg from vertical)
    if (uFx.z >= 0.0) {
      float xb = mix(hs.x + 60.0, -hs.x - 60.0, uFx.z);
      float dd = (l.x - xb) * 0.9397 + l.y * 0.3420;
      float sb = 1.0 - smoothstep(0.0, 20.0, abs(dd));
      cin = mix(cin, vec3(1.0), 0.22 * sb * sin(3.14159 * uFx.z));
    }
    // the slab's edge while it is turned: a bright sliver along the receding side
    cin = mix(cin, vec3(1.0), 0.7 * uFx2.y * (1.0 - smoothstep(0.0, 2.5, -dS)) * smoothstep(0.2, 0.8, abs(n.x)));
    c = mix(c, cin, ins);
  }

  // Fresnel rim: brighter on the lower right and along the top, a slow highlight crawling the top edge
  float rim = exp(-sq((dS + 0.75) / 0.75));
  float crawlX = -hs.x * 0.35 + 12.0 * sin(6.28318 * uFx2.x);
  float crawl = 0.22 * exp(-sq((l.x - crawlX) / 26.0)) * clamp(-n.y, 0.0, 1.0);
  float rimA = 0.26 + 0.34 * clamp(dot(n, vec2(0.45, 0.89)), 0.0, 1.0) + 0.12 * clamp(-n.y, 0.0, 1.0) + crawl;
  float glint = uFx.w * exp(-sq(length(l - vec2(hs.x - rr * 0.6, -hs.y + rr * 0.6)) / 9.0));
  c = mix(c, vec3(1.0), clamp(rim * rimA + glint * 0.8, 0.0, 1.0));

  c *= 1.0 + 0.06 * uFx.y;
  c += (hash(floor(p / px)) - 0.5) * 0.024;
  return vec4(vec3(toP3(c)), 1.0);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
