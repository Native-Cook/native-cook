#include <flutter/runtime_effect.glsl>

// Swipe Flip Word, ported from the Metal `swipeFlipWordRoll`: the word is printed on every face of a
// square prism lying along it, one prism per column of pixels. Each column turns about its horizontal
// axis (R behind the screen) by its own angle, so a turn that starts on one side and travels to the
// other twists the word like a ribbon. Seen through a camera F in front of the screen.

uniform vec2 uSize;  // the flat word layer, points
uniform vec4 uGeo;   // (cx, cy, R, F): camera centre x, the glyphs' centre y, the prism's half side, focal length
uniform vec4 uWord;  // (left, width, direction +-1, -)
uniform vec4 uRoll;  // (a, b, sign +-1, overshoot)
uniform sampler2D uLayer;

out vec4 fragColor;

// easeInOutBack with overshoot c1 (c1 = 0 is a cubic ease-in-out).
float flipEase(float x, float c1) {
  float c2 = c1 * 1.525;
  if (x < 0.5) {
    float t = 2.0 * x;
    return t * t * ((c2 + 1.0) * t - c2) / 2.0;
  }
  float t = 2.0 * x - 2.0;
  return (t * t * ((c2 + 1.0) * t + c2) + 2.0) / 2.0;
}

float flipAngle(float x) {
  float u = clamp((x - uWord.x) / uWord.y, 0.0, 1.0);
  if (uWord.z < 0.0) { u = 1.0 - u; }
  float q = clamp(uRoll.x - u * uRoll.y, 0.0, 1.0);
  return uRoll.z * 1.5707963 * flipEase(q, uRoll.w);
}

vec4 layerAt(vec2 p) {
  vec2 uv = p / uSize;
  float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  return texture(uLayer, uv) * inside;
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  float cx = uGeo.x;
  float cy = uGeo.y;
  float R = uGeo.z;
  float F = uGeo.w;
  float d = pos.y - cy;
  vec4 result = vec4(0.0);
  float nearest = -1e9;
  for (int k = -1; k <= 2; k++) {
    float x = pos.x;
    float v = 0.0;
    float z = 0.0;
    float psi = 0.0;
    // The column's angle depends on the source x, which depends on the depth: three rounds settle it.
    for (int i = 0; i < 3; i++) {
      psi = flipAngle(x) - float(k) * 1.5707963;
      float s = sin(psi);
      float c = cos(psi);
      v = -(F * R * s + d * (F + R - R * c)) / (d * s + F * c);
      z = -R + R * c - v * s;
      x = cx + (pos.x - cx) * (F - z) / F;
    }
    float c = cos(psi);
    if (c <= 0.001 || abs(v) > R || z <= nearest) { continue; }
    nearest = z;
    vec4 color = layerAt(vec2(x, cy - v));
    // Faces turned away from the viewer are darker.
    float shade = 0.55 + 0.45 * c;
    result = vec4(color.rgb * shade, color.a);
  }
  fragColor = result;
}
