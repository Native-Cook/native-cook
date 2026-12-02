#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 origin;
uniform float cardWidth;
uniform float pixelRatio;
uniform vec3 pageTone;
uniform vec3 leftCore;
uniform vec3 leftEdge;
uniform vec3 lowCore;
uniform vec3 lowEdge;
uniform vec3 highTone;

float sstep(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0.0, 1.0); return k * k * (3.0 - 2.0 * k); }

float auraLamp(vec2 p, vec2 centre, vec2 reach) {
  vec2 q = (p - centre) / reach;
  return exp(-dot(q, q));
}

vec3 auraField(vec2 p, float softness) {
  vec2 q = p / cardWidth;
  // The left lamp leans outwards as it falls, leaving the upper right dark.
  vec2 leftPoint = vec2(q.x + 0.24 * (q.y - 0.64), q.y);
  float leftWide = auraLamp(leftPoint, vec2(-0.04, 0.64), vec2(0.43, 0.64) + softness);
  float leftHot = auraLamp(leftPoint, vec2(-0.04, 0.68), vec2(0.36, 0.43) + softness);
  float lowWide = auraLamp(q, vec2(0.95, 1.31), vec2(0.83, 0.66) + softness);
  float lowHot = auraLamp(q, vec2(0.91, 1.26), vec2(0.48, 0.45) + softness);
  float highGlow = auraLamp(q, vec2(-0.22, -0.02), vec2(0.46, 0.43) + softness);
  vec3 leftLight = mix(leftEdge, leftCore, leftHot) * leftWide;
  vec3 lowLight = mix(lowEdge, lowCore, lowHot) * lowWide;
  return 1.0 - (1.0 - pageTone) * (1.0 - leftLight)
    * (1.0 - lowLight) * (1.0 - highTone * highGlow * 0.46);
}

// The lamps' centres, reaches and exposure, in widget widths: material
// settings of this shader, like the ones in aura-shader.ts.
// The exposed page receives the full lamps. The smoked face above keeps
// its quieter transmission, so lifting the page cannot wash out the pane.
vec3 auraPageField(vec2 p) {
  vec2 q = p / cardWidth;
  float leftWide = auraLamp(q, vec2(-0.06, 0.55), vec2(0.44, q.y < 0.55 ? 0.90 : 0.68)) * 1.08;
  float leftHot = auraLamp(q, vec2(-0.06, 0.85), vec2(0.38, 0.34));
  vec3 leftLight = mix(leftEdge, leftCore, leftHot) * leftWide;
  float poolLeft = auraLamp(q, vec2(0.27, 1.10), vec2(0.44, 0.26));
  float poolRight = auraLamp(q, vec2(0.91, 1.12), vec2(0.53, 0.28));
  // The floor spreads out below the contact pool on a tall screen.
  float fallWidth = mix(0.64, 1.10, sstep(1.15, 1.65, q.y));
  float fall = auraLamp(q, vec2(0.90, 1.55), vec2(fallWidth, 0.72));
  vec3 pool = 1.0 - (1.0 - leftCore * poolLeft * 0.30)
    * (1.0 - lowCore * poolRight * 0.46) * (1.0 - lowCore * fall * 0.55);
  float ceiling = sstep(-0.10, 0.28, q.y);
  // The bare page is darker than the skin's page stop: the lamps lift it.
  vec3 dark = pageTone * 0.62;
  return 1.0 - (1.0 - dark) * (1.0 - leftLight * ceiling) * (1.0 - pool * ceiling);
}

// One stationary value per physical pixel, within half an 8-bit level.
// Dark ramps stay smooth without putting visible grain on the lamps.
float auraDither(vec2 p) {
  vec2 q = floor(p * pixelRatio);
  return (fract(52.9829189 * fract(dot(q, vec2(0.06711056, 0.00583715)))) - 0.5) / 255.0;
}

vec4 effect(vec2 xy) {
  vec3 color = auraPageField(xy - origin) + auraDither(xy);
  return vec4(clamp(color, 0.0, 1.0), 1.0);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
