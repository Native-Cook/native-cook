import { Skia } from '@shopify/react-native-skia';

/**
 * The scene of Doorway Splash in two passes, a port of the designer's `doorway.frag.glsl` (#65). All the scene's work
 * is in plate px: the plate (1024 × 1536) covers 568 × 852 design pt at x −87.5, and the design (393 × 852 pt) is
 * scaled by the screen's height / 852 and centred across (`uMap` = screen centre x, scale).
 *
 * - `SCENE` renders the layered room at the lensed point pb: light, back dust, contact shadow, reflection, long
 *   shadow, the door leaf in perspective, the traveller with her rim, and the god rays.
 * - `LENS` is the runtime image filter over it: the barrel lens `pb = c + (p − c)(1 − 0.045 r²)`, a light chromatic
 *   fringe (R and B at `pb ± (p − c)·0.004·r²`, #65 answer 2), then the front bokeh, the flare and the vignette, which
 *   the reference evaluates at the unlensed point p.
 *
 * Port notes:
 * - Image children are sampled in pixels; Skia returns them premultiplied, so the traveller and the leaf are
 *   unpremultiplied before use. No colour-space matrix: the canvas is `highBitDepth` (extended sRGB), and Skia has
 *   already put the images in it.
 * - SkSL has no textureLod: `uG2` and `uG3` are 256 × 384 and 128 × 192 raster copies of the traveller, made at load
 *   (#65 answer 7).
 * - The back dust lies under her and the leaf, so it stays in the scene pass, at the screen point that the lens maps
 *   to pb (the lens inverted by a fixed-point iteration).
 * - The scene pass writes gamma-encoded colour; the lens pass decodes it, adds, and encodes again.
 * - Both passes run in device pixels (`uPd` per pt): a runtime image filter under the canvas's pixel-ratio scale
 *   filters a layer at 1 pt per pixel, which came out soft and stepped on the simulator.
 * - Squares are written as products: SkSL's pow is undefined for a negative base (the flare's upper half vanished).
 * - Dust drift closes at 6 s (#65 answer 3): back motes fall 4.5 pt/s, front ones 26/6 pt/s, the sway is sin(2πt/6).
 */

const COMMON = `
const float K=568./1024.; const float2 OFF=float2(-87.5,0.);
const float4 DOOR=float4(306.,130.,714.,1062.); const float F=1500.; const float2 CAM=float2(512.,640.);
const float2 LC=float2(196.5,426.);
uniform float2 uMap; uniform float uPd; uniform float uXf; uniform float uO; uniform float uBreath; uniform float uT;
uniform float uGx; uniform float uGy; uniform float uGs; uniform float uStir; uniform float uLens; uniform float uDust;
float3 lin(float3 c){return pow(max(c,float3(0.)),float3(2.2));}
float hash(float2 p){p=fract(p*float2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
// device pixels (the passes draw with an identity matrix) <-> design pt
float2 design(float2 pos){float2 l=pos/uPd;return float2((l.x-uMap.x)/uMap.y+196.5,l.y/uMap.y);}
float2 screenOf(float2 d){return float2((d.x-196.5)*uMap.y+uMap.x,d.y*uMap.y)*uPd;}
// the doorway's light: the visible gap between the leaf's free edge (uXf) and the right jamb, a floor wedge widening
// toward the viewer, and an ambient falloff; times the breath
float light(float2 q){float xf=uXf;float o=uO;
 float inGap=smoothstep(xf-4.,xf+8.,q.x)*(1.-smoothstep(DOOR.z-4.,DOOR.z+6.,q.x))*smoothstep(DOOR.y-10.,DOOR.y+20.,q.y)*(1.-smoothstep(DOOR.w-6.,DOOR.w+6.,q.y));
 float fy=max(q.y-DOOR.w,0.);float l=xf-fy*.55*o;float r=DOOR.z+fy*.55;
 float floorL=step(DOOR.w-4.,q.y)*smoothstep(l-40.,l+40.,q.x)*(1.-smoothstep(r-50.,r+50.,q.x))*exp(-fy/900.)*smoothstep(0.,.2,o);
 float amb=.32*o*exp(-pow(length((q-float2(510.,700.))/float2(560.,760.)),2.));
 return clamp(inGap+floorL+amb,0.,1.)*uBreath;}
// the dust's swirl round her chest
float2 stirred(float2 p,out float near){float2 gp=float2(uGx,uGy-380.*uGs/.54)*K+OFF;float2 rel=p-gp;near=exp(-dot(rel,rel)/(90.*90.))*uStir;
 return p+near*float2(-rel.y,rel.x)*.35;}
float3 dust(float2 p,float L,float front){float near;float2 pp=stirred(p,near);float cell=front>.5?26.:9.;
 float2 g=floor(pp/cell);float h=hash(g+(front>.5?17.:0.));float2 cp=(g+.5+.4*(float2(hash(g+3.),hash(g+7.))-.5))*cell;
 cp.y-=mod(uT*(front>.5?26./6.:4.5)+h*cell,cell)-cell*.5;cp.x+=sin(uT*6.2831853/6.+h*20.)*2.;
 float dd=length(pp-cp);float tw=.5+.5*sin(uT*2.*3.1416/3.+h*40.);
 if(front>.5)return lin(float3(1.,.78,.5))*step(.9,h)*exp(-dd*dd/9.)*L*tw*.55;
 return lin(float3(1.,.8,.55))*step(.86-.06*near,h)*exp(-dd*dd/.7)*L*tw*(1.4+near*2.);}
`;

