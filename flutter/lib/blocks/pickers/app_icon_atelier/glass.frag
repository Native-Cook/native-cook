#version 460 core
// App Icon Atelier: the page, the Home Screen card and two ray-marched glass pebbles in one pass.
// Converted from the Kotlin AGSL twin of AppIconAtelier.metal; the uniforms are packed as Swift packs them
// (U[i] = the Metal buffer's data[i]) to stay far below Metal's buffer limit.
#include <flutter/runtime_effect.glsl>

uniform vec4 U[29];
uniform sampler2D uWall;
out vec4 fragColor;

const vec2 WALL = vec2(1152.0, 768.0);


const float IOR = 1.47;
float sq(float v) { return v*v; }
float dot2(vec2 v) { return dot(v, v); }

float sdRBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
// the pebble's outline: a squircle a little out of true, like a hand-made thing
float pebble2(vec2 p) {
  p += 0.035*vec2(sin(2.1*p.y + 0.7), sin(1.7*p.x + 2.0));
  return sdRBox(p, vec2(0.93, 0.88), 0.52);
}
float sdPebble(vec3 p) {
  const float r = 0.24;
  float h = 0.36 - 0.08*dot(p.xy, p.xy);       // half thickness: the face is domed
  vec2 w = vec2(pebble2(p.xy) + r, abs(p.z) - h + r);
  return min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - r;
}
// iq's heart, tip at the origin, lobes up to y ~ 1
float sdHeart(vec2 p) {
  p.x = abs(p.x);
  if (p.y + p.x > 1.0) return sqrt(dot2(p - vec2(0.25, 0.75))) - 0.35355339;
  return sqrt(min(dot2(p - vec2(0.0, 1.0)), dot2(p - 0.5*max(p.x + p.y, 0.0))))*sign(p.x - p.y);
}
float sdGlyph(vec3 p) {
  const float k = 0.66;
  const float r = 0.05;
  float d2 = sdHeart(vec2(p.x, p.y + 0.37)/k)*k;
  vec2 w = vec2(d2 + r, abs(p.z - 0.1) - 0.11 + r);
  return min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - r;
}
vec3 nPebble(vec3 p) {
  const float e = 0.0015;
  vec2 k = vec2(1.0, -1.0);
  return normalize(k.xyy*sdPebble(p + k.xyy*e) + k.yyx*sdPebble(p + k.yyx*e) + k.yxy*sdPebble(p + k.yxy*e) + k.xxx*sdPebble(p + k.xxx*e));
}
vec3 nGlyph(vec3 p) {
  const float e = 0.0015;
  vec2 k = vec2(1.0, -1.0);
  return normalize(k.xyy*sdGlyph(p + k.xyy*e) + k.yyx*sdGlyph(p + k.yyx*e) + k.yxy*sdGlyph(p + k.yxy*e) + k.xxx*sdGlyph(p + k.xxx*e));
}

vec3 rx(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x, c*v.y - s*v.z, s*v.y + c*v.z); }
vec3 ry(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(c*v.x + s*v.z, v.y, -s*v.x + c*v.z); }
vec3 rz(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(c*v.x - s*v.y, s*v.x + c*v.y, v.z); }
vec3 toWorld(vec3 v, vec3 pose) { return rz(rx(ry(v, pose.x), pose.y), pose.z); }
vec3 toObj(vec3 v, vec3 pose) { return ry(rx(rz(v, -pose.z), -pose.y), -pose.x); }

// a bright photo studio: soft white walls, a darker floor band (it draws the glass's edges), a big
// soft box high on the left, a strip light on the right, a warm card low on the left
vec3 studio(vec3 r) {
  vec3 c = mix(vec3(0.6, 0.56, 0.74), vec3(0.9, 0.88, 0.97), smoothstep(-0.1, 0.8, r.y));
  c = mix(vec3(0.26, 0.2, 0.44), c, smoothstep(-0.55, 0.02, r.y));
  float box = smoothstep(0.93, 0.95, dot(r, normalize(vec3(-0.45, 0.85, 0.22))));
  c += vec3(1.0)*14.0*box;
  float top = smoothstep(0.7, 0.74, r.y)*(1.0 - smoothstep(0.3, 0.36, abs(r.x + 0.1)));
  c += vec3(1.0)*6.0*top;
  float strip = smoothstep(0.84, 0.87, r.x)*(1.0 - smoothstep(0.3, 0.38, abs(r.y - 0.1)));
  c += vec3(1.0)*9.0*strip;
  c += vec3(1.0, 0.82, 0.9)*0.35*smoothstep(0.7, 0.9, dot(r, normalize(vec3(-0.8, -0.3, 0.5))));
  // a big diffuser in front, high on the left: the soft sheen of the domed face, with its bright core
  vec3 fd = normalize(vec3(-0.32, 0.46, 0.83));
  c += vec3(5.0, 4.9, 5.4)*pow(max(dot(r, fd), 0.0), 16.0);
  return c;
}
// a thin film on the glass: the colour of a soap bubble, shifting with the viewing angle
vec3 film(float cosi, vec3 p) {
  float d = 1.6 + 1.1*cosi + 0.25*sin(3.0*p.x + 2.0*p.y);
  return 0.62 + 0.38*cos(6.2831853*(d + vec3(0.0, 0.33, 0.67)));
}

