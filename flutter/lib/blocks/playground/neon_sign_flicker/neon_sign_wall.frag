#include <flutter/runtime_effect.glsl>

// The brick wall lit by a faint cold street light from above and by the sign's own glow (a port
// of NeonSignFlicker.metal). The glow comes from a baked image holding each word's light in one
// channel (red = "open", green = "late", blue = the glass) in the sign's frame, so the light
// swings with the sign. uWallSize is the area the albedo image covers (pt), uSpillRect the area
// (sign points) the light image covers; outside it there is no light.

uniform vec2 uSize;
uniform vec2 uWallSize;
uniform vec4 uSpillRect;
uniform vec2 uPivotW;
uniform vec2 uPivotL;
uniform vec2 uRot;
uniform vec3 uLevel;
uniform vec3 uC0;
uniform vec3 uC1;
uniform vec3 uC2;
uniform sampler2D uWall;
uniform sampler2D uSpill;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec3 albedo = texture(uWall, clamp(p / uWallSize, vec2(0.0), vec2(1.0))).rgb;
  vec2 d = p - uPivotW;
  vec2 q = uPivotL + vec2(uRot.x * d.x + uRot.y * d.y, -uRot.y * d.x + uRot.x * d.y);
  vec2 uv = (q - uSpillRect.xy) / uSpillRect.zw;
  // Outside the baked area there is no light (Metal's clamp_to_zero): a 0/1 factor, no branch.
  vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
  vec3 s = texture(uSpill, clamp(uv, vec2(0.0), vec2(1.0))).rgb * inside.x * inside.y;
  // SwiftUI sums the baked light in linear light and stores it encoded, which lifts its soft
  // fall-off; this curve keeps the peak and matches the recording's wall (measured).
  s = pow(s, vec3(1.0 / 1.7));
  vec3 light = s.r * uLevel.x * uC0 + s.g * uLevel.y * uC1 + s.b * uLevel.z * uC2;
  float v = p.y / uSize.y;
  vec2 c = (p - 0.5 * uSize) / uSize;
  float ambient = (0.07 + 0.11 * (1.0 - v)) * (1.0 - 0.9 * dot(c, c));
  vec3 col = albedo * (ambient * vec3(0.78, 0.86, 1.0) + light * 2.4) + light * 0.035;
  col = col / (1.0 + 0.25 * col);
  fragColor = vec4(col, 1.0);
}
