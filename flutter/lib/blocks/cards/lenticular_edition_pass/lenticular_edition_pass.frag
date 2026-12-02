#include <flutter/runtime_effect.glsl>

// The Swift lens (LenticularEditionPassLens.metal): one inverse ray per pixel onto the bowed card,
// 230 ridges in material space that switch between the two prints of the atlas.
// Drawn on the 350 x 265 rect at its own origin, so FlutterFragCoord() is the Metal `position`.
uniform vec3 uRow0;
uniform vec3 uRow1;
uniform vec3 uRow2;
uniform float uYaw;
uniform float uViewB;
uniform sampler2D uAtlas;

out vec4 fragColor;

vec3 inverseRot(vec3 v) {
  return vec3(dot(vec3(uRow0.x, uRow1.x, uRow2.x), v), dot(vec3(uRow0.y, uRow1.y, uRow2.y), v),
              dot(vec3(uRow0.z, uRow1.z, uRow2.z), v));
}

float bow(vec2 p) {
  return 3.5 * (1.0 - 4.0 * p.x * p.x / (333.0 * 333.0)) * (1.0 - 4.0 * p.y * p.y / (211.0 * 211.0));
}

vec2 bowGradient(vec2 p) {
  return vec2(-28.0 * p.x / (333.0 * 333.0) * (1.0 - 4.0 * p.y * p.y / (211.0 * 211.0)),
              -28.0 * p.y / (211.0 * 211.0) * (1.0 - 4.0 * p.x * p.x / (333.0 * 333.0)));
}

float cardDistance(vec2 p) {
  vec2 q = abs(p) - vec2(160.5, 99.5);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 6.0;
}

vec3 intersection(vec3 c, vec3 d, float offset) {
  if (abs(d.z) < 0.1) return vec3(10000.0);
  float plane = -c.z / d.z;
  float t = plane;
  for (int i = 0; i < 6; i++) {
    vec3 p = c + t * d;
    vec2 g = bowGradient(p.xy);
    float residual = p.z - bow(p.xy) - offset;
    float derivative = d.z - dot(g, d.xy);
    if (abs(derivative) > 0.1) t = clamp(t - residual / derivative, plane - 12.0, plane + 12.0);
  }
  return c + t * d;
}

vec4 atlasAt(vec2 p) { return texture(uAtlas, p / vec2(350.0, 426.0)); }

vec4 effect(vec2 position) {
  vec2 screen = position - vec2(175.0, 124.0);
  vec3 c = inverseRot(vec3(0.0, 0.0, 800.0));
  vec3 d = inverseRot(vec3(screen / 800.0, -1.0));
  vec3 front = intersection(c, d, 0.0);
  float dist = cardDistance(front.xy);
  float residual = abs(front.z - bow(front.xy));
  float coverage = residual <= 0.02 ? 1.0 - smoothstep(-0.32, 0.32, dist) : 0.0;

  vec3 back = intersection(c, d, -1.4);
  float backDistance = cardDistance(back.xy);
  float backResidual = abs(back.z - bow(back.xy) + 1.4);
  float backCoverage = backResidual <= 0.02 ? 1.0 - smoothstep(-0.32, 0.32, backDistance) : 0.0;
  if (coverage <= 0.0 && backCoverage <= 0.0) return vec4(0.0);

  float edgeLight = 1.0 - smoothstep(-30.0, 30.0, back.y);
  vec3 edge = mix(vec3(0.39, 0.48, 0.55), vec3(0.80, 0.85, 0.83), edgeLight);
  vec4 laminate = vec4(edge * backCoverage, backCoverage);
  if (coverage <= 0.0) return laminate;

  float pitch = 1.45;
  float pi = 3.14159265358979323846;
  float ridge = floor((front.x + 166.5) / pitch);
  float ridgeCenter = (ridge + 0.5) * pitch - 166.5;
  float beta = uYaw + 0.035 * ridgeCenter + 0.8 * sin(2.0 * pi * ridgeCenter / 333.0);
  float viewB = uViewB >= 0.0 ? clamp(uViewB, 0.0, 1.0) : smoothstep(-0.7, 0.7, beta);
  float phase = fract((front.x + 166.5) / pitch);
  float displacement = 0.29267578125 * sin(2.0 * pi * phase);
  float x = front.x + 175.0 + displacement;
  vec4 a = atlasAt(vec2(x, front.y + 106.5));
  vec4 b = atlasAt(vec2(x, front.y + 319.5));
  vec4 print = mix(a, b, viewB);
  float shade = 1.0 + 0.055 * cos(2.0 * pi * phase) + 0.025 * cos(4.0 * pi * phase + 0.7);
  float trough = 0.045 * smoothstep(0.9, 1.0, phase);
  print.rgb *= shade * (1.0 - trough);

  float reflectedCenter = 22.5 * clamp(uYaw / 14.0, -1.0, 1.0);
  float sigma = 33.972872;
  float r = (front.x - reflectedCenter) / sigma;
  float reflection = (0.06 + 0.08 * clamp(abs(uYaw) / 14.0, 0.0, 1.0)) * exp(-0.5 * r * r);
  print.rgb += (print.a - print.rgb) * reflection;
  float border = 1.0 - smoothstep(-1.2, -0.8, dist);
  float borderWeight = (1.0 - border) * 0.35;
  print.rgb = mix(print.rgb, vec3(0.718, 0.776, 0.808) * print.a, borderWeight);
  vec4 face = print * coverage;
  return face + laminate * (1.0 - face.a);
}

void main() { fragColor = effect(FlutterFragCoord().xy); }
