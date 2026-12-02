#include <flutter/runtime_effect.glsl>

// Swift's windChimeTonesFragment, in logical points (FlutterFragCoord is local).
// U[0] = (time, cx, cy, R), U[1] = (kick, power, glow, 0), U[2..5] = eight rings (age, amplitude).
uniform vec4 U[6];

out vec4 fragColor;

const float PI = 3.14159265;
const float SPEED = 420.0;

float sq(float v) { return v * v; }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float sdSeg(vec2 p, vec2 a, vec2 b) {
  vec2 pa = p - a;
  vec2 ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
vec3 encodeColor(vec3 c) {
  return pow(clamp(c / (vec3(1.0) + max(c - vec3(0.85), vec3(0.0)) * 0.6), vec3(0.0), vec3(1.0)), vec3(1.0 / 2.2));
}

vec3 ringAt(vec3 col, vec2 g, float r, float R, float power) {
  if (g.x < 0.0) return col;
  float front = R + g.x * SPEED;
  float fade = g.y * exp(-g.x * 1.1) * power;
  float dd = r - front;
  return col + lin(vec3(0.98, 0.95, 0.9)) * (exp(-sq(dd / 1.6)) * 0.35 + exp(-sq((dd + 14.0) / 12.0)) * 0.05) * fade;
}

void main() {
  vec2 s = FlutterFragCoord().xy;
  float time = U[0].x;
  vec2 c = U[0].yz;
  float R = U[0].w;
  float kick = U[1].x;
  float power = U[1].y;
  float glow = U[1].z;
  vec2 p = s - c;
  float r = length(p);
  vec3 col = lin(vec3(0.165));
  col += lin(vec3(0.3, 0.29, 0.28)) * exp(-sq(r / (R * 1.9))) * (0.55 + 0.35 * glow) * (0.5 + 0.5 * power);
  for (int i = 0; i < 4; i++) {
    vec4 v = U[2 + i];
    col = ringAt(col, v.xy, r, R, power);
    col = ringAt(col, v.zw, r, R, power);
  }
  float yoke = abs(r - R * 1.1) - 1.6;
  float lower = smoothstep(-0.15, 0.1, p.y / R);
  float post = sdSeg(s, c + vec2(0.0, R * 1.1), c + vec2(0.0, R * 1.78)) - 2.2;
  float foot = length((s - c - vec2(0.0, R * 1.8)) * vec2(1.0, 3.6)) - R * 0.3;
  vec3 brass = lin(vec3(0.78, 0.6, 0.38));
  float floorSh = exp(-sq(length((s - c - vec2(0.0, R * 1.86)) * vec2(0.8, 3.0)) / (R * 0.55)));
  col *= 1.0 - 0.45 * floorSh;
  float stand = 1e9;
  stand = min(stand, (lower > 0.5 ? yoke : 1e9));
  stand = min(stand, post);
  if (foot < 0.0) {
    col = brass * (0.35 + 0.4 * smoothstep(R * 0.3, -R * 0.3, s.x - c.x)) * (0.7 + 0.3 * smoothstep(0.0, -6.0, foot));
  }
  if (stand < 0.0) {
    float lit = 0.55 + 0.45 * smoothstep(1.6, -1.6, stand);
    col = brass * lit * (0.6 + 0.6 * smoothstep(R, -R, s.x - c.x + p.y * 0.4));
  }
  col *= 1.0 - 0.35 * exp(-sq(max(length(p - vec2(10.0, 14.0)) - R, 0.0) / 14.0)) * step(R, r);
  if (r < R + 1.5) {
    vec2 q = p / R;
    float rr = length(q);
    float push = kick * power;
    float dome = 0.12 + 0.45 * push;
    float h = sqrt(max(1.0 - rr * rr, 0.0));
    vec3 n = normalize(vec3(q * dome / max(h, 0.15), 1.0));
    n = normalize(n + vec3(q / max(rr, 0.01) * sin(rr * 18.0 - time * 30.0) * 0.06 * abs(push), 0.0));
    vec3 L = normalize(vec3(-0.55, -0.6, 0.6));
    float diff = max(dot(n, L), 0.0);
    vec2 wv = s * 0.95;
    float tx = 0.5 + 0.5 * sin(wv.x * PI) * sign(sin(wv.y * PI * 0.5));
    float ty = 0.5 + 0.5 * sin(wv.y * PI) * sign(sin(wv.x * PI * 0.5 + PI * 0.5));
    float weave = 0.72 + 0.28 * max(tx, ty);
    vec3 fab = lin(vec3(0.095, 0.095, 0.1)) * weave * (0.55 + 0.9 * diff) * (0.55 + 0.45 * power);
    fab += vec3(1.0) * 0.035 * pow(max(dot(reflect(-L, n), vec3(0.0, 0.0, 1.0)), 0.0), 4.0) * weave * (0.4 + 0.6 * power);
    float rim = exp(-sq((rr - 0.985) / 0.012));
    float rimLit = 0.25 + 0.75 * smoothstep(0.4, -0.8, q.x + q.y);
    fab = mix(fab, lin(vec3(0.55)) * rimLit, rim * 0.9);
    fab *= 1.0 - 0.35 * smoothstep(0.9, 1.0, rr) * (1.0 - rim);
    float a = 1.0 - smoothstep(1.0, 1.0 + 1.2 / R, rr);
    col = mix(col, fab, a);
  }
  fragColor = vec4(encodeColor(col), 1.0);
}