/** The layered room at the lensed point. `steps`: the god rays' ray march (24 in the reference; 12 if the look holds). */
export function sceneSource(steps: number) {
  return `
uniform shader uP; uniform shader uL; uniform shader uG; uniform shader uG2; uniform shader uG3;
uniform float uTh; uniform float uGa; uniform float uRoll; uniform float uSwing;
${COMMON}
float3 plate(float2 q){return lin(uP.eval(q).rgb);}
// the door leaf, hinged on the left jamb, swung inward by uTh: (u, v, depth), or u<0 where the pixel misses it
float3 leafUV(float2 q){float W=DOOR.z-DOOR.x;float H=DOOR.w-DOOR.y;float c=cos(uTh);float s=sin(uTh);
 float u=((q.x-CAM.x)-(DOOR.x-CAM.x))/(W*(c-(q.x-CAM.x)*s/F));float Z=u*W*s;
 float v=((q.y-CAM.y)*(F+Z)/F-(DOOR.y-CAM.y))/H;
 float ue=1.+.045*s;if(u<0.||u>ue||v<0.||v>1.)return float3(-1.);return float3(u,v,Z);}
float2 rot(float2 v,float a){float c=cos(a);float s=sin(a);return float2(c*v.x-s*v.y,s*v.x+c*v.y);}
// her texture coordinate: feet at (uGx, uGy), scale uGs, the walking roll about her feet; the suitcase (x < 400,
// y > 780 in her image) swings about the hand at (307, 790)
float2 girlUV(float2 q){float2 g=float2(447.,1460.)+rot(q-float2(uGx,uGy),-uRoll)/uGs;
 float sw=step(g.x,400.)*smoothstep(770.,800.,g.y);return mix(g,float2(307.,790.)+rot(g-float2(307.,790.),-uSwing),sw);}
bool outside(float2 g){return g.x<0.||g.x>1024.||g.y<0.||g.y>1536.;}
half4 raw0(float2 g){return outside(g)?half4(0.):uG.eval(g);}
half4 raw2(float2 g){return outside(g)?half4(0.):uG2.eval(g*.25);}
half4 raw3(float2 g){return outside(g)?half4(0.):uG3.eval(g*.125);}
float3 unpre(half4 c){return float3(c.rgb)/max(float(c.a),.0001);}
// her colour (linear) and eroded alpha: no keyed halo in the hair, green clamped
float4 girlOf(half4 c){float a=smoothstep(.35,.85,float(c.a));float3 col=unpre(c);col.g=min(col.g,max(col.r,col.b)*1.02);return float4(lin(col),a*uGa);}
half4 main(float2 pos){
 float2 pb=design(pos);
 // the screen point p the lens maps to pb, for the back dust
 float2 p=pb;
 if(uLens>.5){for(int i=0;i<4;i++){float2 dv=(p-LC)/LC;p=LC+(pb-LC)/(1.-.045*dot(dv,dv));}}
 float2 q=(pb-OFF)/K;
 float3 lit=plate(q);float3 dark=lit*.02+lin(float3(.022,.026,.045));
 float L=light(q);float3 col=mix(dark,lit,L);
 // dust behind her (most motes): before her layer
 if(uDust>.5)col+=dust(p,L,0.);
 // contact shadow and a soft reflection where her feet meet the floor
 if(uGa>0.&&uGy>DOOR.w){float2 fq=(q-float2(uGx,uGy))/float2(150.*uGs/.54,14.*uGs/.54);col*=1.-.55*uGa*exp(-dot(fq,fq));
  if(q.y>uGy){float2 mq=float2(q.x,2.*uGy-q.y);half4 rc=raw2(girlUV(mq));col+=lin(unpre(rc))*lin(float3(1.,.7,.45))*.12*smoothstep(.3,.9,float(rc.a))*uGa*exp(-(q.y-uGy)/(120.*uGs));}}
 // her long shadow, cast by the door light toward the viewer
 if(q.y>uGy-6.&&uGa>0.){float h=(q.y-uGy)/.95;float2 b=float2(uGx+(q.x-uGx)/(1.+h*.0009),uGy-h);float sa=girlOf(raw0(girlUV(b))).a;
  col*=1.-.72*sa*smoothstep(0.,40.,h)*clamp(L*2.,0.,1.)*exp(-h/1400.);}
 // the door leaf in perspective, its free edge catching the light
 float3 lf=leafUV(q);
 float2 gq=girlUV(q);half4 g0=raw0(gq);float4 gl4=girlOf(g0);float inside=step(uGy,DOOR.w+2.);
 float inOpen=step(DOOR.x,q.x)*step(q.x,DOOR.z)*step(DOOR.y,q.y)*step(q.y,DOOR.w);
 if((lf.x<0.||inside<.5)&&gl4.a>0.){  // her layer goes behind the leaf only while she is inside
  float vis=inside>.5?inOpen:1.;float Lg=clamp(light(float2(uGx,uGy-300.)),0.,1.);
  float near=clamp((uGy-1000.)/290.,0.,1.);                              // lifts slightly as she nears the camera
  float3 gc=gl4.rgb*lin(float3(1.,.72,.52))*(.16+.26*near)*Lg;           // her front falls dark and warm
  float a0=float(g0.a);float rim=clamp((a0-float(raw3(gq).a))*2.6,0.,1.)*a0;
  gc+=lin(float3(1.,.5,.16))*rim*1.8*Lg*uBreath;                          // strong orange rim
  col=mix(col,gc,gl4.a*vis);}
 if(lf.x>=0.&&(inside>.5||gl4.a<.5)){float2 lt=float2(202.,78.)+float2(min(lf.x,1.),lf.y)*float2(618.,1380.);
  float3 wood=lin(unpre(uL.eval(lt)))*(.10+.22*cos(uTh));
  if(lf.x>1.){wood=lin(float3(.55,.30,.14))*(.25+.9*uBreath)+lin(float3(1.,.55,.2))*.35;}  // the leaf's edge face, lit by the room
  wood+=lin(float3(1.,.5,.18))*.9*smoothstep(.93,1.,lf.x)*sin(uTh)*uBreath;          // the free edge catches the light
  wood+=lin(float3(1.,.45,.15))*.18*lf.x*sin(uTh)*uBreath;
  col=wood;}
 // god rays toward the doorway's heart
 float2 src=float2(560.,560.);float3 rays=float3(0.);
 for(int i=0;i<${steps};i++){float f=float(i)/${steps}.;float2 s=mix(q,src,f*.55);float ls=light(s);float lu=dot(plate(s),float3(.3,.59,.11));rays+=lin(float3(1.,.55,.2))*ls*smoothstep(.3,.9,lu);}
 col+=rays/${steps}.*.5;
 return half4(half3(pow(clamp(col,0.,1.),float3(1./2.2))),1.);}
`;
}

