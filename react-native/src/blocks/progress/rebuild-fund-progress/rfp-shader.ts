import { Skia } from '@shopify/react-native-skia';

/**
 * Image sizes, px: the library plate (760 × 1140, sampled in the 1024 × 1536 design space) and its mip levels 1, 2
 * and 5; the couple (1024 × 1536, alpha) and its levels 1 and 2. The levels are made once at load by 2 × 2 box
 * halvings, as WebGL's `generateMipmap` builds them.
 */
export const PX = {
  plate: [760, 1140], plate1: [380, 570], plate2: [190, 285], plate5: [23, 35],
  couple: [1024, 1536], couple1: [512, 768], couple2: [256, 384],
};

/**
 * The whole scene in one pass: the library at dusk deepening to night, the 25 panes (unlit glass with the sky, a
 * mirrored scene and a sheen; lit with the warm interior), the facade lit by the interior, bloom, rain rings on the
 * wet floor whose reflections follow the lit panes, the couple walking in (rim, shadow, contact shadow, reflection),
 * drizzle and a vignette. A port of the designer's WebGL 2 reference (`rebuild.frag.glsl` of #66), with these changes:
 * - `textureLod` reads the pre-blurred levels (`uP1`, `uP2`, `uP5`, `uH1`, `uH2`); LOD 1.6 mixes levels 1 and 2;
 * - the pane table, each pane's top line and sheen phase come in as uniforms (`uPane`, `uPaneB`), and the lookups
 *   copy the pane they hit inside the loop (runtime effects index arrays only with the loop index);
 * - the scene is placed by `uOrigin` and scaled by `uS` (height / 852, centred across): `p` below is the reference's
 *   393 × 852 point space;
 * - the drizzle moves 259.25 pt/s down and 21 pt/s across (61 and 24 cells per 8 s, answer 2), and each streak cell is
 *   reduced by that (24, 61) step before its hash, so the pattern after 8 s is the same cells again; `uC` drives the clouds and
 *   stars (the loop time, or a clock that does not wrap in live mode); `uRain` 0 turns the rings and drizzle off;
 * - `pow(x, 2.)` of a signed x is written `x*x` (pow of a negative base is undefined on the GPU);
 * - the couple's colour is unpremultiplied (children give premultiplied colour);
 * - the images' sRGB values go in as they are and the output is sRGB: no colour matrix. The canvas is 8-bit (not
 *   `highBitDepth`), like the poster's offscreen surface, so both share one pipeline; #67's 8-bit canvas of the same
 *   Skia matched its offline sRGB render on the simulator (61 dB), with no Display P3 shift.
 * The pane-bound and floor-bound parts are skipped outside their rows, and both read the pane table in one loop
 * (less code for the first-frame pipeline compile); the result is the same.
 */
