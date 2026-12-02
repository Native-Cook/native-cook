#include <flutter/runtime_effect.glsl>

// Spinning Top Toy: the photo of the top composited on its own clean plate (port of the Metal / GLES
// shader). U[0] = (tip.x, tip.y, angle, spin), U[1] = (speed, glow, alpha, fall), U[2..25] = the
// band's past positions (x, y, strength, 0). Coordinates are screen points.
uniform vec4 U[26];
uniform sampler2D uImg;

out vec4 fragColor;

const float K = .5547;
const vec2 TIP = vec2(525., 1088.);
const float BANDY = 875.;
const float CXT = 531.;
const float BANDW = 222.;

vec3 lin(vec3 c) { return pow(max(c, vec3(0.)), vec3(2.2)); }

vec3 dither(vec3 c, vec2 p) {
  float n = fract(52.9829189 * fract(dot(floor(p * 3.), vec2(.06711056, .00583715))));
  return c + (n - .5) / 255.;
}

vec3 trailRing(vec2 p, vec4 tr) {
  vec3 OR = lin(vec3(1., .42, .06));
  vec2 d = (p - tr.xy - vec2(0., 2.)) / vec2(124., 13.);
  float e = (length(d) - 1.) * 13. / 1.6;
  return OR * max(tr.z, 0.) * .16 * exp(-e * e);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 uTip = U[0].xy;
  float uA = U[0].z;
  float uSpin = U[0].w;
  float uW = U[1].x;
  float uGlow = U[1].y;
  float uAlpha = U[1].z;
  float uFall = U[1].w;
  // clean plate: the photo's own grey, taken beside the top at the same height
  vec2 pp = (p - vec2(-87.5, 0.)) / K;
  vec3 col = lin(mix(texture(uImg, vec2(70., pp.y) / vec2(1024., 1536.)).rgb,
                     texture(uImg, vec2(960., pp.y) / vec2(1024., 1536.)).rgb, clamp(pp.x / 1024., 0., 1.)));
  // floor light: a pool under the band, and the band's footprint ring at each past position
  vec3 OR = lin(vec3(1., .42, .06));
  vec2 dp = p - uTip;
  float px = dp.x / 85., py = (dp.y - 3.) / 11.;
  col += OR * .40 * uGlow * uAlpha * exp(-px * px - py * py);
  col += trailRing(p, U[2]);
  col += trailRing(p, U[3]);
  col += trailRing(p, U[4]);
  col += trailRing(p, U[5]);
  col += trailRing(p, U[6]);
  col += trailRing(p, U[7]);
  col += trailRing(p, U[8]);
  col += trailRing(p, U[9]);
  col += trailRing(p, U[10]);
  col += trailRing(p, U[11]);
  col += trailRing(p, U[12]);
  col += trailRing(p, U[13]);
  col += trailRing(p, U[14]);
  col += trailRing(p, U[15]);
  col += trailRing(p, U[16]);
  col += trailRing(p, U[17]);
  col += trailRing(p, U[18]);
  col += trailRing(p, U[19]);
  col += trailRing(p, U[20]);
  col += trailRing(p, U[21]);
  col += trailRing(p, U[22]);
  col += trailRing(p, U[23]);
  col += trailRing(p, U[24]);
  col += trailRing(p, U[25]);
  // contact shadow: a dot under the tip, stretching along the floor toward the rim as the top goes down
  {
    vec2 a = uTip;
    vec2 ba = vec2(-174. * uFall, 0.);
    vec2 pa = p - a;
    float bb = dot(ba, ba);
    float h = bb > 1. ? clamp(dot(pa, ba) / bb, 0., 1.) : 0.;
    vec2 q = pa - ba * h;
    float sx = q.x / (8. + 6. * uFall), sy = (q.y - 1.5) / (3. + 2. * uFall);
    col *= 1. - (.22 + .18 * uFall) * uAlpha * exp(-sx * sx - sy * sy);
  }
  // the top: rotated rigidly about its tip by uA
  vec2 v = p - uTip;
  float c = cos(uA), s = sin(uA);
  vec2 l = vec2(c * v.x + s * v.y, -s * v.x + c * v.y);
  vec2 q = TIP + l / K;
  float inside = step(q.y, TIP.y + 4.) * step(270., q.x) * step(q.x, 800.) * step(520., q.y);
  vec3 t = texture(uImg, q / vec2(1024., 1536.)).rgb;
  vec3 b = texture(uImg, vec2(70., q.y) / vec2(1024., 1536.)).rgb;
  float a = smoothstep(.10, .20, length(t - b)) * (1. - smoothstep(TIP.y - 2., TIP.y + 4., q.y));
  float lu = dot(t, vec3(.3, .59, .11));
  // below the band only the black cone, never the floor glow
  a *= mix(1., 1. - smoothstep(.22, .34, lu), smoothstep(905., 935., q.y));
  vec3 tl = lin(t);
  float orng = smoothstep(.25, .45, t.r - t.b) * smoothstep(.5, .7, t.r);
  tl = mix(tl, tl * (.25 + .85 * uGlow), orng);
  tl = mix(tl, tl * vec3(1., .42, .28), orng * (1. - smoothstep(.2, .55, uGlow)));
  // three hot spots run round the band, blurred by speed
  float len = clamp(uW * .022 * BANDW, 3., 110.);
  vec3 HOT = lin(vec3(1., .75, .35));
  for (int i = 0; i < 3; i++) {
    float ph = uSpin + float(i) * 2.0943951;
    float front = cos(ph);
    float xs = CXT + BANDW * sin(ph);
    float hx = (q.x - xs) / len, hy = (q.y - BANDY) / 5.;
    tl += HOT * 1.6 * max(front, 0.) * uGlow * exp(-hx * hx - hy * hy);
  }
  col = mix(col, tl, a * uAlpha * inside);
  fragColor = vec4(dither(pow(clamp(col, 0., 1.), vec3(1. / 2.2)), p), 1.);
}
