#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The badge materials of PrismaticGameProfileShaders.metal (gold, enamel, native diamond).
// Coordinates are the artwork view's own points: 114 x 126 (gold, enamel) or 114 x 114 (diamond).
uniform vec4 uFit;    // where the contained image lies: x, y, w, h
uniform vec4 uOptics; // phase, power, -, mode (0 gold, 1 enamel, 2 diamond)
uniform sampler2D uImage;

out vec4 fragColor;

float sq(float x) { return x * x; }
vec3 sq3(vec3 x) { return x * x; }

vec4 sampleAt(vec2 p) {
  vec2 uv = (p - uFit.xy) / uFit.zw;
  float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
  return texture(uImage, clamp(uv, 0.0, 1.0)) * inside;
}

vec4 samplePicture(vec2 uv) {
  float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
  vec4 value = texture(uImage, clamp(uv, 0.0, 1.0)) * inside;
  return vec4(value.a > 0.001 ? value.rgb / value.a : vec3(0.0), value.a);
}

float cross2(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }

float triangleMask(vec2 p, vec2 a, vec2 b, vec2 c) {
  vec2 ab = b - a;
  vec2 bc = c - b;
  vec2 ca = a - c;
  float dist = min(min(cross2(ab, p - a) / length(ab), cross2(bc, p - b) / length(bc)), cross2(ca, p - c) / length(ca));
  return smoothstep(-0.002, 0.002, dist);
}

vec4 gold(vec2 p, float phase, float power) {
  vec4 src = sampleAt(p);
  float a = src.a;
  vec3 base = a > 0.001 ? src.rgb / a : vec3(0.0);
  vec2 uv = p / vec2(114.0, 126.0);
  float metal = smoothstep(0.05, 0.24, base.r - base.b) * smoothstep(0.02, 0.18, base.g - base.b);
  float travel = clamp((phase - 0.10) / 0.55, 0.0, 1.0);
  float x = 0.20 + 0.65 * (1.0 - pow(1.0 - travel, 3.0));
  float y = 0.48 - 0.05 * sin(travel * 3.141593);
  vec2 d = uv - vec2(x, y);
  float core = exp(-dot(d / vec2(0.034, 0.034), d / vec2(0.034, 0.034)) * 1.4);
  float strike = exp(-sq((d.x + 0.62 * d.y) / 0.014)) * exp(-sq(d.y / 0.12));
  float crossing = exp(-sq((d.x - 1.15 * d.y) / 0.012)) * exp(-sq(d.x / 0.095));
  float shoulder = exp(-dot(d / vec2(0.13, 0.16), d / vec2(0.13, 0.16)) * 1.8);
  float baseCatch = exp(-sq((uv.x - (0.22 + 0.62 * phase)) / 0.14) - sq((uv.y - 0.745) / 0.024));
  float specular = power * metal * (0.98 * core + 0.92 * strike + 0.58 * crossing);
  vec3 color = mix(base, vec3(1.0, 0.99, 0.80), clamp(specular, 0.0, 0.98));
  color += power * metal * (baseCatch * vec3(0.30, 0.23, 0.08) + shoulder * vec3(0.16, 0.12, 0.035));
  return vec4(clamp(color, 0.0, 1.0) * a, a);
}

vec4 enamel(vec2 p, float phase, float power) {
  vec4 src = sampleAt(p);
  float a = src.a;
  vec3 base = a > 0.001 ? src.rgb / a : vec3(0.0);
  vec2 uv = p / vec2(114.0, 126.0);
  vec4 horizontal = sampleAt(p + vec2(2.3, 0.0));
  vec4 vertical = sampleAt(p + vec2(0.0, 2.3));
  vec3 hx = horizontal.rgb / max(horizontal.a, 0.001);
  vec3 vy = vertical.rgb / max(vertical.a, 0.001);
  float boundary = max(length(base - hx), length(base - vy));
  float bevel = smoothstep(0.025, 0.19, boundary);
  float angle = (atan(uv.y - 0.49, uv.x - 0.5) + 3.141593) / 6.283186;
  float delta = abs(angle - phase);
  delta = min(delta, 1.0 - delta);
  float tracing = exp(-sq(delta / 0.15));
  float teal = smoothstep(0.04, 0.22, base.b - base.r) * smoothstep(0.0, 0.08, base.g - base.b * 0.72);
  float inset = exp(-sq((length((uv - vec2(0.50, 0.48)) * vec2(1.0, 0.78)) - (0.43 - 0.32 * phase)) / 0.065));
  float amount = power * teal * (0.98 * tracing * (0.78 + 0.22 * bevel) + 0.32 * inset);
  vec3 color = mix(base, vec3(0.84, 1.0, 0.99), clamp(amount, 0.0, 0.96));
  return vec4(color * a, a);
}

