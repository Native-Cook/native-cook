// Native Metal translation of the original StageFX potion shaders (MIT, Trần Đình Huy).
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

float rpgInventory_nhash(float2 p) {
  p = fract(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float rpgInventory_vnoise(float2 p) {
  float2 i = floor(p);
  float2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = rpgInventory_nhash(i);
  float b = rpgInventory_nhash(i + float2(1.0, 0.0));
  float c = rpgInventory_nhash(i + float2(0.0, 1.0));
  float d = rpgInventory_nhash(i + float2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float rpgInventory_fbm(float2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * rpgInventory_vnoise(p);
    p = p * 2.03 + float2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

float4 rpgInventoryMask(SwiftUI::Layer layer, float2 size, float2 p) {
 return float4(layer.sample(p / float2(640,768) * size));
}
float4 rpgInventoryLiquidBody(float2 fragCoord, SwiftUI::Layer layer, float2 size, float uTime, float4 uTop, float4 uBase, float4 uSurf, float2 uFloor, float2 uEnergy, float uGlow, float uLens) {

float2 pos = fragCoord;
float t = uTime;
float3 top = uTop.rgb;
float3 base = uBase.rgb;
float3 white = float3(1.0, 1.0, 1.0);
float span = uSurf.w;
float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float m = pos.y - ys;
float2 uv = (pos - float2(uSurf.x, ys)) / span;

if (uLens > 0.5) {
  float k = clamp(-m / max(span * 0.09, 1.0), 0.0, 1.0);
  float3 lc = mix(mix(top, white, 0.3), mix(top, white, 0.52), k);
  float rip = rpgInventory_vnoise(float2(pos.x / 16.0 - t * 0.9, k * 4.0 + t * 0.4));
  lc += white * smoothstep(0.62, 0.92, rip) * 0.16;
  float2 sp = (pos - float2(uSurf.x - span * 0.16, ys - span * 0.055)) / float2(span * 0.17, span * 0.028);
  lc = mix(lc, white, exp(-dot(sp, sp)) * 0.75);
  float lift = 1.0 - smoothstep(0.0, 0.2, k);
  lc = mix(lc, mix(top, white, 0.7), lift * 0.5);
  return float4(lc, 1.0);
}

float depth = clamp((pos.y - ys) / max(uFloor.x - uSurf.y, 40.0), 0.0, 1.2);
// Saturated through: light comes from the tint itself, white only at the very top.
float3 col = mix(top, base * 0.7, smoothstep(0.02, 1.0, depth));
// A violet sheen under the surface, as candy-coloured liquids catch the sky.
col = mix(col, mix(top, float3(0.7, 0.3, 1.0), 0.4), exp(-max(m, 0.0) / 34.0) * 0.32);

// Slow swirls, domain-warped so they fold into each other like syrup.
float2 sw = uv * 2.3 + float2(0.0, uEnergy.y * 7.0);
float2 warp = float2(rpgInventory_fbm(sw + float2(t * 0.11, -t * 0.08)), rpgInventory_fbm(sw + float2(5.2, 1.3) - float2(t * 0.09, -t * 0.12)));
float swirl = rpgInventory_fbm(sw * 1.25 + warp * 2.4 + float2(uEnergy.x * 0.6, t * 0.16));
col = mix(col, mix(top, white, 0.12), smoothstep(0.48, 0.86, swirl) * 0.4);
col *= 0.86 + 0.24 * smoothstep(0.2, 0.75, swirl);

// Caustics: a bright net of light that wanders, strongest just under the surface.
// Soft, broad patches rather than thin veins: at bottle size veins read as cracks.
float2 cuv = uv * 2.8 + warp * 1.2;
float c1 = abs(rpgInventory_vnoise(cuv + float2(t * 0.45, t * 0.2)) - rpgInventory_vnoise(cuv * 1.6 - float2(t * 0.3, -t * 0.38)));
float caust = pow(1.0 - clamp(c1 * 1.7, 0.0, 1.0), 4.0);
col += mix(top, white, 0.25) * caust * (1.0 - smoothstep(0.0, 0.8, depth)) * (0.2 + uEnergy.x * 0.4);

// The heart of the potion glows.
float2 cc = (pos - float2(uSurf.x - span * 0.05, mix(ys, uFloor.x, 0.55))) / (span * 0.42);
float core = exp(-dot(cc, cc) * 1.5);
col += mix(top, white, 0.15) * core * 0.22 * uGlow;

// Meniscus: a bright band under the surface line, a soft shadow just below it.
col = mix(col, mix(top, white, 0.4), exp(-m * m / 50.0) * 0.34);
col *= 1.0 - 0.18 * exp(-(m - 16.0) * (m - 16.0) / 90.0);

// Round body: darker toward the sides, a lit rim where the liquid meets the glass.
float side = abs(pos.x - uSurf.x) / (span * 0.5);
col *= 1.0 - 0.32 * smoothstep(0.45, 1.05, side);
float e = 9.0;
float inner = min(min(rpgInventoryMask(layer, size, pos - float2(e, 0.0)).a, rpgInventoryMask(layer, size, pos + float2(e, 0.0)).a),
                  min(rpgInventoryMask(layer, size, pos - float2(0.0, e)).a, rpgInventoryMask(layer, size, pos + float2(0.0, e)).a));
float wall = 1.0 - inner;
col += mix(top, white, 0.25) * wall * 0.2;
// Light pooled in the bottom, refracted by the base of the bottle.
float pool = exp(-pow(abs(pos.y - uFloor.x + 26.0) / 22.0, 2.0)) * (1.0 - smoothstep(0.2, 0.8, side));
col += mix(top, white, 0.15) * pool * 0.26;
return float4(col, 1.0);

}
float4 rpgInventoryGlass(float2 fragCoord, SwiftUI::Layer layer, float2 size, float4 uSurf, float uTopY) {

float2 pos = fragCoord;
float c0 = rpgInventoryMask(layer, size, pos).a;
if (c0 < 0.004) {
  return float4(0.0, 0.0, 0.0, 0.0);
}
float s1 = 0.0;
float s2 = 0.0;
float2 g = float2(0.0, 0.0);
for (int i = 0; i < 8; i++) {
  float a = float(i) * 0.7853982;
  float2 d = float2(cos(a), sin(a));
  float n1 = rpgInventoryMask(layer, size, pos + d * 6.0).a;
  float n2 = rpgInventoryMask(layer, size, pos + d * 17.0).a;
  s1 += n1;
  s2 += n2;
  g += d * (1.0 - n2);
}
s1 = s1 / 8.0;
s2 = s2 / 8.0;
float rim = clamp((1.0 - s1) * 1.5 + (1.0 - s2) * 0.55, 0.0, 1.0);
float2 nrm = g / max(length(g), 0.001);
float3 lav = float3(0.8, 0.78, 1.0);
float3 cyan = float3(0.78, 0.98, 1.0);
float3 rimCol = mix(lav, cyan, smoothstep(-0.1, 0.9, nrm.y));
float rimLight = 0.55 + 0.45 * max(nrm.y, 0.0) + 0.25 * max(-nrm.x, 0.0);

float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float above = smoothstep(-4.0, 10.0, ys - pos.y);
float span = uSurf.w;
float lean = uSurf.z * 40.0;
// A tall streak just inside the left wall.
float nearLeft = 1.0 - rpgInventoryMask(layer, size, pos - float2(span * 0.13 + lean, 0.0)).a;
float deepLeft = rpgInventoryMask(layer, size, pos - float2(span * 0.05, 0.0)).a;
float ty = (pos.y - uTopY) / max(uSurf.y - uTopY + span * 0.4, 40.0);
float streak = nearLeft * deepLeft * smoothstep(0.0, 0.2, ty) * (1.0 - smoothstep(0.55, 1.0, ty));
// A small soft window glint up and to the left.
float2 wp = (pos - float2(uSurf.x - span * 0.2 + lean, uTopY + span * 0.18)) / float2(span * 0.08, span * 0.05);
float glint = exp(-dot(wp, wp));

float a = rim * rimLight * 0.42 + above * 0.07 + streak * 0.26 + glint * 0.5;
float3 col = rimCol * rim * rimLight * 0.42 + lav * above * 0.07 + float3(1.0) * (streak * 0.26 + glint * 0.5);
a = clamp(a, 0.0, 0.95) * c0;
return float4(col * c0, a);

}
[[ stitchable ]] half4 rpgInventoryPotion(float2 position, SwiftUI::Layer layer, float2 size, float t, half4 topColor, half4 baseColor, float4 meta, float level, float tilt, float agitation, float seed, float cavityTop, device const float *waves, int waveCount, device const float *beads, int beadCount, device const float *pops, int popCount, float glow, float animating, float pixel) {
 float4 top=float4(topColor),base=float4(baseColor);
 float2 p=position/size*float2(640,768);
 float center=(meta.x+meta.y)*320.0,span=(meta.y-meta.x)*640.0;
 float y=(meta.w+(meta.z-meta.w)*level)*768.0;
 float x0=max(meta.x*640-span*.25,1.0),waveWidth=min(meta.y*640+span*.25,639.0)-x0;
 float column=clamp((p.x-x0)/waveWidth*35.0,0.0,35.0);
 int k=int(floor(column)),next=min(k+1,35);
 float xi=x0+waveWidth*float(k)/35.0,xj=x0+waveWidth*float(next)/35.0;
 float wi=waveCount>=36?waves[k]:0,wj=waveCount>=36?waves[next]:0;
 float idleI=animating*(sin(t*1.9+float(k)*.45)*2.2+sin(t*1.1-float(k)*.3)*1.6);
 float idleJ=animating*(sin(t*1.9+float(next)*.45)*2.2+sin(t*1.1-float(next)*.3)*1.6);
 float yi=clamp(y+(xi-center)*tan(tilt)+wi+idleI,8.0,760.0);
 float yj=clamp(y+(xj-center)*tan(tilt)+wj+idleJ,8.0,760.0);
 float surface=mix(yi,yj,fract(column));
 float ui=float(k)/35.0*2.0-1.0,uj=float(next)/35.0*2.0-1.0;
 float lift=mix(span*.09*sqrt(max(0.0,1.0-ui*ui*.45)),span*.09*sqrt(max(0.0,1.0-uj*uj*.45)),fract(column));
 float4 surf=float4(center,y,tan(tilt),span);
 float m=p.y-surface;
 float4 result=float4(0);
 if(m>=-lift) result=rpgInventoryLiquidBody(p,layer,size,t,top,base,surf,float2(meta.w*768,0),float2(agitation,seed),clamp(glow+.35,0.0,1.2),m<0?1.0:0.0);
 for(int i=0;i<beadCount/3;i++) {
  float bx=beads[i*3],by=beads[i*3+1],r=beads[i*3+2];
  float d=length(p-float2(bx,by))/r;
  if(d<1) {
   float alpha=d<.6?mix(.04,.1,d/.6):(d<.86?mix(.1,.42,(d-.6)/.26):mix(.42,0.0,(d-.86)/.14));
   result.rgb+=mix(top.rgb,float3(1),.6)*alpha;result.a=min(1.0,result.a+alpha);
  }
  float under=length(p-float2(bx,by+r*.42))/(r*.55);
  if(under<1) { float a=.3*(1-under);result.rgb+=mix(top.rgb,float3(1),.7)*a;result.a=min(1.0,result.a+a); }
  float shine=length(p-float2(bx-r*.36,by-r*.38))/(r*.34);
  if(shine<1) { float a=.95*(1-shine);result.rgb+=float3(a);result.a=min(1.0,result.a+a); }
 }
 for(int i=0;i<popCount/4;i++) {
  float2 center=float2(pops[i*4],pops[i*4+1]);float age=pops[i*4+2],r=pops[i*4+3];
  float e=1-(1-age)*(1-age),radius=r*(1+2.2*e);
  float2 q=(p-center)/float2(1,.4);
  float distance=abs(length(q)-radius),halfStroke=(1.8*(1-age)+.5)*.5;
  float a=(1-smoothstep(max(0.0,halfStroke-pixel),halfStroke+pixel,distance))*.42*(1-age)*(1-age);
  result.rgb+=mix(top.rgb,float3(1),.6)*a;result.a=min(1.0,result.a+a);
 }
 float slope=(yj-yi)/max(xj-xi,1.0);
 float rimDistance=abs(m)/sqrt(1+slope*slope);
 float rim=(1-smoothstep(max(0.0,1.3-pixel),1.3+pixel,rimDistance))*.8;
 result.rgb=mix(result.rgb,mix(top.rgb,float3(1),.739),rim);result.a=result.a+rim*(1-result.a);
 result=float4(clamp(result.rgb,0.0,1.0),result.a)*rpgInventoryMask(layer,size,p).a;
 float4 glass=rpgInventoryGlass(p,layer,size,surf,cavityTop);
 return half4(glass+result*(1-glass.a));
}


float rpgInventory_roundBox(float2 p, float2 b, float r) {
  float2 q = abs(p) - b + float2(r, r);
  return length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
float rpgInventory_ringLine(float d, float w, float px) {
  return 1.0 - smoothstep(w, w + px * 1.5, abs(d));
}
float rpgInventory_wrapAngle(float a) {
  return fmod(a + 3.14159265, 6.2831853) - 3.14159265;
}

[[ stitchable ]] half4 rpgInventorySeal(float2 fragCoord, half4 color, float2 inputSize, float time) {
float3 uSize=float3(inputSize,0.5);float uTime=time;float2 uI=float2(0.15,0);float4 uA=float4(46.0/255.0,143.0/255.0,224.0/255.0,1),uB=float4(138.0/255.0,214.0/255.0,1,1);float uRadius=17;float2 uParams=float2(3.6,0);

float2 pos = fragCoord;
float2 size = uSize.xy;
float R = min(size.x, size.y) * 0.5;
float2 q = (pos - size * 0.5) / R;
float r = length(q);
float ang = atan2(q.y, q.x);
float px = uSize.z / R;
float t = uTime;
float swell = 1.0 + uI.y * 0.04;
r /= swell;

float lines = 0.0;
lines += rpgInventory_ringLine(r - 0.95, 0.006, px);
lines += rpgInventory_ringLine(r - 0.875, 0.004, px) * 0.8;
lines += rpgInventory_ringLine(r - 0.64, 0.005, px);
lines += rpgInventory_ringLine(r - 0.56, 0.003, px) * 0.7;
lines += rpgInventory_ringLine(r - 0.2, 0.004, px) * 0.8;

// Ticks between the outer rings, turning clockwise.
float a1 = (ang + t * 0.12) / 6.2831853 * 90.0;
float tick = 1.0 - smoothstep(0.12, 0.12 + px * 30.0, abs(fract(a1) - 0.5));
float tickBand = step(0.885, r) * step(r, 0.94);
float major = step(0.5, fract(a1 / 5.0 + 0.1)) ;
lines += tick * tickBand * mix(0.45, 0.9, major);

// Runes: dashes of random length in the middle band, turning the other way.
float a2 = (ang - t * 0.07) / 6.2831853 * 28.0;
float cell = floor(a2);
float f = fract(a2);
float h1 = rpgInventory_nhash(float2(cell, 3.1));
float h2 = rpgInventory_nhash(float2(cell, 7.7));
float rr = (r - 0.66) / 0.19;
float glyphA = step(0.12, f) * step(f, 0.88) * (1.0 - smoothstep(0.06, 0.06 + px * 6.0, abs(rr - 0.3 - h1 * 0.4)));
float glyphB = (1.0 - smoothstep(0.04, 0.04 + px * 30.0, abs(f - 0.2 - h2 * 0.6))) * step(0.15, rr) * step(rr, 0.85);
float glyphs = clamp(glyphA * step(0.3, h2) + glyphB * step(0.45, h1), 0.0, 1.0) * step(0.0, rr) * step(rr, 1.0);
lines += glyphs * 0.75;

// Hexagram: two triangles inscribed in the inner ring, turning slowly.
float rot = t * 0.05;
float hex = 0.0;
for (int k = 0; k < 6; k++) {
  float th = rot + float(k) * 1.0471976;
  float dl = dot(q / swell, float2(cos(th), sin(th))) - 0.32;
  hex += rpgInventory_ringLine(dl, 0.0035, px);
}
lines += hex * step(r, 0.64) * 0.85;

// A comet of light circling the rim, and a slow pulse travelling outward.
float da = rpgInventory_wrapAngle(ang - t * 0.9);
float comet = exp(-da * da / 0.18) * exp(-(r - 0.915) * (r - 0.915) / 0.0012);
float trail = exp(-max(-da, 0.0) * 2.2) * step(da, 0.0) * exp(-(r - 0.915) * (r - 0.915) / 0.0006) * 0.4;
float wave = fract(t * 0.18);
float pulse = exp(-(r - wave) * (r - wave) / 0.004) * (1.0 - wave) * 0.35;

float breath = 0.75 + 0.25 * sin(t * 1.3);
float glow = exp(-abs(r - 0.64) / 0.05) * 0.18 + exp(-abs(r - 0.95) / 0.04) * 0.14;
float energy = clamp(lines, 0.0, 1.0) * breath * (1.0 + uI.y) + (comet + trail) * 0.9 + pulse + glow * breath;
energy *= 1.0 - smoothstep(0.97, 1.0, r);
float a = clamp(energy * uI.x, 0.0, 1.0);
float3 col = mix(uA.rgb, uB.rgb, smoothstep(0.2, 0.95, r));
col = mix(col, float3(1.0), clamp(comet * 0.7 + lines * 0.25, 0.0, 1.0));
return half4(float4(col * a, a));

}
[[ stitchable ]] half4 rpgInventoryHaze(float2 fragCoord, half4 color, float2 inputSize, float time) {
float3 uSize=float3(inputSize,0.5);float uTime=time;float2 uI=float2(0.3,0);float4 uA=float4(28.0/255.0,111.0/255.0,192.0/255.0,1),uB=float4(79.0/255.0,180.0/255.0,1,1);float uRadius=17;float2 uParams=float2(3.6,0);

float2 pos = fragCoord;
float2 size = uSize.xy;
float d = rpgInventory_roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float fade = smoothstep(0.0, 30.0, -d);
float2 uv = pos / 92.0 + float2(uParams.y * 7.0, 0.0);
float t = uTime * 0.07;
float2 w = float2(rpgInventory_fbm(uv + float2(t, -t * 0.6)), rpgInventory_fbm(uv * 1.3 + float2(-t * 0.8, t * 0.5) + float2(4.0, 1.3)));
float n = rpgInventory_fbm(uv * 1.6 + w * 1.9 + float2(t * 0.5, 0.0));
float mist = smoothstep(0.36, 0.86, n);
float streak = smoothstep(0.58, 0.95, rpgInventory_fbm(float2(uv.x * 0.5 - t * 1.4, uv.y * 3.2)));
float3 col = mix(uA.rgb, uB.rgb, smoothstep(0.3, 0.85, w.x));
float a = clamp((mist * 0.8 + streak * 0.35) * fade * inside * uI.x * (1.0 + uI.y * 0.8), 0.0, 1.0);
return half4(float4(col * a, a));

}
[[ stitchable ]] half4 rpgInventorySheen(float2 fragCoord, half4 color, float2 inputSize, float time) {
float3 uSize=float3(inputSize,0.5);float uTime=time;float2 uI=float2(1.0,0);float4 uA=float4(191.0/255.0,233.0/255.0,1,1);float uRadius=12;float2 uParams=float2(3.6,0);

float2 pos = fragCoord;
float2 size = uSize.xy;
float d = rpgInventory_roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float phase = fract(uTime / max(uParams.x, 0.5) + uParams.y);
float travel = phase * 1.9 - 0.45;
float sx = travel * (size.x + size.y) - size.y * 0.5;
float bx = (pos.x + (pos.y - size.y * 0.5) * 0.7 - sx) / max(size.x * 0.085, 6.0);
float band = exp(-bx * bx);
float core = exp(-bx * bx * 9.0);
float rim = rpgInventory_ringLine(d + 1.0, 0.45, uSize.z) * (1.0 - smoothstep(0.0, size.y * 0.75, pos.y));
float glowRim = exp(-max(-d, 0.0) / 4.0) * (1.0 - smoothstep(0.0, size.y, pos.y)) * 0.25;
float a = clamp((band * 0.22 + core * 0.18) * (1.0 + uI.y * 2.0) + rim * 0.55 + glowRim, 0.0, 1.0) * inside * uI.x;
float3 col = mix(uA.rgb, float3(1.0), 0.6);
return half4(float4(col * a, a));

}




[[ stitchable ]] half4 rpgInventoryMeter(float2 fragCoord,half4 color,float2 inputSize,float time,float fill) {
float3 uSize=float3(inputSize,0.5);float uPad=0;float uInset=2;float2 uFill=float2(fill,0);float2 uStripe=float2(30,24);float uTime=time;float4 uTrack=float4(8.0/255.0,27.0/255.0,42.0/255.0,1),uA=float4(4.0/255.0,121.0/255.0,216.0/255.0,1),uB=float4(42.0/255.0,166.0/255.0,236.0/255.0,1);float uFlash=0;float uGlint=fract(time/3.6);

float2 pos = fragCoord;
float2 size = uSize.xy;
float px = uSize.z;
float2 p = pos - float2(uPad, uPad);
float2 bar = size - float2(2.0 * uPad, 2.0 * uPad);
float h = bar.y;
float rTrack = h * 0.5;
float dTrack = rpgInventory_roundBox(p - bar * 0.5, bar * 0.5, rTrack);

// Track: a recessed groove, darker under its top lip, a hairline catching light below.
float inTrack = 1.0 - smoothstep(-px, px, dTrack);
float lip = 1.0 - smoothstep(0.0, h * 0.55, p.y);
float3 track = uTrack.rgb * (1.0 - 0.35 * lip);
track += float3(0.05, 0.12, 0.18) * smoothstep(h * 0.4, h, p.y) * 0.35;
float rim = (1.0 - smoothstep(0.0, 1.2, abs(dTrack + 0.6))) * mix(0.18, 0.4, smoothstep(0.0, h, p.y));
float3 col = track + float3(0.25, 0.45, 0.6) * rim;
float alpha = inTrack;

// Fill.
float ins = uInset;
float fh = h - 2.0 * ins;
float fw = max(fh, (bar.x - 2.0 * ins) * uFill.x);
float2 fc = float2(ins + fw * 0.5, h * 0.5);
float dFill = rpgInventory_roundBox(p - fc, float2(fw * 0.5, fh * 0.5), fh * 0.5);
float inFill = (1.0 - smoothstep(-px, px, dFill)) * step(0.0005, uFill.x);
float u = (p.x - ins) / max(fw, 1.0);
float v = (p.y - ins) / max(fh, 1.0);

// Diagonal stripes that travel toward the leading edge, antialiased.
float period = uStripe.x;
float sx = (p.x + (fh - (p.y - ins)) * 0.9 - uTime * uStripe.y) / period;
float sf = fract(sx);
float aa = px * 1.5 / period;
float stripe = smoothstep(0.0, aa, sf) - smoothstep(0.5, 0.5 + aa, sf);

// A slow energy current: domain-warped noise drifting with the stripes.
float2 q = float2(p.x / 26.0 - uTime * 0.55, p.y / 9.0 + uTime * 0.12);
float warp = rpgInventory_fbm(q + float2(rpgInventory_fbm(q * 0.7 + uTime * 0.2), 0.0));
float energy = smoothstep(0.35, 0.85, warp);

float3 base = mix(uA.rgb, uB.rgb, stripe * 0.62);
base = mix(base, uB.rgb, energy * 0.22);
// Tube shading: a lit rim inside both edges, a glossy band on top.
float edge = 1.0 - smoothstep(0.0, 3.2, -dFill);
base += uB.rgb * edge * 0.45;
float gloss = (1.0 - smoothstep(0.05, 0.55, v)) * (1.0 - smoothstep(0.0, 0.18, v) * 0.35);
base = mix(base, float3(1.0), gloss * 0.22);
// The leading edge burns brighter while the bar grows, and after a gain.
float head = smoothstep(fw - 34.0, fw + ins, p.x) ;
float heat = clamp(uFill.y * 0.6 + uFlash * 0.8 + 0.18 + 0.06 * sin(uTime * 2.6), 0.0, 1.2);
base = mix(base, float3(0.86, 0.97, 1.0), head * head * heat * 0.55);
// The sheen: a soft diagonal band of light sweeping the fill.
float sweep = uGlint * (fw + 80.0) - 40.0;
float bx = (p.x + (p.y - h * 0.5) * 0.8 - sweep) / 13.0;
float band = exp(-bx * bx) * step(0.0, uGlint);
base = mix(base, float3(1.0), band * 0.5);
base *= 1.0 + uFlash * 0.35;

col = mix(col, base, inFill);

// Halo: light spilling out around the fill and off its leading edge.
float glowD = max(dFill, 0.0);
float halo = exp(-glowD / 4.0) * (1.0 - inFill) * (0.2 + 0.5 * uFlash);
float2 hp = (p - float2(ins + fw - fh * 0.3, h * 0.5)) / float2(fh * (1.0 + uFlash * 0.8), fh * (0.42 + uFlash * 0.3));
float hot = exp(-dot(hp, hp)) * heat * (1.0 - inFill) * 0.85;
// Everything outside the bar dies out before the view's edge, so no clipped seam shows.
float dView = min(min(pos.x, size.x - pos.x), min(pos.y, size.y - pos.y));
float fadeV = smoothstep(0.0, uPad * 0.85, dView);
halo *= fadeV;
hot *= fadeV;
float3 glow = uB.rgb * halo + mix(uB.rgb, float3(1.0), 0.55) * hot;
float ga = clamp(halo + hot, 0.0, 1.0) * step(0.0005, uFill.x);

float3 outc = col * alpha + glow;
float outa = clamp(alpha + ga * (1.0 - alpha), 0.0, 1.0);
return half4(float4(outc, outa));

}

[[ stitchable ]] half4 rpgInventoryAura(float2 fragCoord,half4 color,float2 dimensions,float time,half4 topColor,half4 baseColor,float4 meta,float aura,float glow,float seedValue) {
float fit=min(dimensions.x/640.0,dimensions.y/768.0)*.9;
float2 offset=(dimensions-float2(640,768)*fit)*.5;
float left=meta.x*640,right=meta.y*640,cx=(left+right)*.5*fit+offset.x,rx=(right-left)*.5*fit;
float cy=(meta.z+meta.w)*384*fit+offset.y,ry=(meta.w-meta.z)*384*fit;
float3 uSize=float3(dimensions,.5);
float4 uBody=float4(cx,cy,max(rx,ry*.8),max(ry,rx*.8));
float3 uFloor=float3(cx,(meta.w*768+18)*fit+offset.y,rx);
float4 uI=float4(aura,glow,time,seedValue);float4 uTop=float4(topColor),uBase=mix(float4(topColor),float4(baseColor),.5);

float2 pos = fragCoord;
float2 size = uSize.xy;
float t = uI.z;
float seed = uI.w;
float dEdge = min(min(pos.x, size.x - pos.x), min(pos.y, size.y - pos.y));
float edge = smoothstep(0.0, min(size.x, size.y) * 0.18, dEdge);
float breath = 0.9 + 0.1 * sin(t * 1.35 + seed * 6.2831853);

float2 q = (pos - uBody.xy) / (uBody.zw * float2(2.4, 2.1));
float2 nuv = (pos - uBody.xy) / (uBody.z * 1.7) + float2(seed * 5.0, t * 0.1);
float wisp = rpgInventory_fbm(nuv * 1.3 + float2(rpgInventory_fbm(nuv * 0.8 - float2(0.0, t * 0.07)), 0.0) * 1.2);
float wash = exp(-dot(q, q) * 2.1) * (0.7 + 0.55 * wisp) * breath;

float2 b = (pos - uBody.xy) / (uBody.zw * 1.15);
float bloom = exp(-dot(b, b) * 1.7) * breath;

float2 f = (pos - float2(uFloor.x, uFloor.y + uFloor.z * 0.12)) / float2(uFloor.z * 1.55, uFloor.z * 0.28);
float caustic = 0.7 + 0.6 * rpgInventory_fbm(float2(pos.x / 7.0 + t * 0.35, pos.y / 4.0 - t * 0.22) + seed * 3.0);
float pool = exp(-dot(f, f) * 1.9) * caustic;

float2 sh = (pos - float2(uFloor.x, uFloor.y - uFloor.z * 0.02)) / float2(uFloor.z * 0.95, uFloor.z * 0.11);
float shadow = exp(-dot(sh, sh) * 2.2) * 0.42 * uI.y;

float3 hot = mix(uTop.rgb, float3(1.0), 0.2);
float3 col = mix(uBase.rgb, hot, clamp(bloom * 1.1 + pool * 0.6, 0.0, 1.0));
float ga = clamp(wash * 0.56 * uI.x + bloom * 0.46 * uI.y + pool * 0.62 * uI.y, 0.0, 0.92) * edge;
float sa = shadow * edge * (1.0 - clamp(pool, 0.0, 1.0) * 0.6);
float a = ga + sa * (1.0 - ga);
float dither = (rpgInventory_nhash(pos * 1.37 + float2(fract(t * 7.0), 0.0)) - 0.5) / 255.0;
float3 rgb = col * ga + float3(dither) * step(0.004, ga);
return half4(float4(max(rgb, float3(0.0)), a));

}
