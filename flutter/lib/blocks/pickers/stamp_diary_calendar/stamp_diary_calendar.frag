#version 460 core
#include <flutter/runtime_effect.glsl>

// StampDiaryCalendarStamp.metal, ported line for line: the perforated paper, the page curl, the gummed
// back, the shadow the curl throws, a sheen while it flutters and the postmark ink. FlutterFragCoord is
// in the canvas' local points; the screen point maps back into the stamp's own centred points through
// the inverse of its matrix (three rows).
//
//   U[0]  view: x, y offset added before dividing by z (points per reference point)
//   U[1..3] rows of the inverse matrix (xyz)
//   U[4]  box: w, h, aa, dim       U[5] crop: x, y, w, h (art pixels)
//   U[6]  holes: across, down, radius, shadow under the curl
//   U[7]  curl: nx, ny, a, r       U[8] sheen: position, amount, ink wet, ink on
//   U[9]  ink: centre x, y, postmark pixels per point, rotation
//   U[10] inkfx: spread, threshold, ring x, ring y (px)
//   U[11] bounds: half width, half height, art width, art height (px)
//   U[12] mark width, height (px)
uniform vec4 U[13];
uniform sampler2D art;
uniform sampler2D mark;

out vec4 fragColor;

#define BOX U[4]
#define CROP U[5]
#define HOLES U[6]
#define CURL U[7]
#define SHEEN U[8]
#define INK U[9]
#define INKFX U[10]

const float kPi = 3.14159265;

float sdcHash(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }

