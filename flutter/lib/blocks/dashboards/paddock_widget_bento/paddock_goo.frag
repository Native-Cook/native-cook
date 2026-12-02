#version 460 core
#include <flutter/runtime_effect.glsl>

// Gooey neighbours (Swift PaddockWidgetBentoGoo.metal over a blurred layer of the three capsules):
// alpha' = gain * alpha - bias on the blurred cover, colours kept. The Gaussian blur of each capsule
// is evaluated in closed form from its distance (the blurred edge of a half-plane, a logistic fit
// of the normal CDF), so the threshold edge stays sharp at any device scale.
// Coordinates are the 402-point reference grid (drawn under the canvas scale).

uniform vec4 uCard[3]; // centre x, centre y, rotation (radians), scale
uniform vec4 uMisc;    // opacity, blur sigma, gain, bias

out vec4 fragColor;

float sdCapsuleRect(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

float cover(vec2 p, vec4 card) {
  vec2 d = p - card.xy;
  float c = cos(card.z);
  float s = sin(card.z);
  vec2 l = vec2(c * d.x + s * d.y, -s * d.x + c * d.y) / card.w;
  float dist = sdCapsuleRect(l, vec2(93.0, 31.0), 31.0) * card.w;
  return 1.0 / (1.0 + exp(1.702 * dist / uMisc.y));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float a0 = cover(p, uCard[0]);
  float a1 = cover(p, uCard[1]);
  float a2 = cover(p, uCard[2]);
  float a = 1.0 - (1.0 - a0) * (1.0 - a1) * (1.0 - a2);
  float sum = a0 + a1 + a2 + 0.00001;
  vec3 rgb = (a0 * vec3(50.0, 33.0, 252.0) + a1 * vec3(254.0, 63.0, 3.0) + a2 * vec3(255.0, 218.0, 38.0)) / (255.0 * sum);
  float na = clamp(uMisc.z * a - uMisc.w, 0.0, 1.0) * uMisc.x;
  fragColor = vec4(rgb * na, na);
}
