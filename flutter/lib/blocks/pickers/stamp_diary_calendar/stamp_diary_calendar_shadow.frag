#version 460 core
#include <flutter/runtime_effect.glsl>

// stampDiaryCalendarShadow: a soft black rectangle (a Gaussian-blurred box, sigma = U[4].z) under the
// moving stamp, through the same inverse matrix as the stamp. U[4]: w, h, sigma, opacity.
uniform vec4 U[5];

out vec4 fragColor;

void main() {
  vec2 ref = (FlutterFragCoord().xy + U[0].xy) / U[0].z;
  vec3 r = vec3(ref, 1.0);
  vec3 q = vec3(dot(U[1].xyz, r), dot(U[2].xyz, r), dot(U[3].xyz, r));
  vec2 p = q.xy / q.z;
  float sigma = max(U[4].z, 0.01);
  vec2 hw = U[4].xy * 0.5;
  vec2 z0 = (p + hw) / sigma;
  vec2 z1 = (p - hw) / sigma;
  vec2 cdf0 = 1.0 / (1.0 + exp(-1.702 * z0));
  vec2 cdf1 = 1.0 / (1.0 + exp(-1.702 * z1));
  vec2 cover = cdf0 - cdf1;
  float a = cover.x * cover.y * U[4].w;
  fragColor = vec4(0.0, 0.0, 0.0, a);
}
