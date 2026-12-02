#include <flutter/runtime_effect.glsl>

// Scrub Number Field: the photo's adjustments (Swift's scrubNumberFieldGrade, same maths).
// The image is drawn aspect-filled in the rect (origin, size); warmth -1..1, exposure in stops,
// vignette 0..1, graded in Display P3 with the sRGB curve and brought back to sRGB.

uniform vec2 uOrigin;
uniform vec2 uSize;
uniform vec2 uImage;
uniform float uExposure;
uniform float uWarmth;
uniform float uVignette;
uniform float uDpr;
uniform sampler2D uPhoto;

out vec4 fragColor;

vec3 toLinear(vec3 c) {
  vec3 a = abs(c);
  vec3 lo = a / 12.92;
  vec3 hi = pow((a + 0.055) / 1.055, vec3(2.4));
  return sign(c) * mix(lo, hi, step(vec3(0.04045), a));
}

vec3 toEncoded(vec3 lin) {
  vec3 a = abs(lin);
  vec3 lo = a * 12.92;
  vec3 hi = 1.055 * pow(a, vec3(1.0 / 2.4)) - 0.055;
  return sign(lin) * mix(lo, hi, step(vec3(0.0031308), a));
}

vec3 shoulder(vec3 x) {
  vec3 over = max(x - 0.7, 0.0);
  return min(x, vec3(0.7)) + 0.3 * (1.0 - exp(-over / 0.3));
}

float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

vec3 srgbToP3(vec3 c) {
  return vec3(
      dot(c, vec3(0.8224621, 0.1775380, 0.0)),
      dot(c, vec3(0.0331941, 0.9668058, 0.0)),
      dot(c, vec3(0.0170827, 0.0723974, 0.9105199)));
}

vec3 p3ToSrgb(vec3 c) {
  return vec3(
      dot(c, vec3(1.2249401, -0.2249404, 0.0)),
      dot(c, vec3(-0.0420569, 1.0420571, 0.0)),
      dot(c, vec3(-0.0196376, -0.0786361, 1.0982735)));
}

void main() {
  vec2 position = FlutterFragCoord().xy - uOrigin;
  float k = max(uSize.x / uImage.x, uSize.y / uImage.y);
  vec2 shown = uImage * k;
  vec2 uv = (position - (uSize - shown) * 0.5) / shown;
  vec4 color = texture(uPhoto, uv);

  vec3 p3 = toEncoded(srgbToP3(toLinear(color.rgb)));
  vec3 lin = toLinear(clamp(p3, 0.0, 1.0));

  vec3 wb = vec3(1.0 + 0.50 * uWarmth, 1.0 + 0.06 * uWarmth, 1.0 - 0.60 * uWarmth);
  wb /= dot(wb, vec3(0.2126, 0.7152, 0.0722));
  lin *= wb;

  lin *= exp2(1.35 * uExposure - 0.75);

  vec2 q = position / uSize - 0.5;
  float d = length(q) * 1.41421;
  lin *= 1.0 - 0.95 * uVignette * smoothstep(0.18, 0.92, d);

  vec3 rgb = toEncoded(shoulder(max(lin, 0.0)));
  vec2 px = position * uDpr;
  rgb += (ign(px) + ign(px + vec2(41.0, 17.0)) - 1.0) / 255.0;
  rgb = clamp(rgb, 0.0, 1.0);

  vec3 outc = toEncoded(p3ToSrgb(toLinear(rgb)));
  fragColor = vec4(outc, 1.0) * color.a;
}