// the paper, the card and its wallpaper, and the two shadows: everything a pebble sees behind it
vec3 shadowOn(vec3 col, vec2 xy, vec2 f, float s, float strength, vec3 tint) {
  if (strength <= 0.001) return col;
  vec2 q = (xy - f)/vec2(s*1.05, s*0.17);
  float a = exp(-dot(q, q)*1.6)*strength;
  // a coloured shadow: the glass lets its own colour through, brightest in the middle (a caustic)
  vec3 dark = mix(vec3(0.66, 0.62, 0.76), tint*0.85 + 0.08, 0.65);
  col *= mix(vec3(1.0), dark, a*0.85);
  vec2 qc = (xy - f - vec2(-0.08*s, -0.02*s))/vec2(s*0.42, s*0.07);
  col += tint*0.22*exp(-dot(qc, qc)*2.0)*strength;
  return col;
}
vec3 page(vec2 xy) {
  vec3 col = mix(vec3(0.969, 0.961, 0.984), vec3(0.933, 0.918, 0.965), clamp(xy.y/(U[0].xy).y, 0.0, 1.0));
  // a faint pool of light on the pedestal
  float g = exp(-dot2((xy - (U[3].xy) - vec2(0.0, 0.25*(U[4].x)))/((U[4].x)*vec2(2.6, 1.8))));
  col = mix(col, vec3(0.985, 0.978, 1.0), 0.6*g);
  vec2 cc = (U[1]).xy + (U[1]).zw*0.5;
  float dc = sdRBox(xy - cc, (U[1]).zw*0.5, (U[2].x));
  if (dc < 1.0) {
    vec2 fitted = WALL*max((U[1]).z/WALL.x, (U[1]).w/WALL.y);
    vec3 wall = texture(uWall, (xy - (U[1]).xy - ((U[1]).zw - fitted)*0.5)/fitted).rgb;
    col = mix(col, wall, clamp(0.5 - dc/max((U[24].x), 0.2), 0.0, 1.0));
  }
  col = shadowOn(col, xy, (U[18].xy) + vec2(0.0, (U[19].x)*1.1), (U[19].x), 0.5*(U[20].x), (U[22]).rgb);
  col = shadowOn(col, xy, (U[15].xy), (U[4].x), (U[16].x), (U[17].xyz));
  return col;
}

