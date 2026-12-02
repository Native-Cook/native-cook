#include <flutter/runtime_effect.glsl>

// The backdrop: four pastel pools of light on a warm white, drifting with `uPhase`, with a fine
// grain. `uLens` (centre x, centre y, magnification) samples it magnified about a point, which is
// how a dome shows what is behind it; (0, 0, 1) draws it as it is.
uniform vec2 uRes;
uniform float uPhase;
uniform vec3 uLens;

out vec4 fragColor;

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec2 p = uLens.xy + (position - uLens.xy) / uLens.z;
  vec2 uv = p / uRes.y;
  float ax = uRes.x / uRes.y;
  float phase = uPhase;
  vec3 col = vec3(0.99, 0.958, 0.93);
  vec2 d;
  d = uv - vec2(ax * (0.16 + 0.08 * sin(phase)), 0.2 + 0.05 * cos(phase));
  col = mix(col, vec3(1.0, 0.75, 0.62), 0.9 * exp(-dot(d, d) / (0.3 * 0.3)));
  d = uv - vec2(ax * (0.88 + 0.06 * cos(phase)), 0.4 + 0.06 * sin(phase));
  col = mix(col, vec3(0.98, 0.62, 0.76), 0.8 * exp(-dot(d, d) / (0.29 * 0.29)));
  d = uv - vec2(ax * (0.28 + 0.07 * cos(phase)), 0.68 + 0.05 * sin(phase));
  col = mix(col, vec3(0.72, 0.66, 1.0), 0.85 * exp(-dot(d, d) / (0.34 * 0.34)));
  d = uv - vec2(ax * (0.82 + 0.05 * sin(phase)), 0.88 + 0.04 * cos(phase));
  col = mix(col, vec3(0.6, 0.83, 1.0), 0.8 * exp(-dot(d, d) / (0.3 * 0.3)));
  float g = fract(sin(dot(floor(p * 2.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  fragColor = vec4(col + g * 0.02, 1.0);
}
