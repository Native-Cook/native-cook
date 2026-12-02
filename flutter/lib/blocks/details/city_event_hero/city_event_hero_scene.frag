#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The photo as a spatial scene (CityEventHeroSceneAgsl of the Kotlin build, same maths): depth layers that
// part with the camera, the sundial, night falling floor by floor, the LED facade and the fireworks' light.
// Drawn over the photo rect in logical points; every map is sampled in photo pixels (850 x 1850).
uniform vec3 geo;     // photo left, photo top (pt), pt per photo px
uniform vec3 cam;     // camera offset x, y (photo px), dolly
uniform vec4 sun;     // azimuth, elevation (rad), amount, -
uniform vec3 f0;      // bursts: x, y (pt), light amount
uniform vec3 f1;
uniform vec3 f2;
uniform vec3 c0;      // burst colours
uniform vec3 c1;
uniform vec3 c2;
uniform vec3 smoke;   // seconds since each burst (< 0 = none)
uniform vec3 flare;   // spire tip x, y (pt), amount
uniform vec4 ledA;    // on, scan front (rows), page (-1 none), page's bottom row
uniform vec4 ledB;    // letters lit, day number, portrait y, radius (photo px)
uniform vec4 ledC;    // portrait visible, white flash, field phase (rows), spill
uniform vec4 ledD;    // dissolve, smoke strength, -, -
uniform float drift;
uniform float night;
uniform float mode;   // 0 = whole scene, 1 = tower and near layers only (over the title)
uniform float alpha;
uniform sampler2D photo;
uniform sampler2D fill;
uniform sampler2D towerMask;
uniform sampler2D nearMask;
uniform sampler2D backDepth;
uniform sampler2D depthMap;
uniform sampler2D lightMap;
uniform sampler2D keyMap;
uniform sampler2D bloomMap;
uniform sampler2D bloomKeyMap;
uniform sampler2D facade;
uniform sampler2D glyphs;
uniform sampler2D avatar;

out vec4 fragColor;

const vec2 PH = vec2(850.0, 1850.0);

float sstep(float a, float b, float x) {
  float k = clamp((x - a) / (b - a), 0.0, 1.0);
  return k * k * (3.0 - 2.0 * k);
}
// Android's DECAL tile mode: nothing outside the image.
float inside(vec2 uv) {
  return step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
}
vec3 photoAt(vec2 q) { return texture(photo, q / PH).rgb; }
vec3 fillAt(vec2 q) { return texture(fill, q / PH).rgb; }
float towerAt(vec2 q) { vec2 uv = q / PH; return texture(towerMask, uv).r * inside(uv); }
float nearAt(vec2 q) { vec2 uv = q / PH; return texture(nearMask, uv).r * inside(uv); }
float backDepthAt(vec2 q) { return texture(backDepth, q / PH).r; }
float depthAt(vec2 q) { return texture(depthMap, q / PH).r; }
float lightAt(vec2 q) { vec2 uv = q / PH; return texture(lightMap, uv).r * inside(uv); }
float keyAt(vec2 q) { vec2 uv = q / PH; return texture(keyMap, uv).r * inside(uv); }
float bloomAt(vec2 q) { vec2 uv = q / PH; return texture(bloomMap, uv).r * inside(uv); }
float bloomKeyAt(vec2 q) { vec2 uv = q / PH; return texture(bloomKeyMap, uv).r * inside(uv); }
float facadeAt(float y) { return texture(facade, vec2(0.5, y / 1850.0)).r; }

