#version 460 core
// Beam Shape Torch: the wallpaper with film grain, the page dimmed when the light is off, the veil the beam
// lights below the capsule and the lens halo (BeamShapeTorch.metal `beamShapeTorchGrain`).
#include <flutter/runtime_effect.glsl>

uniform vec4 U[3]; // (cx, top, scale, dim), (veil, halo, device px per pt, -), wallpaper rect
uniform sampler2D uWall;
out vec4 fragColor;

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec3 color = texture(uWall, (xy - U[2].xy) / U[2].zw).rgb;
  float px = U[1].z;
  vec3 q = fract(vec3(floor(xy * px).x, floor(xy * px).y, floor(xy * px).x) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  float g = fract((q.x + q.y) * q.z) - 0.5;
  float a = abs(g) * 0.07;
  float lum = g > 0.0 ? 1.0 : 0.0;
  vec3 col = color * (1.0 - a) + lum * a;
  col *= mix(vec3(1.0), vec3(30.0, 8.0, 21.0) / 255.0, U[0].w);
  float radial = length(xy - vec2(U[0].x, U[0].y + 108.0 * U[0].z)) / (120.0 * U[0].z);
  float veil = (1.0 - clamp((radial - 0.5) / 0.5, 0.0, 1.0)) * U[1].x;
  col = 1.0 - (1.0 - col) * (1.0 - veil);
  float halo = (1.0 - clamp(length(xy - U[0].xy) / (60.0 * U[0].z), 0.0, 1.0)) * U[1].y;
  col = 1.0 - (1.0 - col) * (1.0 - vec3(246.0, 201.0, 230.0) / 255.0 * halo);
  fragColor = vec4(col, 1.0);
}
