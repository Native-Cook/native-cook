#include <flutter/runtime_effect.glsl>

// Swift's waveFieldPadPage colorEffect, in design points (the canvas is scaled to the design).
uniform vec4 U[2];
#define uLift U[0].xy
#define uAmb U[0].zw
#define uAmbA U[1].x
#define uPadTop U[1].y
#define uPadBottom U[1].z

out vec4 fragColor;

float wfp_hash2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec3 top = vec3(0.102, 0.122, 0.106);
  vec3 low = vec3(0.082, 0.071, 0.086);
  vec3 col = mix(top, low, smoothstep(uPadTop - 40.0, uPadBottom, xy.y));
  vec2 dl = (xy - uLift) / vec2(240.0, 200.0);
  col = mix(col, vec3(0.133, 0.188, 0.165), 0.5 * exp(-dot(dl, dl) * 2.2));
  vec2 da = (xy - uAmb) / vec2(95.0, 150.0);
  float g = exp(-dot(da, da) * 1.6) * uAmbA;
  col = mix(col, vec3(0.200, 0.122, 0.047), g * 0.55);
  col = max(col, vec3(0.075, 0.067, 0.082));
  float n = (wfp_hash2(floor(xy * 2.0)) - 0.5) * 0.03;
  col += n;
  fragColor = vec4(col, 1.0);
}