float sdcNoise(vec2 q) {
  vec2 i = floor(q);
  vec2 f = fract(q);
  f = f * f * (3.0 - 2.0 * f);
  float a = sdcHash(i);
  float b = sdcHash(i + vec2(1.0, 0.0));
  float c = sdcHash(i + vec2(0.0, 1.0));
  float d = sdcHash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float sdcPaper(vec2 q) {
  float w = BOX.x;
  float h = BOX.y;
  float aa = BOX.z;
  vec2 hw = vec2(w, h) * 0.5;
  vec2 e = hw - abs(q);
  float edge = min(e.x, e.y);
  if (edge < -aa) return 0.0;
  float px = w / HOLES.x;
  float py = h / HOLES.y;
  float rad = HOLES.z * min(px, py);
  vec2 t = q + hw;
  float hx = (floor(t.x / px) + 0.5) * px;
  float hy = (floor(t.y / py) + 0.5) * py;
  float d1 = length(vec2(t.x - hx, t.y));
  float d2 = length(vec2(t.x - hx, t.y - h));
  float d3 = length(vec2(t.x, t.y - hy));
  float d4 = length(vec2(t.x - w, t.y - hy));
  float dn = min(min(d1, d2), min(d3, d4));
  return smoothstep(-aa, aa, edge) * smoothstep(rad - aa, rad + aa, dn);
}

vec4 sdcArtAt(vec2 q) {
  vec2 uv = clamp(q / BOX.xy + 0.5, 0.0, 1.0);
  vec2 px = CROP.xy + uv * CROP.zw;
  return texture(art, px / U[11].zw);
}

float sdcInkAt(vec2 q) {
  if (SHEEN.w < 0.5) return 0.0;
  vec2 d = q - INK.xy;
  float cs = cos(INK.w);
  float sn = sin(INK.w);
  vec2 pm = vec2(cs * d.x - sn * d.y, sn * d.x + cs * d.y) * INK.z + INKFX.zw;
  vec2 uv = pm / U[12].xy;
  // Metal's clamp_to_zero: nothing outside the texture.
  float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  float field = texture(mark, uv).a * inside;
  float grain = sdcNoise(q * 1.7) * 0.6 + sdcNoise(q * 5.3) * 0.4;
  float th = INKFX.y + (grain - 0.5) * 0.22;
  float dens = smoothstep(th - 0.07, th + 0.07, field);
  float reach = INKFX.x * 1.15 * BOX.x;
  float rr = length(d) + (sdcNoise(q * 0.35) - 0.5) * 0.22 * BOX.x;
  dens *= 1.0 - smoothstep(reach - 0.07 * BOX.x, reach, rr);
  dens *= 0.7 + 0.3 * smoothstep(0.22, 0.62, sdcNoise(q * 9.0));
  return dens;
}

vec3 sdcFront(vec2 q, float shade) {
  vec4 c = sdcArtAt(q);
  vec3 rgb = c.a > 0.001 ? c.rgb / c.a : vec3(0.0);
  float dens = sdcInkAt(q);
  if (dens > 0.0) {
    vec3 dry = vec3(0.1300, 0.1400, 0.2000);
    vec3 wet = vec3(0.1600, 0.2000, 0.3800);
    vec3 tint = mix(dry, wet, SHEEN.z);
    rgb = mix(rgb, rgb * tint, dens * 0.93);
    rgb += SHEEN.z * dens * 0.08 * sdcNoise(q * 2.3);
  }
  return rgb * shade;
}

vec3 sdcBack(vec2 q, float shade, float gloss) {
  vec3 stock = vec3(0.9300, 0.9050, 0.8500);
  float fibre = sdcNoise(q * vec2(0.9, 2.6)) * 0.05 + sdcNoise(q * 7.0) * 0.03;
  vec4 c = sdcArtAt(q);
  vec3 rgb = c.a > 0.001 ? c.rgb / c.a : stock;
  float lum = dot(rgb, vec3(0.3, 0.59, 0.11));
  vec3 col = stock * (0.95 + fibre) * (0.93 + 0.07 * lum);
  return col * shade + gloss;
}

float sdcLifted(vec2 p) {
  float r = CURL.w;
  float x = dot(p, CURL.xy) - CURL.z;
  if (x > r) return 0.0;
  if (x >= 0.0) {
    float th = asin(clamp(x / r, 0.0, 1.0));
    float a1 = sdcPaper(p + CURL.xy * (r * (kPi - th) - x));
    float a2 = sdcPaper(p + CURL.xy * (r * th - x));
    return max(a1, a2);
  }
  return sdcPaper(p + CURL.xy * (kPi * r - 2.0 * x));
}

vec4 sdcShade(vec2 p) {
  float dim = BOX.w;
  float r = CURL.w;
  vec3 lightDir = normalize(vec3(-0.45, -0.75, 1.1));
  if (r <= 0.0) {
    float a = sdcPaper(p);
    if (a <= 0.0) return vec4(0.0);
    vec3 rgb = sdcFront(p, 1.0);
    float band = dot(p / BOX.xy, vec2(0.7071, 0.7071)) - SHEEN.x + 0.5;
    rgb += SHEEN.y * exp(-band * band / 0.025);
    return vec4(rgb * dim * a, a);
  }
  vec2 n = CURL.xy;
  float x = dot(p, n) - CURL.z;
  float lx = dot(lightDir.xy, n);
  float lz = lightDir.z;
  vec4 top = vec4(0.0);
  vec4 under = vec4(0.0);
  float underFlat = 0.0;
  if (x > r) {
    // Beyond the roll: the paper that was here has been lifted away.
  } else if (x >= 0.0) {
    float s = clamp(x / r, 0.0, 1.0);
    float t2 = kPi - asin(s);
    vec2 q2 = p + n * (r * t2 - x);
    float a2 = sdcPaper(q2);
    if (a2 > 0.0) {
      float dif = sin(t2) * lx - cos(t2) * lz;
      vec3 hv = normalize(lightDir + vec3(0.0, 0.0, 1.0));
      float spec = pow(max(0.0, sin(t2) * dot(hv.xy, n) - cos(t2) * hv.z), 28.0) * 0.35;
      top = vec4(sdcBack(q2, 0.5 + 0.5 * max(dif, 0.0) / lz, spec), a2);
    }
    float t1 = asin(s);
    vec2 q1 = p + n * (r * t1 - x);
    float a1 = sdcPaper(q1);
    if (a1 > 0.0) {
      float dif = -sin(t1) * lx + cos(t1) * lz;
      under = vec4(sdcFront(q1, 0.42 + 0.58 * max(dif, 0.0) / lz), a1);
    }
  } else {
    vec2 q3 = p + n * (kPi * r - 2.0 * x);
    float a3 = sdcPaper(q3);
    if (a3 > 0.0) top = vec4(sdcBack(q3, 0.97, 0.0), a3);
    float a0 = sdcPaper(p);
    if (a0 > 0.0) {
      under = vec4(sdcFront(p, 1.0), a0);
      underFlat = 1.0;
    }
  }
  float sh = 0.0;
  if (HOLES.w > 0.0) {
    vec2 o = normalize(vec2(0.45, 0.75)) * max(r, 2.0) * 0.9;
    sh = (sdcLifted(p - o * 0.35) + sdcLifted(p - o * 0.75) + sdcLifted(p - o * 1.2) + sdcLifted(p - o * 1.7)) * 0.25;
    if (underFlat > 0.5) sh = max(sh, (1.0 - smoothstep(0.0, 0.7 * r, -x)) * 0.6);
    sh *= HOLES.w;
  }
  vec3 rgb = under.rgb * (1.0 - sh) * under.a;
  float alpha = under.a;
  float pageShadow = sh * 0.75 * (1.0 - under.a);
  alpha += pageShadow;
  rgb = top.rgb * top.a + rgb * (1.0 - top.a);
  alpha = top.a + alpha * (1.0 - top.a);
  return vec4(rgb * dim, alpha);
}

void main() {
  vec2 ref = (FlutterFragCoord().xy + U[0].xy) / U[0].z;
  vec3 r = vec3(ref, 1.0);
  vec3 q = vec3(dot(U[1].xyz, r), dot(U[2].xyz, r), dot(U[3].xyz, r));
  vec2 p = q.xy / q.z;
  float inside = step(abs(p.x), U[11].x) * step(abs(p.y), U[11].y);
  fragColor = sdcShade(p) * inside;
}
