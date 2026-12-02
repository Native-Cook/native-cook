#include <flutter/runtime_effect.glsl>

// The backdrop: a plum glow round the hub that tension leans and brightens, falling off to the top
// and bottom edges, with a fine dither grain (ElasticStringQuizShader.FIELD).
uniform vec2 uC;
uniform float uGain;
uniform float uCool;
uniform float uPx;
uniform vec2 uSpan; // top and bottom of the screen (pt)

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float sstep(float a, float b, float x) {
  float k = clamp((x - a) / (b - a), 0.0, 1.0);
  return k * k * (3.0 - 2.0 * k);
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec3 centre = mix(vec3(0.459, 0.173, 0.282), vec3(0.353, 0.118, 0.227), uCool);
  vec3 mid = vec3(0.216, 0.090, 0.216);
  vec3 edge = vec3(0.169, 0.067, 0.173);
  vec2 d = (xy - uC) * vec2(1.0, 0.86);
  float r = length(d) / 260.0;
  vec3 glow = mix(centre, mid, sstep(0.0, 1.0, r));
  glow = mix(glow, edge, sstep(0.85, 2.0, r));
  vec3 col = edge + (glow - edge) * uGain;
  float v = (xy.y - uSpan.x) / max(uSpan.y - uSpan.x, 1.0);
  float vf = sstep(0.0, 0.16, v) * sstep(1.0, 0.8, v);
  col = mix(edge, col, mix(0.55, 1.0, vf));
  vec2 px = floor(xy * uPx);
  float n1 = hash(px);
  float n2 = hash(px + vec2(17.0, 31.0));
  col += (n1 + n2 - 1.0) / 255.0;
  col *= 1.0 + (hash(px * 0.5 + vec2(3.0, 7.0)) - 0.5) * 0.03;
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
