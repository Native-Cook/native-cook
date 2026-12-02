// Velvet Nap Studio: the nap over the velvet atlas (port of VelvetNapStudio.metal).
// Drawn in the art's own 307 x 274 pt space. uPath holds the cached path grid (s, distance,
// tangent angle, relaxation delay) as 16-bit values, four texels per cell; uField holds the
// summed manual lay (sum of (field - 1) * weight) as one 16-bit value per cell.
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec4 uTimes; // time, strength, path length, author weight
uniform vec4 uTint; // r, g, b, manual on
uniform sampler2D uAtlas;
uniform sampler2D uPath;
uniform sampler2D uField;

out vec4 fragColor;

const vec2 kSize = vec2(307.0, 274.0);

float sm(float x) {
  x = clamp(x, 0.0, 1.0);
  return x * x * (3.0 - 2.0 * x);
}

float seg(float t, float a, float b) { return sm((t - a) / (b - a)); }

float u16(vec4 c) {
  return (floor(c.r * 255.0 + 0.5) * 256.0 + floor(c.g * 255.0 + 0.5)) / 65535.0;
}

float pathTexel(vec2 c, float k) {
  return u16(texture(uPath, vec2((c.x * 4.0 + k + 0.5) / 256.0, (c.y + 0.5) / 64.0)));
}

vec4 cell(vec2 c) {
  return vec4(pathTexel(c, 0.0) * 2.0 - 0.5, pathTexel(c, 1.0) * 256.0,
              pathTexel(c, 2.0) * 6.28318531 - 3.14159265, pathTexel(c, 3.0) * 0.2);
}

float fieldCell(vec2 c) {
  return u16(texture(uField, (c + 0.5) / 64.0)) * 2.0 - 1.0;
}

float author(vec4 path, float time, float pathLength) {
  float on = step(1.0, time) * (1.0 - step(7.55, time));
  float taper = sm((path.x * pathLength + 16.0) / 16.0) *
                sm(((1.0 - path.x) * pathLength + 16.0) / 16.0);
  float band = (1.0 - seg(path.y, 20.0, 33.0)) * taper;
  float reverseBand = (1.0 - seg(path.y, 21.0, 34.0)) * taper;
  float forwardLead = sqrt(max(0.0, 33.0 * 33.0 - path.y * path.y)) / pathLength;
  float reverseLead = sqrt(max(0.0, 34.0 * 34.0 - path.y * path.y)) / pathLength;
  float forwardArrival =
      1.0 + 1.76 * (0.5 - sin(asin(clamp(1.0 - 2.0 * (path.x - forwardLead), -1.0, 1.0)) / 3.0));
  float reverseArrival =
      3.0 + 1.76 * (0.5 - sin(asin(clamp(1.0 - 2.0 * (1.0 - path.x - reverseLead), -1.0, 1.0)) / 3.0));
  float forward = seg(time, forwardArrival, forwardArrival + 0.09);
  float backward = seg(time, reverseArrival, reverseArrival + 0.09);
  float light = clamp((cos(path.z) * 0.8 - sin(path.z) * 0.6) / 0.85, -1.0, 1.0);
  float bright = (0.03 + 0.45 * light) * band * forward;
  float dark = (0.03 - 0.45 * light) * reverseBand * backward;
  float relax = 1.0 - seg(time, 5.75 + path.w, 7.55);
  return 1.0 + (bright * (1.0 - backward) + dark) * relax * on;
}

vec3 unpremul(vec4 c, vec3 fallback) {
  return c.a > 0.95 ? c.rgb / c.a : fallback;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec4 base = texture(uAtlas, p / kSize);
  vec2 q = clamp(p / kSize * 63.0, 0.0, 63.0);
  vec2 a = floor(q);
  vec2 b = min(a + 1.0, vec2(63.0));
  vec2 f = fract(q);
  vec4 path = mix(mix(cell(a), cell(vec2(b.x, a.y)), f.x),
                  mix(cell(vec2(a.x, b.y)), cell(b), f.x), f.y);
  float delta = (author(path, uTimes.x, uTimes.z) - 1.0) * uTimes.w;
  float manual = mix(mix(fieldCell(a), fieldCell(vec2(b.x, a.y)), f.x),
                     mix(fieldCell(vec2(a.x, b.y)), fieldCell(b), f.x), f.y);
  delta += manual * uTint.w;
  float ratio = clamp(1.0 + delta * uTimes.y, 0.53, 1.55);
  float dark = clamp((1.0 - ratio) / 0.42, 0.0, 1.0);
  vec3 color = base.rgb / max(base.a, 0.00001);
  float theta = 0.6 + 0.52 * sin(0.043 * p.x + 0.019 * p.y) + 0.35 * sin(0.028 * p.y - 0.016 * p.x);
  vec2 normal = vec2(-sin(theta), cos(theta)) * 0.6;
  vec3 c0 = unpremul(texture(uAtlas, (p - normal) / kSize), color);
  vec3 c1 = unpremul(texture(uAtlas, (p + normal) / kSize), color);
  color = (color + (color - (c0 + c1) * 0.5) * (0.12 * dark)) * ratio;
  color *= uTint.rgb;
  fragColor = vec4(clamp(color, 0.0, 1.0) * base.a, base.a);
}
