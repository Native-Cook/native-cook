#include <flutter/runtime_effect.glsl>

// SkyTimeScrub.metal (Swift's colorEffect), line for line. Uniforms packed in vec4s (Metal buffer limit).
uniform vec4 U[6];
out vec4 fragColor;

#define scale U[0].x
#define horizon U[0].y
#define arcCentre U[0].z
#define arcAmplitude U[0].w
#define rulerY U[1].x
#define rulerOffset U[1].y
#define sunX U[1].z
#define sunH U[1].w
#define elevation U[2].x
#define ev U[2].y
#define evTarget U[2].z
#define held U[2].w
#define press U[3].x
#define turbidity U[3].y
#define layer U[3].z
#define outputP3 U[3].w
#define tickColor U[4].xyz
#define groundColor U[5].xyz

const float BLOOM_CORE = 16.0;
const float BLOOM_HALO = 18.0;
const float BLOOM_HIGH = 7.0;

float sq(float x) { return x * x; }
float stsSaturate(float x) { return clamp(x, 0.0, 1.0); }
float hash21(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
float roundedBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
vec2 sourceArc(float x, float centre, float amplitude) {
  float q = clamp((x - 201.0) / 201.0, -1.0, 1.0);
  float q2 = q * q;
  float exponent = 1.75 - 0.75 * q2 + 1.63 * q2 * q2;
  float base = max(0.0001, cos(q * 1.57079633));
  float kern = pow(base, exponent);
  float slope = -2.0 * amplitude * kern / 201.0 * ((-1.5 * q + 6.52 * q * q2) * log(base)
    - exponent * 1.57079633 * sin(q * 1.57079633) / base);
  return vec2(centre + amplitude - 2.0 * amplitude * kern, slope);
}
vec3 toLinear(vec3 c) { return pow(max(c, 0.0), vec3(2.2)); }
vec3 toP3(vec3 c) {
  vec3 v = toLinear(c);
  return pow(max(vec3(0.82259287 * v.r + 0.17753395 * v.g,
    0.03319951 * v.r + 0.96678350 * v.g,
    0.01708535 * v.r + 0.07239572 * v.g + 0.91030148 * v.b), 0.0), vec3(1.0 / 2.2));
}
vec3 sensor(vec3 radiance, float exposure) {
  vec3 r = radiance * exp2(exposure);
  vec3 film = r / (1.0 + r);
  return pow(max(film, 0.0), vec3(1.0 / 2.2));
}
vec3 sunColour(float e) {
  vec3 c = vec3(0.8784, 0.1882, 0.1020);
  c = mix(c, vec3(1.0, 0.4157, 0.1176), smoothstep(-1.0, 0.0, e));
  c = mix(c, vec3(1.0, 0.7608, 0.2902), smoothstep(0.0, 3.0, e));
  c = mix(c, vec3(1.0, 0.9647, 0.8549), smoothstep(3.0, 6.0, e));
  return c;
}
void over(inout vec3 c, inout float a, vec3 sc, float sa) {
  float outA = sa + a * (1.0 - sa);
  c = (sc * sa + c * a * (1.0 - sa)) / max(outA, 0.0001);
  a = outA;
}
vec3 sunBloom(vec2 p, float h, float sx, float sunY, float elev, float exposureTarget) {
  float sunVis = smoothstep(-2.5, 0.0, elev);
  vec2 bloomD = p - vec2(sx, sunY);
  float coreR = length(bloomD * vec2(1.0, 1.1));
  float wideR = length(bloomD * vec2(1.0, 1.45));
  float coreLobe = exp(-0.5 * sq(coreR / 9.0));
  float wideLobe = 0.25 * exp(-0.5 * sq(wideR / 34.0)) * (1.0 - smoothstep(60.0, 110.0, wideR));
  float horizonSun = exp(-sq(elev / 11.0));
  vec3 haloColour = mix(vec3(1.0, 0.26, 0.01), vec3(1.0, 0.46, 0.03), smoothstep(0.0, 4.0, elev));
  haloColour = mix(haloColour, vec3(1.0, 0.72, 0.30), smoothstep(5.0, 12.0, elev));
  vec3 coreColour = mix(vec3(1.0, 0.50, 0.12), vec3(1.0, 0.84, 0.52), smoothstep(0.0, 5.0, elev));
  float hug = 0.25 + 0.75 * exp(-abs(h - p.y) / 50.0);
  vec3 r = (coreColour * coreLobe * BLOOM_CORE + haloColour * wideLobe * BLOOM_HALO) * hug * horizonSun * sunVis * exp2(-exposureTarget);
  float highSun = smoothstep(8.0, 16.0, elev) * exp(-sq(elev / 22.0));
  r += vec3(1.0, 0.88, 0.66) * highSun * exp(-0.5 * sq(length(bloomD) / 22.0)) * BLOOM_HIGH * exp2(-exposureTarget);
  return r;
}
vec3 atmosphere(vec2 p, float h, float sx, float sh, float elev, float exposure, float exposureTarget, float haze) {
  float sy = sin(elev * 0.017453293);
  float vy = max((h - p.y) / 230.0, 0.002);
  vec3 view = normalize(vec3((p.x - 201.0) / 420.0, vy, 1.0));
  float sunY = h - sh;
  vec3 sunDir = normalize(vec3((sx - 201.0) / 420.0, max((h - sunY) / 230.0, -0.3), 1.0));
  float mu = clamp(dot(view, sunDir), -1.0, 1.0);
  float rayPhase = 0.0596831 * (1.0 + mu * mu);
  float g = 0.76;
  float miePhase = 0.119366 * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * pow(max(0.01, 1.0 + g * g - 2.0 * g * mu), 1.5));
  vec3 betaR = vec3(0.0058, 0.0135, 0.0331);
  vec3 betaM = vec3(0.0007 * haze);
  vec3 betaO = vec3(0.00065, 0.00188, 0.000085);
  float rayLength = min(300.0, 72.0 / max(view.y, 0.12));
  vec2 depth = vec2(0.0);
  float ozoneDepth = 0.0;
  vec3 scatter = vec3(0.0);
  float sunAir = 1.0 / sqrt(max(0.00005, sy * sy + 0.0007));
  float sunlight = smoothstep(-0.11, 0.015, sy);
  for (int i = 0; i < 8; i++) {
    float u = (float(i) + 0.5) / 8.0;
    float dist = rayLength * u * u;
    float stepLength = rayLength * (2.0 * float(i) + 1.0) / 64.0;
    float altitude = 0.06 + dist * view.y + dist * dist / 12742.0;
    float r = exp(-altitude / 8.0);
    float m = exp(-altitude / 1.2);
    float ozone = altitude > 25.0 ? exp(-sq((altitude - 25.0) / 15.0)) : 0.0;
    depth += vec2(r, m) * stepLength;
    ozoneDepth += ozone * stepLength;
    vec3 viewExt = betaR * depth.x + betaM * depth.y + betaO * ozoneDepth;
    vec3 sunExt = (betaR * r * 8.0 + betaM * m * 1.2 + betaO * ozone * 15.0) * sunAir;
    vec3 transmission = exp(-viewExt - sunExt);
    scatter += transmission * (betaR * r * rayPhase + betaM * m * miePhase * 0.08) * stepLength;
  }
  float sunVis = smoothstep(-2.5, 0.0, elev);
  float mieLobe = 1.0 + 0.6 * exp(-sq((p.x - sx) / 28.0)) * exp(-max(h - p.y, 0.0) / 60.0) * exp(-sq(elev / 18.0)) * sunVis;
  vec3 radiance = scatter * sunlight * 2.8 * mieLobe;
  float twilight = exp(-sq((elev + 3.0) / (elev > -3.0 ? 8.5 : 3.5)));
  float horizonAir = exp(-max(h - p.y, 0.0) / 30.0);
  radiance += vec3(0.20, 0.11, 0.022) * twilight * horizonAir;
  float z = clamp(p.y / h, 0.0, 1.0);
  float night = 1.0 - smoothstep(-14.0, 1.0, elev);
  radiance += vec3(0.0040, 0.0031, 0.0130) * night * (1.0 - 0.94 * z * z);
  vec3 logGain = vec3(2.3669435, 1.2419523, 0.4597411) * z * z * z
    + vec3(-2.4132490, 0.2786327, 0.8060074) * z * z
    + vec3(1.7388733, 0.6625861, 0.9247634) * z
    + vec3(-1.0389898, -0.6913476, 0.0993291);
  radiance *= exp(logGain * smoothstep(2.0, 25.0, elev));
  vec3 duskGain = vec3(-5.2695903, -15.9149735, -27.4408656) * z * z * z
    + vec3(7.4814408, 23.1133266, 39.7888614) * z * z
    + vec3(-2.9764492, -9.3795444, -16.2189541) * z
    + vec3(0.9775943, 1.8143568, 2.5695081);
  radiance *= exp(duskGain * exp(-sq(elev / 8.0)));
  float goldenBump = exp(-sq((elev - 9.5) / 5.0));
  vec3 golden = vec3(1.0, 0.85, 0.0) * (0.55 + 2.7 * z * z * z) * goldenBump;
  golden.b = -0.8 * smoothstep(0.85, 1.0, z) * goldenBump;
  radiance *= (1.0 + golden) * (1.0 - 0.3 * smoothstep(h - 9.0, h, p.y));
  float olive = exp(-sq((elev - 4.5) / 3.2));
  radiance *= vec3(1.0, 1.0 - 0.12 * olive, 1.0 - 0.3 * olive * (1.0 - 0.5 * smoothstep(0.85, 1.0, z)));
  radiance += sunBloom(p, h, sx, sunY, elev, exposureTarget);
  float horizonSun = exp(-sq(elev / 11.0));
  float coreR = length((p - vec2(sx, sunY)) * vec2(1.0, 1.1));
  float nearSun = exp(-sq(coreR / 70.0)) * horizonSun * sunVis;
  radiance *= vec3(1.0, 1.0 - 0.35 * nearSun, 1.0 - 0.88 * nearSun);
  float sunsetBand = exp(-sq((elev - 0.5) / 4.5)) * smoothstep(0.86, 1.0, z);
  radiance *= 1.0 + vec3(0.15, -0.25, -0.5) * sunsetBand;
  vec3 colour = sensor(radiance, exposure);
  colour *= 1.0 - 0.075 * sq(abs(p.x - 201.0) / 201.0);
  float adapt = smoothstep(-0.35, 0.9, exposure);
  float archStrength = smoothstep(-18.0, -5.0, elev) * (1.0 - smoothstep(-2.0, 0.5, elev)) * adapt;
  float archShape = exp(-sq((p.x - sx) / 150.0)) * exp(-max(h - p.y, 0.0) / 110.0);
  vec3 archColour = mix(vec3(0.0431, 0.0431, 0.1176), vec3(0.1059, 0.1647, 0.4196), exp(-max(h - p.y, 0.0) / 45.0));
  colour = mix(colour, max(colour, archColour), archStrength * archShape);
  return colour;
}
vec3 groundAt(vec2 p, float h, vec3 hz, float sx, float sh, float elev, float exposure, float exposureTarget, vec3 page) {
  float below = max(p.y - h, 0.0);
  float fade = 1.0 - smoothstep(100.0, 160.0, below);
  float k = 0.70 * exp(-below / 5.0) + 0.20 * exp(-below / 34.0) + 0.05 * exp(-below / 120.0);
  vec3 c = page + (hz - page) * k * fade;
  float sunVis = smoothstep(-2.5, 0.0, elev);
  vec3 glow = sunBloom(vec2(p.x, h + below * 2.4), h, sx, h - sh, elev, exposureTarget) * 0.42;
  float spread = 12.0 + below * 0.4;
  float refl = exp(-sq((p.x - sx) / spread)) * exp(-below / 30.0) * exp(-sq(elev / 7.0)) * sunVis;
  glow += toLinear(sunColour(elev)) * refl * 0.9 * exp2(-exposureTarget);
  return c + sensor(glow * fade, exposure);
}
float ticks(vec2 p, float y, float offset, float focus, float swellAmount) {
  float x = p.x;
  float cell = floor((x - 26.0 + offset) / 12.0 + 0.5);
  float tickX = 26.0 + cell * 12.0 - offset;
  float swell = 10.0 * exp(-sq((tickX - focus) / 22.0)) * swellAmount;
  float lengthY = 14.0 + swell;
  float d = roundedBox(vec2(x - tickX, p.y - y), vec2(1.1, lengthY * 0.5), 0.8);
  return (1.0 - smoothstep(-0.35, 0.65, d)) * smoothstep(23.0, 27.0, x) * (1.0 - smoothstep(374.0, 379.0, x));
}
vec4 render(vec2 xy) {
  vec2 p = xy / scale;
  vec3 colour = groundColor;
  float alpha = 1.0;
  float sunY = horizon - sunH;
  if (layer > 0.5 &&
      (p.y < min(min(arcCentre - arcAmplitude - 10.0, rulerY - 32.0), sunY - 10.0) ||
       p.y > max(arcCentre + arcAmplitude + 10.0, rulerY + 32.0))) return vec4(0.0);
  if (layer < 0.5) {
    if (p.y < horizon + 165.0) {
      vec3 sky = atmosphere(vec2(p.x, min(p.y, horizon)), horizon, sunX, sunH, elevation, ev, evTarget, turbidity);
      float edge = 1.0 / (1.0 + exp(clamp((p.y - horizon - 3.0) / 1.1, -30.0, 30.0)));
      vec3 ground = p.y > horizon - 6.0 ? groundAt(p, horizon, sky, sunX, sunH, elevation, ev, evTarget, groundColor) : groundColor;
      colour = mix(ground, sky, edge);
      float grain = mix(0.5, 2.5, smoothstep(-0.35, 0.9, ev));
      colour += (hash21(floor(xy * 3.0)) - 0.5) * 2.0 * grain / 255.0;
    }
  } else {
    float cut = smoothstep(horizon - 1.6, horizon + 1.4, p.y) * (1.0 - smoothstep(horizon + 6.0, horizon + 9.0, p.y));
    colour = groundColor; alpha = cut;
    if (cut > 0.0) {
      vec3 hz = atmosphere(vec2(p.x, horizon), horizon, sunX, sunH, elevation, ev, evTarget, turbidity);
      colour = groundAt(p, horizon, hz, sunX, sunH, elevation, ev, evTarget, groundColor);
    }
    float pillarX = 1.0 - smoothstep(3.0, 7.0, abs(p.x - sunX));
    float pillarY = pow(1.0 - smoothstep(horizon, horizon + 46.0, p.y), 1.3) * smoothstep(horizon - 1.0, horizon + 1.0, p.y);
    float pillar = 0.32 * exp(-sq(elevation / 5.0)) * pillarX * pillarY * smoothstep(-3.0, -0.5, elevation);
    over(colour, alpha, sunColour(elevation) * 0.6, pillar);
    vec2 arc = sourceArc(p.x, arcCentre, arcAmplitude);
    float pathY = arc.x;
    float derivative = arc.y;
    float pathD = abs(p.y - pathY) / sqrt(1.0 + derivative * derivative);
    float dashed = smoothstep(0.1, 0.4, fract((p.x + p.y * 0.3) / 3.0));
    float pathLine = (1.0 - smoothstep(0.35, 0.95, pathD)) * mix(0.45, 1.0, dashed) * 0.22;
    over(colour, alpha, vec3(0.57, 0.62, 0.65), pathLine);
    float flatten = mix(0.72, 1.0, smoothstep(0.0, 2.0, elevation));
    vec2 sunDelta = (p - vec2(sunX, sunY)) / vec2(1.0, flatten);
    float sunDistance = length(sunDelta);
    float cover = 1.0 - smoothstep(6.6, 8.8, sunDistance);
    float rho = clamp(sunDistance / 7.7, 0.0, 1.0);
    float limb = 1.0 - 0.45 * (1.0 - sqrt(1.0 - rho * rho));
    float gain = mix(60.0, 140.0, smoothstep(0.0, 10.0, elevation));
    float clipped = 1.0 - smoothstep(horizon - 1.2, horizon + 0.8, p.y);
    vec3 discBase = mix(sunColour(elevation), sunColour(elevation - 1.2), rho * rho * rho * rho);
    vec3 discColour = sensor(toLinear(discBase) * gain * limb, ev);
    over(colour, alpha, discColour, cover * clipped);
    float markerY = sourceArc(sunX, arcCentre, arcAmplitude).x;
    float marker = (1.0 - smoothstep(7.4, 8.5, length(p - vec2(sunX, markerY)))) * (1.0 - smoothstep(-3.0, -1.0, elevation)) * held;
    over(colour, alpha, vec3(0.40, 0.41, 0.44), marker);
    float inflate = smoothstep(0.0, 1.0, held);
    float lensAmount = smoothstep(0.05, 0.6, held);
    vec2 q = p - vec2(201.0, rulerY);
    vec2 lensHalf = vec2(mix(1.1, 14.0, inflate), mix(7.0, 26.0, inflate));
    float lensD = roundedBox(q, lensHalf, min(lensHalf.x, 13.5));
    float insideLens = (1.0 - smoothstep(-0.5, 0.5, lensD)) * smoothstep(0.02, 0.12, held);
    float clipIn = 1.0 - smoothstep(-2.0, -1.0, lensD);
    float magnification = mix(1.0, 1.6, inflate);
    float magnified = 201.0 + (p.x - 201.0) / magnification;
    float swellAmount = max(lensAmount, press);
    float tickOut = ticks(p, rulerY, rulerOffset, 201.0, swellAmount) * (1.0 - (1.0 - smoothstep(0.4, 1.6, lensD)) * smoothstep(0.02, 0.12, held));
    float tickIn = ticks(vec2(magnified, p.y), rulerY, rulerOffset, 201.0, swellAmount) * clipIn;
    float tick = max(tickOut, tickIn);
    float crossed = 1.0 - smoothstep(199.0, 204.0, p.x);
    float warm = exp(-sq(elevation / 6.0)) * 0.65;
    vec3 tickWarm = mix(tickColor, vec3(0.86, 0.69, 0.34), warm);
    vec3 tickColourNow = mix(vec3(0.09, 0.10, 0.11), tickWarm, crossed);
    over(colour, alpha, tickColourNow, tick);
    if (lensAmount > 0.0) {
      float rim = exp(-abs(lensD) / 1.1);
      float innerRim = exp(-abs(lensD + 3.5) / 0.8) * 0.18;
      float side = stsSaturate(0.5 - q.x / 28.0);
      vec3 glass = mix(vec3(0.22, 0.26, 0.29), tickWarm, 0.12);
      float body = 0.12 * insideLens * lensAmount;
      vec3 rimLight = vec3(0.16, 0.21, 0.26) * (rim * mix(0.32, 0.85, side) + innerRim) * lensAmount;
      over(colour, alpha, glass, body);
      colour += rimLight;
      alpha = max(alpha, rim * 0.7 * lensAmount);
    }
  }
  colour = clamp(colour, 0.0, 1.0);
  if (outputP3 > 0.5) colour = toP3(colour);
  return vec4(colour * alpha, alpha);
}
// Swift hands SwiftUI a P3 colour and the display converts it back to sRGB: the same round trip here.
vec3 decode(vec3 c) {
  vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
  return mix(c / 12.92, hi, step(vec3(0.04045), c));
}
vec3 encode(vec3 c) {
  vec3 hi = 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055;
  return mix(c * 12.92, hi, step(vec3(0.0031308), c));
}
vec4 displaySRGB(vec4 color) {
  float a = max(color.a, 0.000001);
  vec3 c = decode(color.rgb / a);
  c = vec3(dot(c, vec3(1.22474527, -0.22490437, 0.0)),
           dot(c, vec3(-0.04205797, 1.04208100, 0.0)),
           dot(c, vec3(-0.01964227, -0.07865492, 1.09853719)));
  c = encode(max(c, 0.0));
  return vec4(c * color.a, color.a) * step(0.000001, color.a);
}
void main() {
  fragColor = displaySRGB(render(FlutterFragCoord().xy));
}
