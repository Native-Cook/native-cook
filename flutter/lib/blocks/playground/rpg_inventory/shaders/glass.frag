#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 mask_rect; uniform sampler2D mask;
uniform vec4 uSurf; uniform float uTopY;

vec4 effect(vec2 fragCoord) {

vec2 pos = fragCoord;
float c0 = texture(mask, (pos - mask_rect.xy) / mask_rect.zw).a;
if (c0 < 0.004) {
  return vec4(0.0, 0.0, 0.0, 0.0);
}
float s1 = 0.0;
float s2 = 0.0;
vec2 g = vec2(0.0, 0.0);
for (int i = 0; i < 8; i++) {
  float a = float(i) * 0.7853982;
  vec2 d = vec2(cos(a), sin(a));
  float n1 = texture(mask, (pos + d * 6.0 - mask_rect.xy) / mask_rect.zw).a;
  float n2 = texture(mask, (pos + d * 17.0 - mask_rect.xy) / mask_rect.zw).a;
  s1 += n1;
  s2 += n2;
  g += d * (1.0 - n2);
}
s1 = s1 / 8.0;
s2 = s2 / 8.0;
float rim = clamp((1.0 - s1) * 1.5 + (1.0 - s2) * 0.55, 0.0, 1.0);
vec2 nrm = g / max(length(g), 0.001);
vec3 lav = vec3(0.8, 0.78, 1.0);
vec3 cyan = vec3(0.78, 0.98, 1.0);
vec3 rimCol = mix(lav, cyan, smoothstep(-0.1, 0.9, nrm.y));
float rimLight = 0.55 + 0.45 * max(nrm.y, 0.0) + 0.25 * max(-nrm.x, 0.0);

float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float above = smoothstep(-4.0, 10.0, ys - pos.y);
float span = uSurf.w;
float lean = uSurf.z * 40.0;
// A tall streak just inside the left wall.
float nearLeft = 1.0 - texture(mask, (pos - vec2(span * 0.13 + lean, 0.0) - mask_rect.xy) / mask_rect.zw).a;
float deepLeft = texture(mask, (pos - vec2(span * 0.05, 0.0) - mask_rect.xy) / mask_rect.zw).a;
float ty = (pos.y - uTopY) / max(uSurf.y - uTopY + span * 0.4, 40.0);
float streak = nearLeft * deepLeft * smoothstep(0.0, 0.2, ty) * (1.0 - smoothstep(0.55, 1.0, ty));
// A small soft window glint up and to the left.
vec2 wp = (pos - vec2(uSurf.x - span * 0.2 + lean, uTopY + span * 0.18)) / vec2(span * 0.08, span * 0.05);
float glint = exp(-dot(wp, wp));

float a = rim * rimLight * 0.42 + above * 0.07 + streak * 0.26 + glint * 0.5;
vec3 col = rimCol * rim * rimLight * 0.42 + lav * above * 0.07 + vec3(1.0) * (streak * 0.26 + glint * 0.5);
a = clamp(a, 0.0, 0.95) * c0;
return vec4(col * c0, a);

}
    

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