export const REBUILD = Skia.RuntimeEffect.Make(`
uniform shader uP0; uniform shader uP1; uniform shader uP2; uniform shader uP5;
uniform shader uH0; uniform shader uH1; uniform shader uH2;
uniform float uProg; uniform float uNight; uniform float uT; uniform float uC; uniform float uRain;
uniform float uHx; uniform float uHy; uniform float uHs; uniform float uHa; uniform float uRoll;
uniform float uHit; uniform float uFund;
uniform float2 uOrigin; uniform float uS;
uniform float uOn[25]; uniform float4 uPane[25]; uniform float2 uPaneB[25];
const float K=568./1024.; const float2 OFF=float2(-87.5,0.); const float2 D=float2(1024.,1536.);
float3 lin(float3 c){return pow(c,float3(2.2));}
float sq(float x){return x*x;}
float2 uvOf(float2 q){return clamp(q/D,0.,1.);}
float3 plateS(float2 q){return uP0.eval(uvOf(q)*float2(760.,1140.)).rgb;}
float3 plate1(float2 q){return uP1.eval(uvOf(q)*float2(380.,570.)).rgb;}
float3 plate2(float2 q){return uP2.eval(uvOf(q)*float2(190.,285.)).rgb;}
float3 plate5(float2 q){return uP5.eval(uvOf(q)*float2(23.,35.)).rgb;}
float hash(float2 p){p=fract(p*float2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise(float2 p){float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+float2(1,0)),f.x),mix(hash(i+float2(0,1)),hash(i+float2(1,1)),f.x),f.y);}
float2 rot(float2 v,float a){float c=cos(a),s=sin(a);return float2(c*v.x-s*v.y,s*v.x+c*v.y);}
float2 peopleUV(float2 q){return float2(511.,1384.)+rot(q-float2(uHx,uHy),-uRoll)/uHs;}
bool outside(float2 g){return g.x<0.||g.x>1024.||g.y<0.||g.y>1536.;}
half4 people0(float2 q){float2 g=peopleUV(q);if(outside(g))return half4(0);return uH0.eval(g);}
half4 people1(float2 q){float2 g=peopleUV(q);if(outside(g))return half4(0);return uH1.eval(g*.5);}
half4 people2(float2 q){float2 g=peopleUV(q);if(outside(g))return half4(0);return uH2.eval(g*.25);}
half4 main(float2 fc){float2 p=(fc-uOrigin)/uS;float2 q=(p-OFF)/K;
 // wet pavement: rain rings ripple the reflections
 float fl=smoothstep(1080.,1120.,q.y);float2 rq=q;
 if(fl>0.&&uRain>0.){float2 g=floor(q/float2(90.,40.));for(int j=0;j<4;j++){float2 gg=g+float2((j==1||j==3)?1.:0.,j>=2?1.:0.);float h=hash(gg);float ph=fract(uT*.625+h);float2 c=(gg+float2(hash(gg+2.),hash(gg+5.)))*float2(90.,40.);float2 d=(q-c)/float2(1.,.35);float r=length(d);float ring=exp(-sq((r-ph*60.)/4.))*(1.-ph);rq+=normalize(d+1e-4)*ring*5.*fl*step(.35,h);}}
 float3 s=plateS(rq);float3 col=lin(s);
 // sky: the dusk deepens to night; stars and slow clouds come out
 float sky=smoothstep(-.08,.06,s.b-s.r)*smoothstep(.12,.25,dot(s,float3(.3,.59,.11)))*(1.-smoothstep(560.,700.,q.y));
 if(sky*uNight>0.){
  float3 night=mix(lin(float3(.03,.05,.16)),lin(float3(.10,.10,.30)),q.y/700.);
  float cl=noise(q*float2(.004,.012)+float2(uC*.05,0.))*noise(q*float2(.009,.02)-float2(uC*.03,0.));
  night+=lin(float3(.35,.30,.55))*cl*.35;
  float st=step(.996,hash(floor(q/3.)))*(.5+.5*sin(uC*3.+hash(floor(q/3.)+1.)*30.));night+=float3(1.)*st*.8;
  col=mix(col,mix(col*.7,night,.92),sky*uNight);}
 // the facade: dark at the start, lit by the interior as the panes fill
 float facade=step(500.,q.y)*(1.-sky)*(1.-step(1100.,q.y));
 float3 build=col*mix(1.,.45,uNight*(1.-sky))*mix(1.,.24+.76*uProg,facade);
 col=build;
 // one pass over the 25 panes: the pane under q (pane rows) and the strongest lit pane above q's column (floor)
 bool rows=q.y>528.&&q.y<1058.;
 float pw=0.;float on=0.;float4 pr=float4(0.);float ph=0.;bool found=false;float above=0.;
 if(rows||fl>0.){for(int i=0;i<25;i++){float4 r=uPane[i];
  if(rows&&!found){float2 b=uPaneB[i];
   float top=b.x==1.?528.+abs(q.x-562.)*.80:(b.x==2.?775.-(q.x-165.)*.65:-1e4);float yt=max(r.y,top+6.);
   if(q.x>r.x&&q.x<r.z&&q.y>yt&&q.y<r.w){pw=smoothstep(0.,3.,min(min(q.x-r.x,r.z-q.x),min(q.y-yt,r.w-q.y)));on=uOn[i];pr=r;ph=b.y;found=true;}}
  if(fl>0.){float ov=smoothstep(r.x-30.,r.x+10.,q.x)*(1.-smoothstep(r.z-10.,r.z+30.,q.x));above=max(above,ov*uOn[i]*(r.w>860.?1.:.6));}}}
 if(found){
   // unlit pane: the sky in the glass, the scene mirrored in it and a sheen; lit pane: the warm interior
   float fy=clamp((q.y-pr.y)/(pr.w-pr.y),0.,1.);
   float3 glass=mix(lin(float3(.30,.36,.58)),lin(float3(.05,.06,.12)),fy)*mix(1.,.55,uNight);
   float3 refl=lin(plate2(float2(1024.-q.x,2.*pr.y-q.y-40.)));
   glass+=refl*.22*(1.-.5*uNight);
   float sx=(q.x-pr.x)/(pr.z-pr.x);float sheen=exp(-sq((sx+fy*.6-(.2+.6*ph))/.09))*(.10+.12*ph);
   glass+=lin(float3(.85,.88,1.))*sheen;
   bool entrance=q.y>860.&&q.x>405.&&q.x<775.;
   float3 interior;
   if(entrance){float2 iq=float2(170.+mod(q.x-410.,180.),840.+(q.y-868.)*.85);interior=lin(mix(plate1(iq),plate2(iq),.6))*1.18+lin(float3(1.,.72,.38))*.10;}
   else{interior=lin(s)*1.12;}
   interior*=1.+.35*uFund;
   col=mix(build,mix(glass,interior,on),pw);}
 // the frozen walker on the path is painted out with nearby floor
 {float2 d=(q-float2(452.,1098.))/float2(46.,50.);float wm=exp(-dot(d,d)*1.2)*step(1058.,q.y);if(wm>.0001){float3 fill=lin(plateS(q+float2(170.,0.)))*(.35+.75*uProg);col=mix(col,fill,wm);}}
 // bloom around the lit panes
 if(q.y>500.&&q.y<1120.){float3 bl=lin(plate5(q));float bw=smoothstep(.15,.35,bl.r-bl.b)*(1.-smoothstep(1060.,1120.,q.y));
  col+=lin(float3(1.,.6,.25))*bw*uProg*uProg*.22*(1.+uFund*.6)+lin(float3(1.,.7,.35))*uHit*.10*bw;}
 // reflections on the wet floor follow the lit windows
 if(fl>0.){col*=mix(1.,.08+1.05*above,fl);}
 // the couple walking in: backlit by the library, rim light, shadow toward us, reflection on the wet floor
 if(uHa>0.){
  half4 h0=people0(q);float a0=float(h0.a);float ha=smoothstep(.35,.85,a0)*uHa;
  if(q.y>uHy){float2 mq=float2(q.x,2.*uHy-q.y);float ra=float(people2(mq).a);col+=lin(float3(1.,.65,.35))*.10*smoothstep(.3,.9,ra)*uHa*exp(-(q.y-uHy)/(160.*uHs));
   float hh=(q.y-uHy)/.7;float2 sq=float2(uHx+(q.x-uHx)/(1.+hh*.001),uHy-hh);col*=1.-.45*smoothstep(.3,.9,float(people1(sq).a))*uHa*smoothstep(0.,30.,hh)*exp(-hh/900.);}
  float2 fq=(q-float2(uHx,uHy))/float2(380.*uHs,30.*uHs);col*=1.-.5*uHa*exp(-dot(fq,fq));
  if(ha>0.){
   float rim=clamp((a0-float(people2(q).a))*1.6,0.,1.)*smoothstep(.5,.95,a0);
   float rimW=smoothstep(.55,.15,(q.y-(uHy-1186.*uHs))/(1186.*uHs));
   float3 hrgb=float3(h0.rgb)/max(a0,1e-4);
   float3 hc=lin(hrgb)*lin(float3(.75,.62,.55))*(.14+.22*uProg)+lin(float3(1.,.62,.3))*rim*(.25+.55*uProg)*(.35+.65*rimW);
   col=mix(col,hc,ha);}}
 // drizzle streaks in front of the light (closing at 8 s)
 if(uRain>0.){float2 dp=(p+float2(uT*21.,uT*259.25))/float2(7.,34.);float2 cell=floor(dp);cell-=floor((cell.y+.5)/61.)*float2(24.,61.);float dh=hash(cell);float2 dc=fract(dp);
  col+=lin(float3(.9,.8,.7))*step(.93,dh)*exp(-sq((dc.x-.5)/.07))*smoothstep(0.,.3,dc.y)*(1.-smoothstep(.6,1.,dc.y))*.10;}
 col*=1.-.35*smoothstep(.5,1.4,length((p-float2(196.5,426.))/float2(220.,470.)));
 return half4(half3(pow(clamp(col,0.,1.),float3(1./2.2))),1.);}
`)!;
