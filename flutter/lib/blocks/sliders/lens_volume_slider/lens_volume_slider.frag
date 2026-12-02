#version 460 core
#include <flutter/runtime_effect.glsl>

// Swift's lensVolumeSliderRefraction, sampling the plate photo itself (the layer it reads is the
// drifting, zoomed, mirrored plate) instead of a snapshot. Works in the 402-wide design space.
uniform vec4 uPlate; // image origin x, y, design units per image pixel, tile width
uniform vec4 uView;  // zoom centre x, y, zoom, dim
uniform vec4 uOff;   // drift offset x, y, scale (screen points per design unit), unused
uniform vec4 uBall;  // centre x, y, radius, gain
uniform vec4 uMisc;  // marble, unused
uniform sampler2D uImg;

out vec4 fragColor;

const vec2 imgSize = vec2(1206.0, 2622.0);

float sstep(float a, float b, float x) {
  float k = clamp((x - a) / (b - a), 0.0, 1.0);
  return k * k * (3.0 - 2.0 * k);
}

vec3 plateAt(vec2 p) {
  vec2 q = (p - uView.xy) / uView.z + uView.xy - uOff.xy;
  float w = uPlate.w;
  if (q.x >= w) q.x = 2.0 * w - q.x;
  vec2 uv = clamp((q - uPlate.xy) / uPlate.z / imgSize, vec2(0.0), vec2(1.0));
  vec3 c = texture(uImg, uv).rgb;
  float dim = uView.w;
  float lum = dot(c, vec3(0.2125, 0.7154, 0.0721));
  c = mix(vec3(lum), c, 1.0 - 0.2 * dim) - 0.12 * dim;
  return clamp(c, 0.0, 1.0);
}

vec4 effect(vec2 p) {
  vec2 centre = uBall.xy;
  float radius = uBall.z;
  float gain = uBall.w;
  float marble = uMisc.x;
  // One screen point in design units: the Metal original works in points.
  float pt = 1.0 / uOff.z;
  vec2 d = p - centre;
  float r = length(d);
  float q = clamp(r / max(radius, 0.001), 0.0, 1.0);
  if (r > radius) {
    vec2 samplePoint = p - vec2(0.0, d.y / max(radius, 0.001) * 8.0);
    return vec4(plateAt(samplePoint), 1.0);
  }
  float magnification = mix(gain, 0.85, q * q);
  vec2 samplePoint = centre - d / magnification;
  if (marble > 0.01) {
    vec2 roomPoint = vec2(200.0, 70.0) - d / max(radius, 0.001) * 175.0 * (0.62 + 0.38 * q * q);
    samplePoint = mix(samplePoint, roomPoint, marble);
  }
  vec2 normal = r > 0.001 ? d / r : vec2(1.0, 0.0);
  float dispersion = mix(0.55, 1.25, sstep(0.38, 0.96, q)) * pt;
  float red = plateAt(samplePoint + normal * dispersion).r;
  float green = plateAt(samplePoint).g;
  float blue = plateAt(samplePoint - normal * dispersion).b;
  vec3 colour = vec3(red, green, blue);
  float vignette = 1.0 - 0.12 * q * q;
  float pooled = 0.10 * sstep(1.0, 0.25, length((d - vec2(radius * 0.34, radius * 0.38)) / radius));
  return vec4(colour * vignette + pooled, 1.0);
}

void main() {
  fragColor = effect(FlutterFragCoord().xy);
}