float hash21(vec2 p) {
  return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 u = fract(p);
  u = u * u * (3.0 - 2.0 * u);
  return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float sq(float x) { return x * x; }
float gateAt(float k, float front) {
  return sstep(k - 0.0350, k, front) * step(0.01, k);
}
float word0(float k) {
  if (k < 0.5) return 18.0;
  if (k < 1.5) return 12.0;
  if (k < 2.5) return 12.0;
  return 0.0;
}
float word1(float k) {
  if (k < 0.5) return 21.0;
  if (k < 1.5) return 16.0;
  if (k < 2.5) return 20.0;
  return 0.0;
}
float word2(float k) {
  if (k < 0.5) return 19.0;
  if (k < 1.5) return 13.0;
  if (k < 2.5) return 12.0;
  if (k < 3.5) return 17.0;
  if (k < 4.5) return 12.0;
  return 0.0;
}
float dateTail(float k) {
  if (k < 0.5) return 0.0;
  if (k < 1.5) return 0.0;
  if (k < 2.5) return 14.0;
  if (k < 3.5) return 11.0;
  if (k < 4.5) return 15.0;
  return 0.0;
}

// Where a layer with parallax share p shows its content at screen photo point P.
vec2 layerUv(vec2 P, float p) {
  float zoom = cam.z * 0.1000 + abs(cam.x) * 0.0025 + abs(cam.y) * 0.0017;
  vec2 F = vec2(428.0000, 650.0000);
  return F + (P - F - cam.xy * p) / (1.0 + zoom * p);
}

// Glyph index of letter k on page p (the words, then the date).
float pageGlyph(float p, float k) {
  if (p < 0.5) return word0(k);
  if (p < 1.5) return word1(k);
  if (p < 2.5) return word2(k);
  float tens = floor(ledB.y / 10.0);
  if (k < 0.5) return 1.0 + tens;
  if (k < 1.5) return 1.0 + ledB.y - 10.0 * tens;
  return dateTail(k);
}

// One LED cell of the facade: colour (already including the panel's brightness).
vec3 ledContent(float col, float row) {
  float b = (col + 0.5) / 29.0000;
  // The boot scan: nothing above its front, a bright edge at it.
  if (row > ledA.y) return vec3(0.0);
  // Colour field behind the message: waves travelling up the tower.
  float w = 0.5 + 0.5 * sin(6.2832 * (row - ledC.z) / 120.0000 + 2.2 * b);
  vec3 c = mix(vec3(0.0200, 0.6200, 0.7200), vec3(0.2200, 0.1400, 0.6200), w) * 0.3000 * (0.8 + 0.4 * hash21(vec2(col, row)));
  c += vec3(0.8200, 0.9600, 1.0000) * exp(-sq((ledA.y - row) / 6.0)) * step(ledA.y, 9999.0);
  // A page of upright letters stacked top to bottom.
  if (ledA.z > -0.5) {
    float p = ledA.z;
    float date = step(2.5000, p);
    float n = date > 0.5 ? 5.0 : (p < 0.5 ? 3.0000 : (p < 1.5 ? 3.0000 : 5.0000));
    float h = n * 40.0000 - 5.0000 + date * 8.0000;
    float yy = h - 1.0 - (row - ledA.w);
    if (date > 0.5 && yy >= 80.0000) yy -= 8.0000;
    float k = floor(yy / 40.0000);
    float inner = yy - k * 40.0000;
    float gc = floor((col - 7.0000) / 3.0000);
    if (yy >= 0.0 && k < n && inner < 35.0000 && gc >= 0.0 && gc < 5.0) {
      float g = pageGlyph(p, k);
      float bit = texture(glyphs, vec2(g * 5.0 + gc + 0.5, floor(inner / 5.0000) + 0.5) / vec2(110.0, 7.0)).r;
      float age = (ledB.x - k) * 0.0400;
      float lit = step(0.0, age);
      vec3 tc = mix(vec3(1.0000, 0.9800, 0.9400), vec3(1.0000, 0.8400, 0.5200), sstep(0.0, 0.1800, age));
      c = mix(c, tc * (1.0 + 0.8 * exp(-max(age, 0.0) / 0.08)), bit * lit);
    }
  }
  // The viewer's portrait, wrapped round the tower, in a gold ring.
  if (ledC.x > 0.5 && ledB.w > 0.3) {
    float y = 1320.0000 - (row + 0.5) * 3.0000;
    float hw = facadeAt(y) * 64.0;
    float x = ((col + 0.5) / 29.0000 - 0.5) * 3.14159 * hw;
    vec2 d = vec2(x, y - ledB.z) / ledB.w;
    float r = length(d);
    if (r < 1.0) {
      vec3 face = texture(avatar, d * 0.5 + 0.5).rgb;
      c = mix(face * 1.2, vec3(1.0000, 0.7800, 0.3600) * 1.2, sstep(0.8, 0.88, r));
    }
  }
  return c;
}

vec4 effect(vec2 xy) {
  float k = geo.z;
  vec2 P = (xy - geo.xy) / k;

  // 1. Layers.
  float moving = step(0.001, abs(cam.x) + abs(cam.y) + cam.z);
  vec2 uvB = P;
  vec2 uvT = P;
  vec2 uvN = P;
  vec3 c = vec3(0.0);
  float aT = 0.0;
  float aN = 0.0;
  if (moving > 0.5) {
    float pb = 0.0800 + 1.6640 * backDepthAt(P);
    uvB = layerUv(P, pb);
    uvT = layerUv(P, 0.5000);
    uvN = layerUv(P, 0.7800);
    float hole = sstep(0.0, 0.35, max(towerAt(uvB), nearAt(uvB)));
    c = mix(photoAt(uvB), fillAt(uvB), hole);
    aT = towerAt(uvT);
    aN = nearAt(uvN);
    if (aT > 0.0) c = mix(c, photoAt(uvT), aT);
    if (aN > 0.0) c = mix(c, photoAt(uvN), aN);
  } else {
    c = photoAt(P);
    aT = towerAt(P);
    aN = nearAt(P);
  }
  float layered = max(aT, aN);
  if (mode > 0.5 && layered < 0.002) return vec4(0.0);
  vec2 uv = aN > 0.5 ? uvN : (aT > 0.5 ? uvT : uvB);
  float lum = dot(c, vec3(0.299, 0.587, 0.114));
  float key = keyAt(uv);
  float obj = max(sstep(0.0, 0.04, key), max(aT, aN));

  // 2. Sundial.
  if (sun.z > 0.0) {
    float az = sun.x;
    float el = sun.y;
    vec3 L = vec3(sin(az) * cos(el), sin(el), cos(az) * cos(el));
    vec3 sc = mix(vec3(1.0000, 0.5200, 0.2400), vec3(1.0000, 0.9300, 0.8000), sstep(0.05, 0.6, el));
    vec3 ray = normalize(vec3((uv.x - 425.0000) / 1000.0000, -(uv.y - 930.0000) / 1000.0000, 1.0));
    float ca = dot(ray, L);
    float glow = 0.9 * exp((ca - 1.0) / 0.05) + 0.35 * exp((ca - 1.0) / 0.45);
    float low = 1.0 - sstep(0.0, 0.45, el);
    float sunlit = 1.0;
    // The tower's shadow on the ground plane (the city behind the near towers).
    if (uvB.y > 932.0000 && uvB.y < 1320.0000 && aN < 0.5 && aT < 0.5) {
      float Z = 1000.0000 / (uvB.y - 930.0000);
      vec2 rel = vec2((uvB.x - 425.0000) * Z / 1000.0000 - 0.0077, Z - 2.5641);
      vec2 d = vec2(-sin(az), -cos(az));
      float len = 2.6333 / tan(max(el, 0.03));
      float along = dot(rel, d);
      float across = abs(rel.x * d.y - rel.y * d.x);
      float w = 0.1179 * clamp(1.0 - along / len, 0.0, 1.0);
      float shade = sstep(0.0, 0.3, along) * sstep(w + 0.03 + 0.05 * along, w * 0.3, across) * sstep(len, len * 0.7, along);
      sunlit = 1.0 - shade;
    }
    // Sunlit surfaces warm and brighten; the shadow keeps the overcast's cool light, a little darker.
    vec3 warmed = c * mix(vec3(1.0), sc * 1.2, 0.5500) * (1.0 + 0.2200 * (0.5 + 0.5 * obj));
    vec3 shaded = c * (1.0 - 0.6200 * 0.5) * vec3(0.8600, 0.9200, 1.0000);
    c = mix(c, mix(shaded, warmed, sunlit), sun.z);
    c += sc * sun.z * glow * (0.2 + sstep(0.3, 0.75, lum)) * 0.8000 * (1.0 - 0.7 * obj);
    c += vec3(1.0000, 0.5200, 0.2400) * sun.z * low * 0.5500 * exp(-sq((uv.y - 890.0000) / 170.0)) * (0.35 + lum) * (1.0 - 0.6 * obj);
    c += vec3(1.0, 0.95, 0.85) * sun.z * sstep(0.99988, 0.99996, ca) * (1.0 - obj);
    // Glass: the tower as a cylinder, a specular band where it mirrors the sun.
    if (aT > 0.0) {
      float hw = max(facadeAt(uvT.y) * 64.0, 0.5);
      float s = clamp((uvT.x - 427.5000) / hw, -0.999, 0.999);
      float th = asin(s);
      vec3 n = vec3(sin(th), 0.0, -cos(th));
      vec3 h = normalize(L + vec3(0.0, 0.0, -1.0));
      float spec = pow(max(dot(n, h), 0.0), 60.0000);
      float diff = max(dot(n, L), 0.0);
      c += sc * sun.z * aT * (spec * 1.5000 + diff * 0.22);
    }
    // Edges facing the sun catch it (depth steps up into a building on its sun side).
    float gx = depthAt(uv + vec2(3.0, 0.0)) - depthAt(uv - vec2(3.0, 0.0));
    float side = L.x < 0.0 ? 1.0 : -1.0;
    c += sc * sun.z * clamp(gx * side * 18.0, 0.0, 1.0) * abs(L.x) * 0.4000 * (1.0 - aT);
  }

  // 3. Night.
  float g = sstep(0.0, 0.7000, night);
  vec3 o = c;
  if (night > 0.0) {
    float front = -0.05 + 1.1 * sstep(0.1500, 1.0, night);
    float up = sstep(940.0000, 250.0000, uv.y);
    vec3 sky = mix(vec3(0.1000, 0.1100, 0.2200), vec3(0.0250, 0.0450, 0.1100), up) * clamp(0.15 + 2.4 * (lum - 0.22), 0.08, 1.6);
    sky += vec3(0.3400, 0.1700, 0.0900) * exp(-sq((uv.y - 930.0000) / 150.0)) * clamp(0.4 + 1.6 * (lum - 0.25), 0.2, 1.2) * sstep(0.3, 1.0, night);
    vec3 nightCol = mix(sky, c * vec3(0.1300, 0.1600, 0.2500), obj);
    vec3 after = vec3(0.2200, 0.0800, 0.1200) * exp(-sq((uv.y - 920.0000) / 160.0)) * sin(3.14159 * g) * (1.0 - obj);
    o = mix(c, nightCol, g) + after;
    float lights = lightAt(uv);
    float gate = gateAt(key, front);
    float edge = exp(-sq((front - key) / 0.0300));
    float warm = step(hash21(floor(uv / vec2(5.0000, 6.0000))), 0.8000);
    vec3 col = mix(vec3(0.8000, 0.8800, 1.0000), vec3(1.0000, 0.7400, 0.4200), warm);
    vec3 Lw = col * lights * gate * (1.0 + 1.4000 * edge) * 1.5000;
    vec3 B = vec3(1.0000, 0.6200, 0.3200) * bloomAt(uv) * gateAt(bloomKeyAt(uv), front) * 0.5500;
    o = 1.0 - (1.0 - o) * (1.0 - clamp(Lw + B, 0.0, 1.0));
  }

  // 4. LED facade and its light.
  if (ledA.x > 0.0) {
    float hwq = facadeAt(uvT.y) * 64.0;
    if (aT > 0.0 && hwq > 0.5) {
      float s = clamp((uvT.x - 427.5000) / hwq, -0.999, 0.999);
      float th = asin(s);
      float yRef = uvT.y + (930.0000 - uvT.y) * 0.0350 * (1.0 - s * s);
      float fl = (1320.0000 - yRef) / 3.0000;
      float cu = (th / 3.14159 + 0.5) * 29.0000;
      float col = floor(cu);
      float row = floor(fl);
      float cellW = hwq * (3.14159 / 29.0000) * max(cos(th), 0.05);
      vec2 m = abs(vec2(fract(cu) - 0.5, fract(fl) - 0.5)) * vec2(cellW, 3.0000);
      float px = 0.6 / max(1.0 + cam.z * 0.1000, 1.0);
      float dotx = sstep(cellW * 0.4 + px, cellW * 0.4 - px, m.x);
      float doty = sstep(1.1400 + px, 1.1400 - px, m.y);
      // Every second row is a floor slab: a darker scanline.
      float slab = 1.0 - 0.35 * step(0.5, fract(row * 0.5));
      float dotv = mix(dotx * doty, 0.55, sstep(2.2, 1.0, cellW)) * slab;
      vec3 e = ledContent(col, row);
      // Cells go dark at random as the panel dissolves.
      e *= step(ledD.x, hash21(vec2(col * 1.7, row)) * 0.999);
      vec3 lit = e * (dotv * 1.3500 + 0.3) + vec3(1.0000, 0.9800, 0.9400) * ledC.y * 0.6 * dotv;
      o = mix(o, o * 0.2800, ledA.x * aT) + lit * ledA.x * aT;
    }
    // Spill: a halo around the tower and its light on the haze and the facing buildings.
    float hwh = max(hwq, 0.0);
    float dEdge = max(abs(uvT.x - 427.5000) - hwh, 0.0) + max(293.0000 - uvT.y, 0.0) * 2.0;
    vec3 sp = mix(vec3(0.5000, 0.7200, 0.8500), vec3(1.0000, 0.7800, 0.4500), step(-0.5, ledA.z) * 0.7);
    float halo = (0.35 * exp(-dEdge / 8.0) + 0.65 * exp(-dEdge / 55.0)) * 0.5500;
    float wash = exp(-dEdge / 170.0) * mix(0.35 + 0.9 * lum, 0.5, obj) * 0.35;
    o += sp * ledC.w * (halo + wash) * (1.0 - aT);
  }

  // 5. Fireworks: light in the burst's colour, falling off in 3D; smoke.
  if (f0.z + f1.z + f2.z > 0.0) {
    float dep = depthAt(uv) * 5.2000;
    float dz = (dep - 1.3) * 70.0000;
    float sky = clamp(2.2 * (lum - 0.25), 0.0, 1.0) * 1.1000 * (1.0 - 0.6 * obj) + 0.05;
    float surf = mix(sky, 0.35 + 0.5 * lum + 0.9 * aT, obj);
    float R2 = sq(260.0000 * k);
    o += c0 * f0.z * surf * exp(-(sq(xy.x - f0.x) + sq(xy.y - f0.y) + dz * dz) / R2);
    o += c1 * f1.z * surf * exp(-(sq(xy.x - f1.x) + sq(xy.y - f1.y) + dz * dz) / R2);
    o += c2 * f2.z * surf * exp(-(sq(xy.x - f2.x) + sq(xy.y - f2.y) + dz * dz) / R2);
  }
  float t2 = sq(xy.x - flare.x) + sq(xy.y - flare.y);
  o += vec3(1.0000, 0.9000, 0.7200) * flare.z * (exp(-t2 / sq(9.0000 * k)) + 0.35 * exp(-t2 / sq(60.0000 * k)));
  if (smoke.x > 0.0 || smoke.y > 0.0 || smoke.z > 0.0) {
    for (int i = 0; i < 3; i++) {
      float tt = i == 0 ? smoke.x : (i == 1 ? smoke.y : smoke.z);
      if (tt > 0.0) {
        vec2 ce = i == 0 ? f0.xy : (i == 1 ? f1.xy : f2.xy);
        ce.y -= 18.0000 * tt;
        float r = 70.0000 * (0.45 + 0.55 * (1.0 - exp(-tt / 0.6)));
        float d2 = (sq(xy.x - ce.x) + sq(xy.y - ce.y)) / (r * r);
        if (d2 < 2.5) {
          vec2 q = (xy - ce) / 26.0 + vec2(drift * 0.15 + float(i) * 5.3, tt * 0.4);
          float n = 0.65 * vnoise(q) + 0.35 * vnoise(q * 2.3 + 7.3);
          float dens = sstep(0.35, 0.75, n) * exp(-d2) * sstep(0.0, 0.2500, tt) * exp(-tt / 1.1000) * ledD.y;
          vec3 lit = vec3(0.3000, 0.3100, 0.3700) + (c0 * f0.z + c1 * f1.z + c2 * f2.z) * 0.35 + vec3(0.3400, 0.1700, 0.0900) * 0.3;
          o = mix(o, lit, dens * 0.4200 * (1.0 - aT * 0.5));
        }
      }
    }
  }

  vec3 res = clamp(o, 0.0, 1.0);
  float a = mode > 0.5 ? layered : 1.0;
  return vec4(res * a, a) * alpha;
}

void main() { fragColor = effect(FlutterFragCoord().xy); }
