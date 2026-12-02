#include <flutter/runtime_effect.glsl>

// Lights the height map like sand under a low sun (with ridge shadows), and draws the stones and
// their moss analytically, so the stones' long soft shadows fall across the grooves. Ported from
// ZenSandGarden.metal / SAND_AGSL with the same maths. Coordinates are design points.

uniform vec2 uSize;
uniform vec2 uMapSize;
uniform vec3 uSun;
uniform vec3 uSunColor;
uniform vec3 uAmbient;
uniform vec4 aPos;
uniform vec4 aShape;
uniform vec2 aShape2;
uniform vec4 aTint;
uniform vec4 bPos;
uniform vec4 bShape;
uniform vec2 bShape2;
uniform vec4 bTint;
uniform vec4 cPos;
uniform vec4 cShape;
uniform vec2 cShape2;
uniform vec4 cTint;
uniform float uTime;
uniform sampler2D uHeight;

out vec4 fragColor;

float zHash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float zNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(zHash(i), zHash(i + vec2(1.0, 0.0)), u.x),
             mix(zHash(i + vec2(0.0, 1.0)), zHash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float zFbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 3; i++) {
    v += a * zNoise(p);
    p = p * 2.07 + 13.1;
    a *= 0.5;
  }
  return v;
}

// Works with reversed edges too, like Skia's.
float zSmooth(float e0, float e1, float x) {
  float t = clamp((x - e0) / (e1 - e0), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

float sandH(vec2 p) {
  return texture(uHeight, p / uMapSize).r;
}

float stoneD(vec2 p, vec4 pos, vec4 shp, vec2 shp2) {
  vec2 q = p - pos.xy;
  float l = length(q);
  if (l > pos.z * 1.7) return 9.0;
  float th = atan(q.y, q.x);
  float r = pos.z * (1.0 + shp.x * cos(2.0 * th + shp.y) + shp.z * cos(3.0 * th + shp.w) + shp2.x * cos(5.0 * th + shp2.y));
  return l / r;
}

float domeH(float d, float h) {
  return h * pow(max(1.0 - d * d, 0.0), 0.45);
}

float stonesH(vec2 p) {
  float a = domeH(stoneD(p, aPos, aShape, aShape2), aPos.w);
  float b = domeH(stoneD(p, bPos, bShape, bShape2), bPos.w);
  float c = domeH(stoneD(p, cPos, cShape, cShape2), cPos.w);
  return max(a, max(b, c));
}

vec3 stoneColor(vec2 p, float d, vec4 pos, vec4 shp, vec2 shp2, vec3 tint) {
  float e = 0.8;
  float hx0 = domeH(stoneD(p - vec2(e, 0.0), pos, shp, shp2), pos.w);
  float hx1 = domeH(stoneD(p + vec2(e, 0.0), pos, shp, shp2), pos.w);
  float hy0 = domeH(stoneD(p - vec2(0.0, e), pos, shp, shp2), pos.w);
  float hy1 = domeH(stoneD(p + vec2(0.0, e), pos, shp, shp2), pos.w);
  vec3 n = normalize(vec3((hx0 - hx1) / (2.0 * e), (hy0 - hy1) / (2.0 * e), 1.0));
  float grain = zFbm(p * 0.08 + pos.xy * 0.013);
  float vein = zSmooth(0.46, 0.5, zFbm(p * vec2(0.05, 0.16) + pos.yx * 0.02)) * 0.1;
  vec3 alb = tint * (0.8 + 0.4 * grain) * (1.0 - vein);
  float speck = zHash(floor(p * 1.6) + pos.xy);
  alb *= 1.0 - 0.35 * step(0.92, speck);
  alb = mix(alb, min(alb * 1.55, vec3(1.0)), step(0.975, zHash(floor(p * 1.6) + pos.yx)));
  float wrapL = clamp((dot(n, uSun) + 0.25) / 1.25, 0.0, 1.0);
  vec3 hv = normalize(uSun + vec3(0.0, 0.0, 1.0));
  float spec = pow(max(dot(n, hv), 0.0), 30.0) * 0.2;
  float ao = 0.5 + 0.5 * zSmooth(1.0, 0.72, d);
  return alb * (uAmbient * (0.45 + 0.55 * n.z) * ao + uSunColor * wrapL * 1.05) + uSunColor * spec;
}

float mossMask(vec2 p, float d, float amount, float seed) {
  if (amount <= 0.0 || d > 1.7) return 0.0;
  float reach = 1.0 + amount * (0.02 + 0.24 * zFbm(p * 0.06 + seed));
  float patches = zSmooth(0.3, 0.52, zFbm(p * 0.05 + seed * 1.7));
  float foot = zSmooth(0.82, 0.94, d);
  float fuzz = zNoise(p * 0.9 + seed) - 0.5;
  return clamp((reach - d) * 14.0 + fuzz * 1.8, 0.0, 1.0) * patches * foot;
}

vec3 mossColor(vec2 p, float shade, float m) {
  float c = zFbm(p * 0.45);
  vec3 alb = mix(vec3(0.11, 0.15, 0.07), vec3(0.34, 0.38, 0.15), c);
  alb = mix(vec3(0.36, 0.33, 0.2), alb, zSmooth(0.0, 0.7, m));
  float b0 = zNoise(p * 1.4);
  float bx = zNoise(p * 1.4 + vec2(0.6, 0.0)) - b0;
  float by = zNoise(p * 1.4 + vec2(0.0, 0.6)) - b0;
  vec3 n = normalize(vec3(-bx * 2.0, -by * 2.0, 1.0));
  float lit = max(dot(n, uSun), 0.0);
  return alb * (uAmbient * 0.75 + uSunColor * lit * (0.25 + 0.75 * shade) * 1.5);
}

vec4 effect(vec2 p) {
  float dA = stoneD(p, aPos, aShape, aShape2);
  float dB = stoneD(p, bPos, bShape, bShape2);
  float dC = stoneD(p, cPos, cShape, cShape2);
  float dMin = min(dA, min(dB, dC));
  vec2 toSun = normalize(uSun.xy);
  float tanE = uSun.z / max(length(uSun.xy), 0.001);

  float stoneShadow = 1.0;
  vec3 col = vec3(0.0);
  if (dMin > 0.96) {
    float D = 5.0;
    float h = sandH(p);
    float hl = sandH(p - vec2(1.0, 0.0));
    float hr = sandH(p + vec2(1.0, 0.0));
    float hu = sandH(p - vec2(0.0, 1.0));
    float hd = sandH(p + vec2(0.0, 1.0));
    vec3 n = normalize(vec3((hl - hr) * D * 0.5, (hu - hd) * D * 0.5, 1.0));
    float g = zHash(floor(p * 2.0));
    float g2 = zHash(floor(p * 2.0) + 17.0);
    n = normalize(n + vec3(g - 0.5, g2 - 0.5, 0.0) * 0.14);
    float lit = max(dot(n, uSun), 0.0);
    float occl = 0.0;
    for (int i = 1; i <= 5; i++) {
      float s = float(i) * 1.3;
      occl = max(occl, (sandH(p + toSun * s) - h) * D - s * tanE);
    }
    float sandShadow = 1.0 - zSmooth(0.0, 0.8, occl);
    for (int i = 1; i <= 12; i++) {
      float s = float(i) * 8.0;
      float pen = 1.5 + s * 0.14;
      stoneShadow = min(stoneShadow, zSmooth(-pen, pen, s * tanE - stonesH(p + toSun * s)));
    }
    float contact = 1.0 - 0.4 * (1.0 - zSmooth(1.0, 1.3, dMin));
    vec3 alb = vec3(0.9, 0.82, 0.68) * (0.94 + 0.12 * zFbm(p * 0.011));
    alb *= 0.93 + 0.07 * g;
    alb *= 0.84 + 0.16 * zSmooth(0.12, 0.55, h);
    float shade = min(sandShadow, stoneShadow);
    col = alb * (uAmbient * (0.5 + 0.5 * n.z) * contact + uSunColor * lit * shade * 1.15 * contact);
    float twinkle = 0.5 + 0.5 * sin(uTime + g2 * 40.0);
    col += uSunColor * step(0.994, g) * lit * shade * 0.6 * twinkle;
  }
  if (dA < 1.0) col = mix(col, stoneColor(p, dA, aPos, aShape, aShape2, aTint.rgb), clamp((1.0 - dA) * aPos.z / 0.7, 0.0, 1.0));
  if (dB < 1.0) col = mix(col, stoneColor(p, dB, bPos, bShape, bShape2, bTint.rgb), clamp((1.0 - dB) * bPos.z / 0.7, 0.0, 1.0));
  if (dC < 1.0) col = mix(col, stoneColor(p, dC, cPos, cShape, cShape2, cTint.rgb), clamp((1.0 - dC) * cPos.z / 0.7, 0.0, 1.0));
  float moss = max(mossMask(p, dA, aTint.a, 3.1), max(mossMask(p, dB, bTint.a, 7.7), mossMask(p, dC, cTint.a, 12.4)));
  if (moss > 0.0) col = mix(col, mossColor(p, dMin < 1.0 ? 1.0 : stoneShadow, moss), moss * 0.94);

  col = (1.0 - exp(-col * 1.7)) * 1.1;
  vec2 v = (p / uSize - 0.5) * vec2(1.15, 0.85);
  col *= 1.0 - 0.22 * zSmooth(0.3, 0.75, length(v));
  return vec4(col, 1.0);
}

void main() {
  fragColor = effect(FlutterFragCoord().xy);
}