/** The lens over the scene pass (`image`, in device pixels, sampled with its own bilinear at pixel centres), then the
 * front bokeh, the flare and the vignette at the unlensed point. */
export const LENS_SOURCE = `
uniform shader image;
uniform float uFlareP; uniform float uFlareS; uniform float uFlareX;
${COMMON}
float3 tap(float2 s){float2 t=s-.5;float2 fr=fract(t);float2 b=floor(t)+.5;
 float3 c00=float3(image.eval(b).rgb);float3 c10=float3(image.eval(b+float2(1.,0.)).rgb);
 float3 c01=float3(image.eval(b+float2(0.,1.)).rgb);float3 c11=float3(image.eval(b+float2(1.,1.)).rgb);
 return mix(mix(c00,c10,fr.x),mix(c01,c11,fr.x),fr.y);}
float3 flare(float2 fd,float sweep){float fy=fd.y/2.;return lin(float3(1.,.6,.3))*uO*(exp(-fy*fy)*exp(-abs(fd.x)/(55.+120.*sweep))*(.28+.4*sweep)+exp(-dot(fd,fd)/60.)*.8);}
half4 main(float2 pos){
 float2 p=design(pos);
 float2 dv=(p-LC)/LC;float r2=dot(dv,dv);
 float3 col;float2 pb=p;
 if(uLens>.5){pb=LC+(p-LC)*(1.-.045*r2);float2 fr=(p-LC)*.004*r2;
  col=float3(tap(screenOf(pb+fr)).r,tap(screenOf(pb)).g,tap(screenOf(pb-fr)).b);}
 else{col=tap(pos);}
 col=lin(col);
 float2 q=(pb-OFF)/K;
 // dust in front of her: few, large, soft bokeh
 if(uDust>.5)col+=dust(p,light(q),1.);
 // anamorphic flare: parked at the hot corner, sweeping across in the second beat (0.1 s crossfades, #65 answer 5)
 if(uFlareP>0.)col+=uFlareP*flare(p-(float2(uXf,150.)*K+OFF),0.);
 if(uFlareS>0.)col+=uFlareS*flare(p-(float2(-200.+1400.*uFlareX,520.)*K+OFF),1.);
 col*=1.-.55*smoothstep(.35,1.25,r2);
 return half4(half3(pow(clamp(col,0.,1.),float3(1./2.2))),1.);}
`;

export const SCENE_24 = Skia.RuntimeEffect.Make(sceneSource(24))!;
export const SCENE_12 = Skia.RuntimeEffect.Make(sceneSource(12))!;
export const LENS = Skia.RuntimeEffect.Make(LENS_SOURCE)!;
