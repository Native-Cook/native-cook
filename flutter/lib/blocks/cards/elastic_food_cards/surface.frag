#include <flutter/runtime_effect.glsl>

// The header's height field (ElasticFoodCardsSurface.metal / its AGSL twin): ten crease rays fanning
// from the gather point, lit with matte light, ambient occlusion and a faint specular.
uniform vec2 anchor;
uniform float amplitude;
uniform float fanWidth;
uniform float tailY;
uniform float contact;

out vec4 fragColor;

vec2 surfaceSmooth(float a, float b, float x) {
  float u = clamp((x - a) / (b - a), 0.0, 1.0);
  float derivative = (x > a && x < b) ? 6.0 * u * (1.0 - u) / (b - a) : 0.0;
  return vec2(u * u * (3.0 - 2.0 * u), derivative);
}

vec3 surfaceGaussian(float d, vec2 dd, float width, vec2 dw) {
  float s = d / width;
  float value = exp(-0.5 * s * s);
  vec2 ds = dd / width - d * dw / (width * width);
  return vec3(value, -value * s * ds);
}

vec4 surfaceRay(vec2 position, vec2 canonicalEnd, float bendValue, float weight, float widthScale, float strength) {
  vec2 end = vec2(anchor.x + (canonicalEnd.x - 190.0) * widthScale * 1.2, canonicalEnd.y * tailY / 250.0);
  vec2 D = end - anchor;
  float lengthSquared = max(dot(D, D), 1.0);
  float inverseLength = 1.0 / sqrt(lengthSquared);
  vec2 N = vec2(-D.y, D.x) * inverseLength;
  vec2 r = position - anchor;
  float rawT = dot(r, D) / lengthSquared;
  float t = clamp(rawT, 0.0, 1.0);
  float inside = step(0.0001, rawT) * step(rawT, 0.9999);
  vec2 dt = D / lengthSquared;
  float bend = bendValue * widthScale;
  float d = dot(r, N) - bend * 4.0 * t * (1.0 - t);
  vec2 dd = N - bend * 4.0 * (1.0 - 2.0 * t) * dt;
  float width = 2.4 + 4.5 * t;
  float shoulderWidth = 5.0 + 6.0 * t;
  vec3 narrow = surfaceGaussian(d, dd, width, 4.5 * dt);
  vec3 broad = surfaceGaussian(d, dd, shoulderWidth, 6.0 * dt);
  float profile = 0.55 * broad.x - narrow.x;
  vec2 profileGradient = 0.55 * broad.yz - narrow.yz;
  float envelope = 16.0 * t * t * (1.0 - t) * (1.0 - t);
  float envelopeDerivative = 32.0 * t * (1.0 - t) * (1.0 - 2.0 * t);
  float gain = strength * weight;
  return inside * vec4(
    gain * envelope * profile,
    gain * (envelope * profileGradient + profile * envelopeDerivative * dt),
    weight * envelope * narrow.x
  );
}

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec3 base = vec3(223.0, 223.0, 221.0) / 255.0;
  vec2 left = surfaceSmooth(0.0, 14.0, position.x);
  vec2 right = surfaceSmooth(379.0, 393.0, position.x);
  vec2 top = surfaceSmooth(40.0, 56.0, position.y);
  vec2 bottom = surfaceSmooth(tailY - 40.0, tailY + 8.0, position.y);
  float bx = left.x * (1.0 - right.x);
  float by = top.x * (1.0 - bottom.x);
  float boundary = bx * by;
  vec2 boundaryGradient = vec2(
    (left.y * (1.0 - right.x) - left.x * right.y) * by,
    (top.y * (1.0 - bottom.x) - top.x * bottom.y) * bx
  );
  float widthScale = clamp(fanWidth, 0.0, 378.0) / 378.0;
  float fanGain = surfaceSmooth(0.0, 24.0, fanWidth).x;
  float strength = clamp(amplitude, 0.0, 24.0) * fanGain;
  vec4 field = vec4(0.0);
  field += surfaceRay(position, vec2(8.0, 32.0), -8.0, 0.68, widthScale, strength);
  field += surfaceRay(position, vec2(25.0, 110.0), 13.0, 0.82, widthScale, strength);
  field += surfaceRay(position, vec2(67.0, 185.0), -11.0, 0.92, widthScale, strength);
  field += surfaceRay(position, vec2(94.0, 222.0), 16.0, 0.78, widthScale, strength);
  field += surfaceRay(position, vec2(167.0, 250.0), -6.0, 1.0, widthScale, strength);
  field += surfaceRay(position, vec2(235.0, 248.0), 9.0, 0.91, widthScale, strength);
  field += surfaceRay(position, vec2(308.0, 221.0), -15.0, 0.83, widthScale, strength);
  field += surfaceRay(position, vec2(332.0, 183.0), 10.0, 0.95, widthScale, strength);
  field += surfaceRay(position, vec2(364.0, 112.0), -13.0, 0.76, widthScale, strength);
  field += surfaceRay(position, vec2(388.0, 30.0), 7.0, 0.65, widthScale, strength);

  vec2 heightGradient = boundary * field.yz + field.x * boundaryGradient;
  vec3 normal = normalize(vec3(-heightGradient.x, -heightGradient.y, 1.0));
  vec3 light = normalize(vec3(-0.4, -0.6, 0.7));
  float diffuse = max(0.0, dot(normal, light));
  float flatLighting = 0.72 + 0.28 * light.z;
  float lighting = (0.72 + 0.28 * diffuse) / flatLighting;
  float ao = min(0.18, 0.055 * (strength / 24.0) * boundary * field.w * (0.3 + 0.7 * clamp(contact, 0.0, 1.0)));
  vec3 halfVector = normalize(light + vec3(0.0, 0.0, 1.0));
  float specular = 0.035 * max(0.0, pow(max(0.0, dot(normal, halfVector)), 8.0) - pow(halfVector.z, 8.0));
  float factor = lighting * (1.0 - ao) + specular;
  // Outside the feathered patch the page is flat: factor 1.
  factor = mix(1.0, factor, step(0.0000001, boundary));
  fragColor = vec4(clamp(base * factor, 0.0, 1.0), 1.0);
}
