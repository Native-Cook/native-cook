#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// ReededGlassReveal.metal's capsule pass. 29 floats packed in the Swift order:
// 0 uImg, 4 uRect, 8 uR, 9 uBtn, 11 uBtnR, 12 uThumb, 16 uTop, 19 uLow, 22 uEnd, 25 uS, 26 uFront, 27 uEnds.
uniform vec4 U[8];
uniform sampler2D portrait;

out vec4 fragColor;

#define uImg U[0]
#define uRect U[1]
#define uThumb vec4(U[3].x, U[3].y, U[3].z, U[3].w)
#define uR U[2].x
#define uBtnR U[2].w
#define uS U[6].y
#define uFront U[6].z
#define uBtn vec2(U[2].y, U[2].z)
#define uTop vec3(U[4].x, U[4].y, U[4].z)
#define uLow vec3(U[4].w, U[5].x, U[5].y)
#define uEnd vec3(U[5].z, U[5].w, U[6].x)
#define uEnds vec2(U[6].w, U[7].x)

float sstep(float a, float b, float x) {
  float t = clamp((x - a) / (b - a), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}
vec3 decode(vec3 c) {
  vec3 lo = c / 12.92;
  vec3 hi = pow((max(c, 0.0) + 0.055) / 1.055, vec3(2.4));
  return mix(hi, lo, step(c, vec3(0.04045)));
}
vec3 encode(vec3 c) {
  vec3 lo = 12.92 * c;
  vec3 hi = 1.055 * pow(max(c, 0.0), vec3(1.0 / 2.4)) - 0.055;
  return mix(hi, lo, step(c, vec3(0.0031308)));
}
vec3 toP3(vec3 c) {
  vec3 l = decode(c);
  return encode(vec3(dot(l, vec3(0.8225, 0.1774, 0.0)),
                     dot(l, vec3(0.0332, 0.9669, 0.0)),
                     dot(l, vec3(0.0171, 0.0724, 0.9108))));
}
// The passes work in encoded Display P3 (as the RN and Swift targets do); this brings the result back to sRGB.
vec4 toSRGB(vec4 c) {
  float a = max(c.a, 0.0001);
  vec3 l = decode(c.rgb / a);
  vec3 s = vec3(dot(l, vec3(1.22494018, -0.22494018, 0.0)),
                dot(l, vec3(-0.04205695, 1.04205695, 0.0)),
                dot(l, vec3(-0.01963755, -0.07863605, 1.0982736)));
  return vec4(encode(s) * c.a, c.a) * step(0.0001, c.a);
}
float sq(float x) {
  return x * x;
}

vec3 img(vec2 p) {
  vec2 q = clamp(p, uImg.xy + 0.5, uImg.xy + uImg.zw - 0.5);
  return toP3(texture(portrait, (q - uImg.xy) / uImg.zw).rgb);
}
float sdBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 b = 0.5 * uRect.zw;
  vec2 p = xy - (uRect.xy + b);
  float d = sdBox(p, b, uR);
  float e = 0.5;
  vec2 g = vec2(sdBox(p + vec2(e, 0.0), b, uR) - sdBox(p - vec2(e, 0.0), b, uR),
                sdBox(p + vec2(0.0, e), b, uR) - sdBox(p - vec2(0.0, e), b, uR));
  vec2 nrm = g / max(length(g), 0.0001);
  float inside = -d;

  float ty = clamp((xy.y - uRect.y) / uRect.w, 0.0, 1.0);
  vec3 col = mix(uTop, uLow, sstep(0.1, 0.95, ty));
  float dB = max(length(xy - uBtn) - uBtnR, 0.0) / (16.0 * uS);
  float dT = max(sdBox(xy - (uThumb.xy + 0.5 * uThumb.zw), 0.5 * uThumb.zw, 4.0 * uS), 0.0) / (20.0 * uS);
  col += vec3(0.14 * exp(-dB * dB) + 0.13 * exp(-dT * dT));

  float dEnd = clamp(mix(uEnds.x, uEnds.y, clamp((xy.x - uRect.x) / uRect.z, 0.0, 1.0)), 0.0, 1.0);
  vec2 sp = xy + nrm * (14.0 + 20.0 * dEnd) * uS;
  float step5 = (2.5 + 4.5 * dEnd) * uS;
  vec3 seen = (img(sp + vec2(0.0, -2.0 * step5)) + img(sp + vec2(0.0, -step5)) + img(sp) +
               img(sp + vec2(0.0, step5)) + img(sp + vec2(0.0, 2.0 * step5))) / 5.0;
  vec3 rimCol = mix(uEnd, seen * 0.76, 0.45);
  float endD = b.x - abs(p.x);
  float reach = mix(40.0, 14.0, sstep(0.2, 1.0, ty)) * uS;
  float haze = exp(-endD / reach);
  col = mix(col, rimCol, 0.92 * haze);
  float rim = exp(-inside / (9.0 * uS)) * pow(abs(nrm.x), 1.2);
  col = mix(col, rimCol, 0.85 * rim);

  float lip = 1.0 - sstep(0.0, 1.2 * uS, inside);
  float lit = 0.30 + 0.45 * exp(-sq((xy.x - uFront) / (14.0 * uS)));
  col += vec3(lit * lip * sstep(0.2, 0.9, -nrm.y));
  col *= 1.0 - 0.25 * lip * sstep(0.2, 0.9, nrm.y);

  float alpha = (1.0 - sstep(-0.35, 0.35, d)) * step(d, 1.0);
  fragColor = toSRGB(vec4(col * alpha, alpha));
}
