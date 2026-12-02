#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// CoinPileCollect.metal (itself cpc-shaders.ts), the page behind everything. The Display-P3 round trip is left out.

uniform vec2 uSize;

out vec4 fragColor;

const vec3 uPage = vec3(7.0, 4.0, 12.0) / 255.0;
const vec3 uGlow = vec3(34.0, 16.0, 60.0) / 255.0;
const vec3 uGlow2 = vec3(4.0, 4.0, 12.0) / 255.0;

float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec4 renderPage(vec2 p) {
  vec2 uv = p / uSize;
  float aspect = uSize.x / uSize.y;
  vec2 q = (uv - vec2(-0.05, 0.86)) * vec2(aspect, 1.0);
  float g = exp(-pow(length(q) / 0.58, 2.0));
  vec2 q2 = (uv - vec2(1.05, 0.12)) * vec2(aspect, 1.0);
  float g2 = exp(-pow(length(q2) / 0.55, 2.0));
  vec3 c = uPage + (uGlow - uPage) * g + uGlow2 * g2;
  c += (hash21(p) - 0.5) * (2.4 / 255.0);
  vec3 o = vec3(clamp(c, vec3(0.0), vec3(1.0)));
    return vec4(o, 1.0);
}


void main() { fragColor = renderPage(FlutterFragCoord().xy); }
