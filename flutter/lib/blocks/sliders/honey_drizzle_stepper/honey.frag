#include <flutter/runtime_effect.glsl>

// The honey photograph with its drizzle grown by the amount and flowing down the stream and
// round the mound (Swift's HoneyDrizzleStepper.metal, the Kotlin AGSL twin).
uniform float uAmt;
uniform float uT;
uniform vec2 uOrigin;
uniform sampler2D uImg;

out vec4 fragColor;

const float K = 520.0 / 1024.0;

vec3 tex(vec2 px) { return texture(uImg, px / vec2(1024.0, 1536.0)).rgb; }

float honeyMask(vec3 c) {
  return smoothstep(0.70, 0.80, c.r) * smoothstep(0.40, 0.50, c.g / max(c.r, 0.01)) *
         (1.0 - smoothstep(0.35, 0.5, c.b));
}

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 px = (xy - uOrigin) / K;
  float A = uAmt - 2.0;
  vec2 q = px;
  q.y += A * 23.0 * (1.0 - smoothstep(560.0, 1040.0, px.y));
  float band = smoothstep(590.0, 660.0, q.y) * (1.0 - smoothstep(990.0, 1045.0, q.y));
  q.x = 500.0 + (q.x - 500.0) / (1.0 + 0.12 * A * band);
  float ph0 = fract(uT / 1.5), ph1 = fract(uT / 1.5 + 0.5), w0 = 1.0 - abs(2.0 * ph0 - 1.0);
  float sm = band * honeyMask(tex(q));
  vec2 n0 = vec2(noise(q * vec2(0.05, 0.012) + ph0 * 3.0) - 0.5, 0.0) * 6.0;
  vec2 n1 = vec2(noise(q * vec2(0.05, 0.012) + ph1 * 3.0 + 5.0) - 0.5, 0.0) * 6.0;
  vec3 a = tex(q - vec2(0.0, ph0 * 46.0) * sm + n0 * sm);
  vec3 b = tex(q - vec2(0.0, ph1 * 46.0) * sm + n1 * sm);
  vec3 col = mix(b, a, w0);
  vec2 m = vec2(1.0 + 0.04 * A, 1.0 + 0.12 * A);
  vec2 mc = vec2(500.0, 1230.0);
  vec2 mq = mc + (px - mc) / m;
  if (px.y > mc.y) mq.y = px.y;
  float region = 1.0 - smoothstep(0.9, 1.0, length((px - mc) / vec2(330.0, 260.0)));
  float hb = honeyMask(tex(mq));
  float mm = hb * region * smoothstep(1000.0, 1080.0, mq.y);
  vec3 ma = tex(mq - vec2(ph0 * 22.0, 0.0) * mm);
  vec3 mb = tex(mq - vec2(ph1 * 22.0, 0.0) * mm);
  float hm = hb * region * (1.0 - smoothstep(1195.0, 1225.0, mq.y));
  col = mix(col, mix(mb, ma, w0), hm * step(1040.0, px.y + (m.y - 1.0) * 220.0));
  fragColor = vec4(col, 1.0);
}
