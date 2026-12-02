#version 460 core
#include <flutter/runtime_effect.glsl>

// Thermal paper in local point coordinates (the canvas is translated to the paper's top left):
// warm fibres, a sheen and darkened edges. uSize is the paper's current width and height in points.
uniform vec2 uSize;

out vec4 fragColor;

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec2 localPosition = position - uSize / 2.0;
  vec2 n = localPosition / uSize + 0.5;
  float fineGrain = fract(sin(dot(floor(localPosition * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
  float fibreGrain = fract(sin(dot(floor(localPosition * vec2(0.5, 3.0)), vec2(39.346, 11.135))) * 24634.6345);
  vec3 paper = vec3(0.960, 0.945, 0.915) - vec3(0.045, 0.040, 0.034) * n.y;
  paper += (fineGrain - 0.5) * 0.026 + (fibreGrain - 0.5) * 0.012;
  float sheen = exp(-pow((n.x * 0.6 + n.y * 0.4 - 0.42) / 0.18, 2.0));
  paper += vec3(0.03, 0.03, 0.028) * sheen;
  vec2 edges = min(n, 1.0 - n) * uSize;
  float edgeShade = 1.0 - smoothstep(0.0, 6.0, min(edges.x, edges.y));
  paper -= vec3(0.06, 0.055, 0.05) * edgeShade;
  paper -= vec3(0.025, 0.024, 0.022) * smoothstep(0.55, 1.0, n.y);
  fragColor = vec4(paper, 1.0);
}
