#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
// Literal StageFX MeterCanvasView body and shared noise preamble.
uniform vec3 uSize;
uniform float uPad;
uniform float uInset;
uniform vec2 uFill;
uniform float uTime;
uniform float uFlash;
uniform float uGlint;
uniform vec2 uStripe;
uniform vec4 uA;
uniform vec4 uB;
uniform vec4 uTrack;

float roundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r, r);
  return length(max(q, vec2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float nhash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + vec2(1.0, 0.0));
  float c = nhash(i + vec2(0.0, 1.0));
  float d = nhash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

vec4 effect(vec2 fragCoord) {

vec2 pos = fragCoord;
vec2 size = uSize.xy;
float px = uSize.z;
vec2 p = pos - vec2(uPad, uPad);
vec2 bar = size - vec2(2.0 * uPad, 2.0 * uPad);
float h = bar.y;
float rTrack = h * 0.5;
float dTrack = roundBox(p - bar * 0.5, bar * 0.5, rTrack);

// Track: a recessed groove, darker under its top lip, a hairline catching light below.
float inTrack = 1.0 - smoothstep(-px, px, dTrack);
float lip = 1.0 - smoothstep(0.0, h * 0.55, p.y);
vec3 track = uTrack.rgb * (1.0 - 0.35 * lip);
track += vec3(0.05, 0.12, 0.18) * smoothstep(h * 0.4, h, p.y) * 0.35;
float rim = (1.0 - smoothstep(0.0, 1.2, abs(dTrack + 0.6))) * mix(0.18, 0.4, smoothstep(0.0, h, p.y));
vec3 col = track + vec3(0.25, 0.45, 0.6) * rim;
float alpha = inTrack;

// Fill.
float ins = uInset;
float fh = h - 2.0 * ins;
float fw = max(fh, (bar.x - 2.0 * ins) * uFill.x);
vec2 fc = vec2(ins + fw * 0.5, h * 0.5);
float dFill = roundBox(p - fc, vec2(fw * 0.5, fh * 0.5), fh * 0.5);
float inFill = (1.0 - smoothstep(-px, px, dFill)) * step(0.0005, uFill.x);
float u = (p.x - ins) / max(fw, 1.0);
float v = (p.y - ins) / max(fh, 1.0);

// Diagonal stripes that travel toward the leading edge, antialiased.
float period = uStripe.x;
float sx = (p.x + (fh - (p.y - ins)) * 0.9 - uTime * uStripe.y) / period;
float sf = fract(sx);
float aa = px * 1.5 / period;
float stripe = smoothstep(0.0, aa, sf) - smoothstep(0.5, 0.5 + aa, sf);

// A slow energy current: domain-warped noise drifting with the stripes.
vec2 q = vec2(p.x / 26.0 - uTime * 0.55, p.y / 9.0 + uTime * 0.12);
float warp = fbm(q + vec2(fbm(q * 0.7 + uTime * 0.2), 0.0));
float energy = smoothstep(0.35, 0.85, warp);

vec3 base = mix(uA.rgb, uB.rgb, stripe * 0.62);
base = mix(base, uB.rgb, energy * 0.22);
// Tube shading: a lit rim inside both edges, a glossy band on top.
float edge = 1.0 - smoothstep(0.0, 3.2, -dFill);
base += uB.rgb * edge * 0.45;
float gloss = (1.0 - smoothstep(0.05, 0.55, v)) * (1.0 - smoothstep(0.0, 0.18, v) * 0.35);
base = mix(base, vec3(1.0), gloss * 0.22);
// The leading edge burns brighter while the bar grows, and after a gain.
float head = smoothstep(fw - 34.0, fw + ins, p.x) ;
float heat = clamp(uFill.y * 0.6 + uFlash * 0.8 + 0.18 + 0.06 * sin(uTime * 2.6), 0.0, 1.2);
base = mix(base, vec3(0.86, 0.97, 1.0), head * head * heat * 0.55);
// The sheen: a soft diagonal band of light sweeping the fill.
float sweep = uGlint * (fw + 80.0) - 40.0;
float bx = (p.x + (p.y - h * 0.5) * 0.8 - sweep) / 13.0;
float band = exp(-bx * bx) * step(0.0, uGlint);
base = mix(base, vec3(1.0), band * 0.5);
base *= 1.0 + uFlash * 0.35;

col = mix(col, base, inFill);

// Halo: light spilling out around the fill and off its leading edge.
float glowD = max(dFill, 0.0);
float halo = exp(-glowD / 4.0) * (1.0 - inFill) * (0.2 + 0.5 * uFlash);
vec2 hp = (p - vec2(ins + fw - fh * 0.3, h * 0.5)) / vec2(fh * (1.0 + uFlash * 0.8), fh * (0.42 + uFlash * 0.3));
float hot = exp(-dot(hp, hp)) * heat * (1.0 - inFill) * 0.85;
// Everything outside the bar dies out before the view's edge, so no clipped seam shows.
float dView = min(min(pos.x, size.x - pos.x), min(pos.y, size.y - pos.y));
float fadeV = smoothstep(0.0, uPad * 0.85, dView);
halo *= fadeV;
hot *= fadeV;
vec3 glow = uB.rgb * halo + mix(uB.rgb, vec3(1.0), 0.55) * hot;
float ga = clamp(halo + hot, 0.0, 1.0) * step(0.0005, uFill.x);

vec3 outc = col * alpha + glow;
float outa = clamp(alpha + ga * (1.0 - alpha), 0.0, 1.0);
return vec4(outc, outa);

}
out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