vec4 diamond(vec2 nativeUV, float phase, float rawPower) {
  float power = clamp(rawPower, 0.0, 1.0);
  vec2 uv = (nativeUV - vec2(0.5)) * vec2(1.0, 512.0 / 408.0) + vec2(0.5);
  vec4 base = samplePicture(uv);
  vec2 sourceSize = vec2(512.0, 408.0);
  vec2 leftTip = vec2(80.0, 169.0) / sourceSize;
  vec2 leftCrown = vec2(145.0, 105.0) / sourceSize;
  vec2 tableLeft = vec2(197.0, 120.0) / sourceSize;
  vec2 tableRight = vec2(316.0, 120.0) / sourceSize;
  vec2 rightCrown = vec2(366.0, 103.0) / sourceSize;
  vec2 rightTip = vec2(431.0, 169.0) / sourceSize;
  vec2 girdleLeft = vec2(174.0, 189.0) / sourceSize;
  vec2 girdleCentre = vec2(256.0, 189.0) / sourceSize;
  vec2 girdleRight = vec2(338.0, 189.0) / sourceSize;
  vec2 tip = vec2(256.0, 341.0) / sourceSize;
  float upperLeft = min(1.0, triangleMask(uv, leftTip, leftCrown, tableLeft) + triangleMask(uv, leftTip, tableLeft, girdleLeft));
  float upperCentre = min(1.0, triangleMask(uv, tableLeft, tableRight, girdleRight) + triangleMask(uv, tableLeft, girdleRight, girdleLeft));
  float upperRight = min(1.0, triangleMask(uv, tableRight, rightCrown, rightTip) + triangleMask(uv, tableRight, rightTip, girdleRight));
  float lowerLeft = triangleMask(uv, leftTip, girdleLeft, tip);
  float centreLeft = triangleMask(uv, girdleLeft, girdleCentre, tip);
  float centreRight = triangleMask(uv, girdleCentre, girdleRight, tip);
  float lowerRight = triangleMask(uv, girdleRight, rightTip, tip);
  float sum = upperLeft + upperCentre + upperRight + lowerLeft + centreLeft + centreRight + lowerRight;
  float table = max(0.0, 1.0 - sum);
  float total = max(0.001, table + sum);
  float facet = (upperLeft + 2.0 * upperRight + 3.0 * upperCentre + 4.0 * (lowerLeft + centreLeft) + 5.0 * (centreRight + lowerRight)) / total;
  vec3 plane = normalize((table * vec3(0.0, -0.8, 0.6) + upperLeft * vec3(-0.65, -0.35, 0.67) +
    upperCentre * vec3(0.0, -0.4, 0.91) + upperRight * vec3(0.72, -0.3, 0.62) +
    lowerLeft * vec3(-0.72, 0.48, 0.5) + centreLeft * vec3(-0.35, 0.65, 0.67) +
    centreRight * vec3(0.36, 0.65, 0.67) + lowerRight * vec3(0.72, 0.48, 0.5)) / total);
  vec3 light = normalize(vec3((-1.0 + 2.0 * phase) * 0.65 + 0.25, (-0.35 + 0.45 * phase) * 0.65 - 0.25, 1.0));
  float sweep = clamp(((-1.0 + 2.0 * phase) + 1.0) * 0.5, 0.0, 1.0);
  float facing = 0.5 + 0.5 * cos(facet * 1.72 - sweep * 6.2831853);
  float response = smoothstep(0.24, 0.92, facing) * power * (0.75 + 0.25 * max(0.0, dot(plane, light)));
  vec2 shift = vec2(1.5, -0.45) * response / 114.0 * vec2(1.0, 512.0 / 408.0);
  vec4 red = samplePicture(uv + shift);
  vec4 blue = samplePicture(uv - shift);
  vec3 dispersed = vec3(red.a > 0.001 ? red.r : base.r, base.g, blue.a > 0.001 ? blue.b : base.b);
  vec3 spectrum = vec3(0.5) + 0.5 * cos(vec3(0.0, 2.1, 4.2) + facet * 1.13 - sweep * 4.2);
  vec3 tint = vec3(0.15, 0.76, 1.0) + spectrum * vec3(0.52, 0.18, 0.43);
  vec3 rgb = mix(base.rgb, dispersed, 0.7 * response);
  rgb = mix(rgb, tint, 0.46 * response);
  rgb += response * vec3(0.08, 0.15, 0.18);
  rgb = clamp(rgb, vec3(0.0), vec3(1.0));
  // One curved spectral fan below the tip.
  vec2 point = nativeUV * 114.0;
  float dx = point.x - 57.0;
  float arcY = 93.5 + 0.0075 * dx * dx;
  float normal = (point.y - arcY) / sqrt(1.0 + 0.000225 * dx * dx);
  float q = dx / 30.0;
  float taper = exp(-q * q * q * q * 1.6);
  float band = exp(-0.5 * normal * normal / (1.4 * 1.4));
  float shoulder = exp(-0.5 * normal * normal / (3.2 * 3.2));
  vec3 spectrumFan = exp(-0.5 * sq3((vec3(normal) - vec3(1.0, 0.0, -1.0)) / 1.25));
  vec3 fanColour = mix(vec3(0.30, 0.85, 1.0), spectrumFan / max(max(spectrumFan.r, spectrumFan.g), max(spectrumFan.b, 0.001)), 0.8);
  float fanAlpha = power * taper * (0.52 * band + 0.07 * shoulder) * (1.0 - base.a);
  return vec4(rgb * base.a + fanColour * fanAlpha, base.a + fanAlpha);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float mode = uOptics.w;
  if (mode > 1.5) {
    fragColor = diamond(p / 114.0, uOptics.x, uOptics.y);
  } else if (mode > 0.5) {
    fragColor = enamel(p, uOptics.x, uOptics.y);
  } else {
    fragColor = gold(p, uOptics.x, uOptics.y);
  }
}
