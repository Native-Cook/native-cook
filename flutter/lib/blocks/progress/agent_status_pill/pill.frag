#include <flutter/runtime_effect.glsl>

// Swift's agentStatusPillMaterial: four materials blended by the step weights, in the pill's own
// points (FlutterFragCoord is local under the canvas translate).
uniform vec2 uSize;
uniform vec4 uModes;
uniform float uPhase;

out vec4 fragColor;

float sm(float a, float b, float x) {
  float u = clamp((x - a) / (b - a), 0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

vec3 thinking(vec2 q, float ph) {
  float wave = 0.55 + 0.22 * sin(q.x * 5.0 + ph * 2.0) + 0.08 * sin(q.x * 11.0 - ph * 3.0);
  float d = (q.y - wave) / 0.22;
  float band = exp(-d * d);
  vec3 hue = mix(vec3(1.0, 0.55, 0.12), vec3(0.45, 1.0, 0.45), sm(0.1, 0.55, q.x));
  hue = mix(hue, vec3(0.72, 0.25, 1.0), sm(0.55, 0.95, q.x));
  vec3 base = mix(vec3(0.06, 0.03, 0.16), vec3(0.16, 0.08, 0.3), q.y);
  return base + hue * band * 1.1 + hue * sm(0.75, 1.0, q.y) * 0.5;
}

vec3 searching(vec2 q, float ph) {
  float cols = floor(q.x * 6.0);
  float shade = 0.12 + 0.08 * sin(cols * 2.7 + ph * 2.0) + 0.06 * sin(q.y * 6.0 + cols + ph * 3.0);
  float d = (fract(q.x - ph / 6.2831853) - 0.5) / 0.12;
  float sweep = exp(-d * d);
  float smoke = 0.08 * sin(q.x * 9.0 + q.y * 5.0 - ph * 4.0);
  return vec3(shade + smoke + 0.35 * sweep) * vec3(0.95, 0.95, 1.0);
}

vec3 planning(vec2 q, float ph) {
  float edge = 0.5 + 0.12 * sin(q.y * 4.0 + ph * 2.0) + 0.06 * sin(q.y * 9.0 - ph * 3.0);
  float k = sm(edge - 0.08, edge + 0.08, q.x);
  vec3 left = mix(vec3(0.1, 0.35, 1.0), vec3(0.15, 0.85, 1.0), sm(0.0, edge, q.x));
  vec3 right = mix(vec3(1.0, 0.25, 0.3), vec3(0.85, 0.05, 0.15), sm(edge, 1.0, q.x));
  return mix(left, right, k);
}

vec3 writing(vec2 q, float ph) {
  float s = 0.5 + 0.5 * sin((q.x * 2.0 + q.y * 0.8 + 0.08 * sin(q.y * 6.0 + ph * 2.0)) * 6.2831853 - ph * 3.0);
  vec3 a = vec3(0.0, 0.55, 0.52);
  vec3 b = vec3(0.55, 0.95, 0.4);
  return mix(a, b, 0.35 * sm(0.1, 0.9, s) + 0.55 * q.x);
}

void main() {
  vec2 q = FlutterFragCoord().xy / uSize;
  vec3 c = thinking(q, uPhase) * uModes.x + searching(q, uPhase) * uModes.y + planning(q, uPhase) * uModes.z
      + writing(q, uPhase) * uModes.w;
  c += vec3(0.22) * sm(0.42, 0.0, q.y) * sm(0.0, 0.08, q.y);
  c *= 1.0 - 0.18 * sm(0.7, 1.0, q.y);
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
