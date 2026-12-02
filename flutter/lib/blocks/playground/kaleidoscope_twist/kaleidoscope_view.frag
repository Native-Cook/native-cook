#include <flutter/runtime_effect.glsl>

// The kaleidoscope's mirrors (KaleidoscopeTwist.metal): every point of the round window is folded
// into one wedge of the object cell, mirrored from one segment to the next. While the count morphs,
// two counts are drawn and blended, with a swirl that peaks halfway. uCell is the object cell drawn
// this frame, uHalf cell units either side of its centre.

uniform vec2 uCenter;
uniform float uViewR;
uniform vec2 uApex;
uniform float uSpan;
uniform float uSegA;
uniform float uSegB;
uniform float uMix;
uniform float uSwirl;
uniform vec2 uRot;
uniform float uHalf;
uniform sampler2D uCell;

out vec4 fragColor;

vec2 fold(vec2 d, float segs, float swirl) {
  float r = length(d);
  float w = 6.28318530718 / segs;
  float a = atan(d.y, d.x) + swirl * r;
  float p = 2.0 * w;
  float m = a - p * floor(a / p);
  if (m > w) { m = p - m; }
  m += 1.57079632679 - 0.5 * w;
  return vec2(cos(m), sin(m)) * r;
}

vec2 toUv(vec2 q) {
  vec2 c = uApex + q * uSpan;
  vec2 k = vec2(uRot.x * c.x + uRot.y * c.y, -uRot.y * c.x + uRot.x * c.y);
  return (k + uHalf) / (2.0 * uHalf);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 d = (p - uCenter) / uViewR;
  vec4 a = texture(uCell, toUv(fold(d, uSegA, uSwirl)));
  vec4 b = texture(uCell, toUv(fold(d, uSegB, uSwirl)));
  vec4 c = mix(a, b, uMix);
  float edge = clamp((1.0 - length(d)) * uViewR, 0.0, 1.0);
  fragColor = c * edge;
}
