#version 460 core
#include <flutter/runtime_effect.glsl>

// Film Negative Card: the negative strip in one pass, in the strip's own coordinates (the Metal
// FilmNegativeCardStrip with the Kotlin twin's photo sampling). Output premultiplied.

uniform vec2 imgSize;
uniform vec4 strip;
uniform vec4 frame;
uniform float gap;
uniform vec4 light;
uniform vec4 loupe;
uniform vec4 perf;
uniform vec2 rows;
uniform vec2 misc;
uniform sampler2D photo;

out vec4 fragColor;

float sstep(float a, float b, float x) {
  float u = clamp((x - a) / (b - a), 0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

float sdBox(vec2 p, vec2 c, vec2 b, float r) {
  vec2 q = abs(p - c) - b + r;
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float hash(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

float fmod2(float x, float y) { return x - y * floor(x / y); }

vec3 scene(vec2 uv, float i) {
  vec2 q = uv * imgSize;
  if (i < -0.5) q = uv * imgSize * 0.78 + vec2(150.0, 90.0);
  if (i > 0.5) q = uv * imgSize * 0.82 + vec2(10.0, 70.0);
  if (misc.y > 0.5) q = uv * imgSize * 0.62 + vec2(60.0 + (i + 1.0) * 110.0, 40.0 + (i + 1.0) * 30.0);
  return texture(photo, q / imgSize).rgb;
}

vec3 negative(vec2 p, vec3 base) {
  float pitchF = frame.z + gap;
  float i = floor((p.x - frame.x + gap * 0.5) / pitchF);
  i = clamp(i, -1.0, 1.0);
  vec2 o = vec2(frame.x + i * pitchF, frame.y);
  vec2 l = p - o;
  float inFrame = 1.0 - sstep(-0.6, 0.6, sdBox(l, frame.zw * 0.5, frame.zw * 0.5, 2.5));
  vec2 lq = clamp(l, vec2(0.5), frame.zw - 0.5);
  vec3 s = scene(lq / frame.zw, i);
  vec3 dens = pow(clamp(1.0 - s, 0.0, 1.0), vec3(1.15));
  vec3 exposed = base * (0.07 + 0.93 * dens);
  vec3 clearBase = base * (0.95 + 0.04 * hash(floor(p * 0.5)));
  return mix(clearBase, exposed, inFrame);
}

vec3 positive(vec3 neg, vec3 base) {
  vec3 c = clamp(1.0 - neg / base, 0.0, 1.0);
  c = clamp((c - 0.03) / 0.95, 0.0, 1.0);
  c = mix(c, c * c * (3.0 - 2.0 * c), 0.4);
  return c * vec3(1.03, 1.0, 0.965);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float sheen = misc.x;
  vec2 sc = strip.zw * 0.5;
  float a = 1.0 - sstep(-0.6, 0.6, sdBox(p, sc, sc, 4.0));
  float hx = fmod2(p.x - perf.w, perf.x) - perf.x * 0.5;
  float hTop = sdBox(vec2(hx, p.y), vec2(0.0, rows.x), perf.yz * 0.5, 2.4);
  float hBot = sdBox(vec2(hx, p.y), vec2(0.0, rows.y), perf.yz * 0.5, 2.4);
  float hole = min(hTop, hBot);
  a *= sstep(-0.6, 0.6, hole);

  vec3 base = vec3(0.90, 0.54, 0.30);
  vec3 neg = negative(p, base);

  float band = p.x * 0.55 + p.y - (sheen * 0.9 - 120.0);
  float gloss = exp(-band * band / 1800.0) * 0.16 + exp(-band * band / 160.0) * 0.07;
  vec3 off = neg * 0.55 + vec3(1.0, 0.94, 0.86) * gloss;
  off *= 0.86 + 0.14 * sstep(0.0, 2.5, hole);

  vec2 lc = light.xy + light.zw * 0.5;
  float sd = sdBox(p, lc, light.zw * 0.5, 8.0);
  float lit = 1.0 - sstep(-18.0, 6.0, sd);
  vec2 rel = (p - lc) / (light.zw * 0.5);
  float fall = 0.9 + 0.1 * (1.0 - clamp(dot(rel, rel) * 0.5, 0.0, 1.0));
  vec3 pos = positive(neg, base) * fall;

  vec3 col = mix(off, pos, lit);
  col += vec3(1.0, 0.72, 0.42) * (lit * (1.0 - lit) * 4.0) * 0.20;

  if (loupe.w > 0.001) {
    vec2 d = p - loupe.xy;
    float r = length(d) / loupe.z;
    if (r < 1.0) {
      vec2 q = loupe.xy + d * (1.0 + 0.14 * r * r) / 1.8;
      vec2 e = d / max(length(d), 0.001) * r * r * 1.2;
      vec3 cr = positive(negative(q + e, base), base);
      vec3 cg = positive(negative(q, base), base);
      vec3 cb = positive(negative(q - e, base), base);
      vec3 mag = vec3(cr.r, cg.g, cb.b) * 1.04;
      mag *= 1.0 - 0.32 * sstep(0.72, 1.0, r);
      float spec = sstep(0.82, 0.95, r) * (1.0 - sstep(0.95, 1.0, r)) * clamp(-d.y / max(length(d), 0.001), 0.0, 1.0);
      mag += vec3(spec * 0.25);
      float edge = 1.0 - sstep(0.97, 1.0, r);
      col = mix(col, mag, loupe.w * edge);
    }
  }
  fragColor = vec4(col * a, a);
}
