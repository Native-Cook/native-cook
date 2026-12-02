#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The glass pig: the 900 x 800 picture sampled through the inverse of the pig's squash and wobble
// about its foot, with a white sheen band (GlassPiggySavings.metal, glassPiggySavingsPig).
uniform vec2 uOrigin;
uniform vec2 uFoot;
uniform vec2 uScale;
uniform float uAngle;
uniform float uPos;
uniform float uStrength;
uniform sampler2D uPig;

out vec4 fragColor;

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 pivot = uFoot - vec2(0.0, 120.0);
  vec2 v = xy - pivot;
  float cs = cos(uAngle);
  float sn = sin(uAngle);
  vec2 local = vec2(cs * v.x + sn * v.y, -sn * v.x + cs * v.y);
  vec2 p = (local - vec2(0.0, 120.0)) / uScale + uFoot;
  vec2 uv = (p - uOrigin) / vec2(340.0, 800.0 * 340.0 / 900.0);
  float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  vec4 c = texture(uPig, uv) * inside;
  float e = (p.x + p.y * 0.55 - uPos) / (340.0 * 0.07);
  float band = exp(-e * e);
  fragColor = vec4(c.rgb + vec3(band * uStrength) * c.a, c.a);
}
