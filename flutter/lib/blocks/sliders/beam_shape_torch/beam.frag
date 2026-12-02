#version 460 core
// Beam Shape Torch: the capsule's glass and its beam (BeamShapeTorch.metal `render`, the RN BEAM_SKSL).
// Uniforms packed in the order of Swift's float array; the Display P3 round trip there is a no-op and is left out.
#include <flutter/runtime_effect.glsl>

uniform vec4 U[7];
out vec4 fragColor;

float sq(float x) { return x * x; }

float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float sdRound(vec2 p, vec2 c, vec2 hs, float rr) {
  vec2 q = abs(p - c) - hs + vec2(rr, rr);
  return length(max(q, vec2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - rr;
}

vec3 coneWindow(float a, vec3 th3, float sIn, float sOut) {
  return vec3(
    1.0 - smoothstep(th3.x - sIn, th3.x + sOut, a),
    1.0 - smoothstep(th3.y - sIn, th3.y + sOut, a),
    1.0 - smoothstep(th3.z - sIn, th3.z + sOut, a));
}

vec4 render(vec2 p) {
  // the black glass body
  float yy = clamp((p.y - (vec4(U[2].yzw, U[3].x)).y) / max((vec4(U[2].yzw, U[3].x)).w, 1.0), 0.0, 1.0);
  vec3 col = mix((U[4].yzw) * 0.08, (U[4].yzw), smoothstep(0.08, 0.55, yy));
  col = mix(col, (U[4].yzw) * 0.89, smoothstep(0.62, 1.0, yy));

  vec2 cc = vec2((vec4(U[2].yzw, U[3].x)).x + (vec4(U[2].yzw, U[3].x)).z * 0.5, (vec4(U[2].yzw, U[3].x)).y + (vec4(U[2].yzw, U[3].x)).w * 0.5);
  float sdPx = sdRound(p, cc, vec2((vec4(U[2].yzw, U[3].x)).z, (vec4(U[2].yzw, U[3].x)).w) * 0.5, (U[3].y));
  float sd = sdPx / (U[0].z); // design pt, negative inside

  // polar round the lens, from the edge of a 14 pt aperture
  vec2 d = (p - (U[0].xy)) / (U[0].z);
  float up = -d.y;
  float r = length(d);
  float ap = 7.0 * (1.0 - smoothstep(0.0, 40.0, up));
  float lat = max(abs(d.x) - ap, 0.0);
  // the cone starts at the lens, softly, and its base is a rounded cap (higher at the sides), not a flat cut
  float a = mix(1.5708, atan(lat, max(up, 0.001)), smoothstep(-5.0, 3.0, up - 4.0 * min(sq(d.x / 10.0), 1.0)));
  float R = max((U[1].z), 1.0);
  float w = clamp((U[2].x), 0.0, 1.0);
  float th = (U[1].y);
  float shimmer = 1.0 + 0.03 * (1.0 - w) * sin(6.2831853 * 6.0 * (U[3].w)) * (1.0 - (U[4].x));
  float energy = (U[0].w) * pow((U[1].w), 0.45) * shimmer;
  vec3 lc = (U[5].xyz) / max(max(max((U[5].xyz).r, (U[5].xyz).g), (U[5].xyz).b), 0.001);

  // Filled angular window. All channels share the same radial falloff; dispersion can only REMOVE energy at the edge.
  float sIn = (1.5 + 3.5 * w) * 0.017453293;
  float sOut = (1.0 + 2.0 * w) * 0.017453293;
  float dispersion = 0.045 * w * (U[5].w);
  vec3 angles = th * vec3(1.0 + dispersion, 1.0, 1.0 - dispersion);
  vec3 angular = coneWindow(a, angles, sIn, sOut);
  float r0 = 26.0 + 0.3 * R;
  float fall = 1.0 / (1.0 + pow(r / r0, 1.6));
  float cut = 1.0 - smoothstep(0.75 * R, 1.05 * R, r);
  // the cone fades in over its first 12 pt, from the lens glow, so its base is a soft cap and never a visible cut
  float baseFade = smoothstep(-1.0, 12.0, up - 4.0 * min(sq(d.x / 10.0), 1.0));
  vec3 cone = angular * fall * cut * baseFade * energy * 1.25;

  // The collimated pencil begins at the aperture, never a spindle detached above it. Its on-axis energy decreases
  // monotonically from 1 to .35 over R; the small halo is confined to its first 60 pt.
  float pw = 1.0 - smoothstep(0.0, 0.25, w);
  float sigma = 5.0 + max(up, 0.0) * tan(th);
  float pen = exp(-sq(abs(d.x) / sigma)) * smoothstep(-3.0, 3.0, up);
  float penLen = mix(1.0, 0.35, clamp(up / R, 0.0, 1.0));
  float penCut = 1.0 - smoothstep(0.98 * R, 1.1 * R, up);
  float halo60 = exp(-sq(r / 60.0));
  float pencil = (pen * penLen * penCut * 1.5 + halo60 * 0.08) * energy;
  vec3 light = mix(cone, vec3(pencil), pw);

  // Lens heat keeps the meaningful 140 ms afterglow; its light is attached to the aperture.
  float hot = (U[1].x) * mix(1.0, 1.35, clamp(((U[1].w) - 1.0) / 6.5, 0.0, 1.0));
  light += vec3(exp(-sq(r / (6.0 + 2.0 * hot))) * hot * 2.0);

  // A 46 x 10 pt landing spot at the pencil's ceiling plane, safely BELOW the island.
  float land = smoothstep(190.0, 212.0, R) * pw * (U[0].w);
  vec2 sp = vec2(d.x / 23.0, (up - R) / 5.0);
  float spot = exp(-dot(sp, sp)) * land * 0.55;
  vec3 tint = mix(lc, vec3(213.0, 209.0, 242.0) / 255.0, 0.45 * smoothstep(0.0, 0.6 * R, r));
  vec3 lit = (1.0 - exp(-light * (U[3].z))) * tint;
  lit = 1.0 - (1.0 - lit) * (1.0 - vec3(233.0, 229.0, 246.0) / 255.0 * spot * (U[3].z));

  // light thrown onto the inner walls, only where the cone points
  float toward = exp(-sq(a / (th + 0.5))) * (U[0].w) * pow((U[1].w), 0.25) / (1.0 + sq(r / 190.0));
  float edge = exp(min(sd, 0.0) / 18.0);
  vec3 walls = vec3(0.788, 0.769, 0.839) * toward * (edge * mix(0.2, 1.0, w) * 0.9 + 0.03) * 0.1;

  col = col + walls * (U[3].z);
  col = 1.0 - (1.0 - col) * (1.0 - lit); // the light over the glass

  // the afterimage of a held pencil, over what is lit
  vec2 q = vec2(d.x / 9.0, 0.0);
  float stripe = exp(-dot(q, q)) * smoothstep(0.0, 24.0, up) * (1.0 - smoothstep(0.8 * (U[6].y), (U[6].y), up));
  float lumOut = dot(col, vec3(0.3333, 0.3333, 0.3333));
  col = mix(col, vec3(42.0, 36.0, 64.0) / 255.0, 0.18 * (U[6].x) * stripe * smoothstep(0.03, 0.3, w) * smoothstep(0.05, 0.3, lumOut));

  // glass edge: 1 px all round (6 %, 9 % on the top third), the wallpaper's magenta on the lower left
  float inner = 1.0 - smoothstep(0.0, 1.3, -sdPx);
  float rimOn = smoothstep(0.3, 0.9, (U[3].z)) * step(0.0, -sdPx);
  // The exact squircle rim is stroked at one physical pixel by the canvas, not approximated with this rounded SDF.
  vec2 nrm = normalize(p - cc + vec2(0.001, 0.001));
  float ll = sq(clamp(dot(nrm, vec2(-0.7071, 0.7071)), 0.0, 1.0));
  col += vec3(0.78, 0.4, 0.61) * inner * rimOn * ll * 0.08;

  // dither
  col += (hash2(floor(p * 3.0)) - 0.5) / 255.0; // per device pixel at @3x

  vec3 outc = clamp(col, 0.0, 1.0);
  return vec4(outc, 1.0);
}

void main() { fragColor = render(FlutterFragCoord().xy); }