// one pebble. c, s: centre and half width (pt); sqz: squash; a*/b*: the two glasses; front, dir,
// men, phase: the liquid front between them
vec3 glass(vec2 xy, vec2 c, float s, vec3 pose, vec2 sqz, vec4 a0, vec4 a1, vec4 b0, vec4 b1,
          float front, float dir, float men, float phase, out float cover) {
  vec2 u = (xy - c)/(s*sqz);
  float px = (U[24].x)/s;
  vec3 ro = toObj(vec3(0.0, 0.0, 6.0), pose);
  vec3 rdW = normalize(vec3(u.x, -u.y, -6.0));
  vec3 rd = toObj(rdW, pose);
  // bounding sphere
  float b = dot(ro, rd);
  float disc = b*b - (dot(ro, ro) - 2.3);
  cover = 0.0;
  if (disc < 0.0) return vec3(0.0);
  float sd = sqrt(disc);
  float t = -b - sd;
  float tEnd = -b + sd;
  float dmin = 1e3;
  float tBest = t;
  bool hit = false;
  for (int i = 0; i < 64; i++) {
    float d = sdPebble(ro + rd*t);
    if (d < dmin) { dmin = d; tBest = t; }
    if (d < 0.0012) { hit = true; tBest = t; break; }
    t += d*0.8;
    if (t > tEnd) break;
  }
  cover = hit ? 1.0 : 1.0 - smoothstep(0.0, 1.6*px, dmin);
  if (cover <= 0.0) return vec3(0.0);

  vec3 p = ro + rd*tBest;
  vec3 n = nPebble(p);
  vec3 nW = toWorld(n, pose);
  float cosi = clamp(dot(-rd, n), 0.0, 1.0);

  // which glass is here: A or B, split by a wavy liquid front
  float fr = front + 0.06*sin(5.5*p.y + phase) + 0.03*sin(11.0*p.y - 1.7*phase);
  float m = smoothstep(-0.05, 0.05, (p.x - fr)*dir);
  vec4 g0 = mix(a0, b0, m);
  vec4 g1 = mix(a1, b1, m);
  vec3 tint = g0.rgb;
  float dens = g0.a;
  float frost = g1.x;
  float filmK = g1.y;
  float glow = g1.z;

  // the surface: Fresnel reflection of the studio, a soap-film rainbow towards the rim
  float F = 0.04 + 0.96*pow(max(1.0 - cosi, 0.0), 5.0);
  vec3 refl = studio(reflect(rdW, nW));
  refl *= mix(vec3(1.0), film(cosi, p), filmK*(0.35 + 0.65*(1.0 - cosi)));
  refl = mix(refl, vec3(0.92, 0.9, 0.96) + 0.08*refl, frost*0.6);

  // inside: march to the heart or to the back of the glass
  vec3 di = refract(rd, n, 1.0/IOR);
  float tt = 0.012;
  vec3 q = p;
  int what = 0; // 1 heart, 2 back
  for (int k = 0; k < 40; k++) {
    q = p + di*tt;
    float dP = -sdPebble(q);
    float dG = sdGlyph(q);
    if (dG < 0.002) { what = 1; break; }
    if (dP < 0.002) { what = 2; break; }
    tt += max(min(dP, dG)*0.85, 0.006);
  }
  vec3 absorb = pow(max(tint, vec3(0.001)), vec3(dens*tt));
  vec3 body;
  if (what == 1) {
    // the heart: a white slab, lit by the soft box, its sides tinted by the glass around it
    vec3 gn = toWorld(nGlyph(q), pose);
    float key = clamp(dot(gn, normalize(vec3(-0.45, 0.65, 0.62))), 0.0, 1.0);
    vec3 heart = mix(vec3(0.985, 0.975, 1.0), vec3(1.0, 0.93, 0.8), glow);
    vec3 lit = heart*(0.62 + 0.45*key) + 0.1*tint*(1.0 - key);
    body = lit*mix(absorb, vec3(1.0), 0.6 + 0.3*glow) + vec3(1.0, 0.86, 0.62)*glow*0.3;
  } else {
    // through the back: refract out and pick up the page behind the pebble
    vec3 no = nPebble(q);
    vec3 dout = refract(di, -no, IOR);
    vec3 seen;
    if (dot(dout, dout) < 1e-4) {
      seen = min(studio(toWorld(reflect(di, -no), pose)), vec3(1.0))*0.8;
    } else {
      vec3 qW = toWorld(q, pose);
      vec3 dW = toWorld(dout, pose);
      float tp = (qW.z + 1.4)/max(-dW.z, 0.25);
      vec2 hitP = qW.xy + dW.xy*tp;
      vec2 xyB = c + vec2(hitP.x, -hitP.y)*s*sqz;
      seen = page(xyB);
      if (frost > 0.01) {
        float o = 0.22*s;
        vec3 soft = 0.25*(page(xyB + vec2(o, 0.0)) + page(xyB - vec2(o, 0.0)) + page(xyB + vec2(0.0, o)) + page(xyB - vec2(0.0, o)));
        seen = mix(seen, mix(soft, vec3(0.95, 0.94, 0.98), 0.45), frost);
      }
    }
    body = seen*absorb + tint*0.05*dens;
  }
  // a little light scattered in the glass itself: frost glows, colour pools
  body = mix(body, mix(vec3(0.96, 0.95, 0.99), tint, 0.35), frost*0.35);
  // milky glass with a strong film reads as nacre: the rainbow drifts across the whole face
  if (what != 1) body *= mix(vec3(1.0), film(0.25 + 0.6*cosi, p*1.4)*1.1, filmK*frost*0.14);
  vec3 col = mix(body, refl, F);
  // the meniscus: a bright curved line where the two glasses meet
  float glint = exp(-sq((p.x - fr)/0.03))*men;
  col += vec3(1.0, 0.99, 1.0)*0.6*glint*(0.6 + 0.4*cosi);
  col += film(cosi, p)*0.18*exp(-sq((p.x - fr - 0.07*dir)/0.06))*men;
  return col;
}


vec4 effect(vec2 xy) {
  vec3 col = page(xy);
  // the icon in use, in its Home Screen slot
  if ((U[20].x) > 0.001 && dot2(xy - (U[18].xy)) < sq((U[19].x)*1.7)) {
    float s = (U[19].x)*(1.0 + 0.08*(U[21].x));
    float cv;
    vec3 g = glass(xy, (U[18].xy), s, vec3(-0.06, -0.05, 0.0), vec2(1.0), (U[22]), (U[23]), (U[22]), (U[23]), 9.0, 1.0, 0.0, 0.0, cv);
    col = mix(col, g, cv*(U[20].x));
  }
  // the large pebble
  if (dot2(xy - (U[3].xy)) < sq((U[4].x)*1.75)) {
    float cv;
    vec3 g = glass(xy, (U[3].xy), (U[4].x), (U[5].xyz), (U[6].xy), (U[7]), (U[8]), (U[9]), (U[10]), (U[11].x), (U[12].x), (U[13].x), (U[14].x), cv);
    col = mix(col, g, cv);
  }
  // tone: keep the soft box from clipping flat
  col = col/(1.0 + 0.12*max(max(col.r, col.g), col.b) - 0.12);
  vec3 o = clamp(col, 0.0, 1.0);
  // a whisper of dither: the large soft gradients of the page band at 8 bits otherwise
  o += (fract(sin(dot(xy, vec2(12.9898, 78.233)))*43758.5453) - 0.5)/255.0;
  return vec4(o, 1.0);
}

void main() { fragColor = effect(FlutterFragCoord().xy); }
