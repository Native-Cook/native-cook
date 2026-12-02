#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec3 uL;        // filament x, y (pt), depth in front of the page (pt)
uniform vec3 uCol;      // the light's colour × output, display-referred
uniform vec4 uCard;
uniform vec4 uChipL;
uniform vec4 uChipR;
uniform vec4 uTab;
uniform vec4 uRad;      // corner radii: card, chips, tab, -

float sdRR(vec2 p, vec4 r, float rad) {
  vec2 c = r.xy + r.zw*0.5;
  vec2 q = abs(p - c) - r.zw*0.5 + rad;
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rad;
}

vec3 lit(vec2 p, vec4 r, float rad, float albedo) {
  float sd = sdRR(p, r, rad);
  if (sd > 0.75) return vec3(0.0);
  float e = 0.6;
  vec2 g = normalize(vec2(sdRR(p + vec2(e, 0.0), r, rad) - sdRR(p - vec2(e, 0.0), r, rad),
                              sdRR(p + vec2(0.0, e), r, rad) - sdRR(p - vec2(0.0, e), r, rad)) + 1e-5);
  float cov = clamp(0.5 - sd, 0.0, 1.0);
  float t = clamp(-sd/6.0, 0.0, 1.0);
  vec3 n = normalize(vec3(g*(1.0 - t)*1.6, 0.25 + t));
  vec3 Lv = vec3(uL.xy - p, uL.z);
  float d2 = dot(Lv, Lv);
  vec3 l = Lv*inversesqrt(d2);
  float att = uL.z*uL.z/d2;
  float diff = max(dot(n, l), 0.0)*att;
  float spec = pow(max(dot(reflect(-l, n), vec3(0.0, 0.0, 1.0)), 0.0), 18.0)*sqrt(att)*(1.0 - t);
  // the faces take a little, the bevels facing the bulb most
  return uCol*(albedo*diff*mix(1.0, 0.2, t) + 0.6*spec)*cov;
}

vec4 effect(vec2 p) {
  vec3 c = lit(p, uCard, uRad.x, 0.32) + lit(p, uChipL, uRad.y, 0.4) + lit(p, uChipR, uRad.y, 0.4) + lit(p, uTab, uRad.z, 0.25);
  // a pixel of zero alpha is dropped when the canvas is composited: give the light a little coverage
  float a = clamp(max(c.r, max(c.g, c.b))*0.3, 0.0, 1.0);
  return vec4(vec3(c), float(a));
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
