#version 460 core
// Paint Pour Splash: the photograph, its stream sliding down in two cross-faded phases and the
// pool rippling. A line-for-line port of Swift's PaintPourSplash.metal (c^2.2 mixing included).
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform sampler2D uImage;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 samplePaint(vec2 uv) {
  vec2 c = clamp(uv, vec2(0.0), vec2(1.0));
  return pow(max(texture(uImage, c).rgb, vec3(0.0)), vec3(2.2));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float fitW = uSize.y * 708.0 / 1536.0;
  vec2 uv = vec2((p.x - (uSize.x - fitW) * 0.5) / fitW, p.y / uSize.y);
  vec3 base = samplePaint(uv);
  float sat = max(max(base.r, base.g), base.b) - min(min(base.r, base.g), base.b);
  float stream = smoothstep(0.12, 0.3, sat) * (1.0 - smoothstep(0.78, 0.83, uv.y)) * smoothstep(0.12, 0.2, uv.y);
  float pool = smoothstep(0.12, 0.3, sat) * smoothstep(0.78, 0.84, uv.y);
  float ph0 = fract(uTime / 2.0);
  float ph1 = fract(uTime / 2.0 + 0.5);
  float w0 = 1.0 - abs(2.0 * ph0 - 1.0);
  vec2 nuv = uv * vec2(18.0, 6.0);
  vec2 n0 = vec2(noise(nuv + ph0 * 3.0) - 0.5, noise(nuv + 7.0 - ph0 * 3.0) - 0.5) * 0.004;
  vec2 n1 = vec2(noise(nuv + ph1 * 3.0 + 3.1) - 0.5, noise(nuv + 11.0 - ph1 * 3.0) - 0.5) * 0.004;
  vec3 a = samplePaint(uv + (vec2(0.08, -1.0) * ph0 * 0.045 + n0) * stream);
  vec3 b = samplePaint(uv + (vec2(0.08, -1.0) * ph1 * 0.045 + n1) * stream);
  vec3 col = mix(b, a, w0);
  vec2 d = uv - vec2(0.52, 0.92);
  float r = length(d * vec2(1.0, 3.0));
  vec2 rip = normalize(d + 1e-4) * sin(r * 80.0 - 6.2832 * uTime) * 0.0025 * pool;
  col = mix(col, samplePaint(uv + rip), pool);
  fragColor = vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
}
