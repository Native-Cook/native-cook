#include <metal_stdlib>
using namespace metal;
// Raw sRGB UNORM bytes; only the authored pow(2.2) / pow(1/2.2) operations transform color.
struct RFPUniforms { float v[16]; float on[25]; };
constexpr sampler rfpSampler(coord::normalized,address::clamp_to_edge,filter::linear);
constant float4 uPane[25] = {float4(410.0,600.0,483.0,659.0),float4(410.0,668.0,483.0,775.0),float4(490.0,560.0,552.0,659.0),float4(490.0,668.0,552.0,775.0),float4(572.0,560.0,648.0,659.0),float4(572.0,668.0,648.0,775.0),float4(655.0,600.0,768.0,659.0),float4(655.0,668.0,768.0,775.0),float4(168.0,650.0,232.0,812.0),float4(240.0,650.0,303.0,812.0),float4(310.0,650.0,348.0,812.0),float4(168.0,830.0,232.0,1018.0),float4(240.0,830.0,303.0,1018.0),float4(310.0,830.0,348.0,1018.0),float4(410.0,836.0,770.0,862.0),float4(410.0,868.0,515.0,1055.0),float4(520.0,878.0,578.0,1058.0),float4(582.0,868.0,688.0,1052.0),float4(692.0,868.0,742.0,1055.0),float4(875.0,800.0,935.0,842.0),float4(945.0,800.0,1010.0,842.0),float4(875.0,850.0,935.0,1000.0),float4(945.0,850.0,1010.0,1000.0),float4(5.0,842.0,32.0,1020.0),float4(38.0,842.0,64.0,1020.0)};
constant float2 uPaneB[25] = {float2(1.0,0.0),float2(0.0,0.9219),float2(1.0,0.0508),float2(0.0,0.5469),float2(1.0,0.3203),float2(0.0,0.2969),float2(1.0,0.4336),float2(0.0,0.9795),float2(2.0,0.1865),float2(2.0,0.459),float2(2.0,0.8047),float2(0.0,0.8633),float2(0.0,0.3672),float2(0.0,0.0625),float2(0.0,0.1699),float2(0.0,0.4441),float2(0.0,0.1855),float2(0.0,0.7813),float2(0.0,0.6641),float2(0.0,0.168),float2(0.0,0.207),float2(0.0,0.6406),float2(0.0,0.4712),float2(0.0,0.96),float2(0.0,0.5664)};
vertex float4 rebuildFundVertex(uint id [[vertex_id]]) { float2 p=float2((id<<1)&2,id&2); return float4(p*2.-1.,0.,1.); }
struct RFPScene { constant RFPUniforms &u;
texture2d<float> uP0;
texture2d<float> uP1;
texture2d<float> uP2;
texture2d<float> uP5;
texture2d<float> uH0;
texture2d<float> uH1;
texture2d<float> uH2;
const float K=568./1024.; const float2 OFF=float2(-87.5,0.); const float2 D=float2(1024.,1536.);
float3 lin(float3 c){return pow(c,float3(2.2));}
float sq(float x){return x*x;}
float2 uvOf(float2 q){return clamp(q/D,0.,1.);}
float3 plateS(float2 q){return uP0.sample(rfpSampler,(uvOf(q)*float2(760.,1140.))/float2(760.0,1140.0)).rgb;}
float3 plate1(float2 q){return uP1.sample(rfpSampler,(uvOf(q)*float2(380.,570.))/float2(380.0,570.0)).rgb;}
float3 plate2(float2 q){return uP2.sample(rfpSampler,(uvOf(q)*float2(190.,285.))/float2(190.0,285.0)).rgb;}
float3 plate5(float2 q){return uP5.sample(rfpSampler,(uvOf(q)*float2(23.,35.))/float2(23.0,35.0)).rgb;}
float hash(float2 p){p=fract(p*float2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise(float2 p){float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+float2(1,0)),f.x),mix(hash(i+float2(0,1)),hash(i+float2(1,1)),f.x),f.y);}
float2 rot(float2 v,float a){float c=cos(a),s=sin(a);return float2(c*v.x-s*v.y,s*v.x+c*v.y);}
float2 peopleUV(float2 q){return float2(511.,1384.)+rot(q-float2(u.v[5],u.v[6]),-u.v[9])/u.v[7];}
bool outside(float2 g){return g.x<0.||g.x>1024.||g.y<0.||g.y>1536.;}
float4 people0(float2 q){float2 g=peopleUV(q);if(outside(g))return float4(0);return uH0.sample(rfpSampler,(g)/float2(1024.0,1536.0));}
float4 people1(float2 q){float2 g=peopleUV(q);if(outside(g))return float4(0);return uH1.sample(rfpSampler,(g*.5)/float2(512.0,768.0));}
float4 people2(float2 q){float2 g=peopleUV(q);if(outside(g))return float4(0);return uH2.sample(rfpSampler,(g*.25)/float2(256.0,384.0));}
float4 run(float2 fc){float2 p=(fc-float2(u.v[12]/2.-196.5*u.v[13]/852.,0.))/(u.v[13]/852.);float2 q=(p-OFF)/K;
 // wet pavement: rain rings ripple the reflections
 float fl=smoothstep(1080.,1120.,q.y);float2 rq=q;
 if(fl>0.&&u.v[4]>0.){float2 g=floor(q/float2(90.,40.));for(int j=0;j<4;j++){float2 gg=g+float2((j==1||j==3)?1.:0.,j>=2?1.:0.);float h=hash(gg);float ph=fract(u.v[2]*.625+h);float2 c=(gg+float2(hash(gg+2.),hash(gg+5.)))*float2(90.,40.);float2 d=(q-c)/float2(1.,.35);float r=length(d);float ring=exp(-sq((r-ph*60.)/4.))*(1.-ph);rq+=normalize(d+1e-4)*ring*5.*fl*step(.35,h);}}
 float3 s=plateS(rq);float3 col=lin(s);
 // sky: the dusk deepens to night; stars and slow clouds come out
 float sky=smoothstep(-.08,.06,s.b-s.r)*smoothstep(.12,.25,dot(s,float3(.3,.59,.11)))*(1.-smoothstep(560.,700.,q.y));
 if(sky*u.v[1]>0.){
  float3 night=mix(lin(float3(.03,.05,.16)),lin(float3(.10,.10,.30)),q.y/700.);
  float cl=noise(q*float2(.004,.012)+float2(u.v[3]*.05,0.))*noise(q*float2(.009,.02)-float2(u.v[3]*.03,0.));
  night+=lin(float3(.35,.30,.55))*cl*.35;
  float st=step(.996,hash(floor(q/3.)))*(.5+.5*sin(u.v[3]*3.+hash(floor(q/3.)+1.)*30.));night+=float3(1.)*st*.8;
  col=mix(col,mix(col*.7,night,.92),sky*u.v[1]);}
 // the facade: dark at the start, lit by the interior as the panes fill
 float facade=step(500.,q.y)*(1.-sky)*(1.-step(1100.,q.y));
 float3 build=col*mix(1.,.45,u.v[1]*(1.-sky))*mix(1.,.24+.76*u.v[0],facade);
 col=build;
 // one pass over the 25 panes: the pane under q (pane rows) and the strongest lit pane above q's column (floor)
 bool rows=q.y>528.&&q.y<1058.;
 float pw=0.;float on=0.;float4 pr=float4(0.);float ph=0.;bool found=false;float above=0.;
 if(rows||fl>0.){for(int i=0;i<25;i++){float4 r=uPane[i];
  if(rows&&!found){float2 b=uPaneB[i];
   float top=b.x==1.?528.+abs(q.x-562.)*.80:(b.x==2.?775.-(q.x-165.)*.65:-1e4);float yt=max(r.y,top+6.);
   if(q.x>r.x&&q.x<r.z&&q.y>yt&&q.y<r.w){pw=smoothstep(0.,3.,min(min(q.x-r.x,r.z-q.x),min(q.y-yt,r.w-q.y)));on=u.on[i];pr=r;ph=b.y;found=true;}}
  if(fl>0.){float ov=smoothstep(r.x-30.,r.x+10.,q.x)*(1.-smoothstep(r.z-10.,r.z+30.,q.x));above=max(above,ov*u.on[i]*(r.w>860.?1.:.6));}}}
 if(found){
   // unlit pane: the sky in the glass, the scene mirrored in it and a sheen; lit pane: the warm interior
   float fy=clamp((q.y-pr.y)/(pr.w-pr.y),0.,1.);
   float3 glass=mix(lin(float3(.30,.36,.58)),lin(float3(.05,.06,.12)),fy)*mix(1.,.55,u.v[1]);
   float3 refl=lin(plate2(float2(1024.-q.x,2.*pr.y-q.y-40.)));
   glass+=refl*.22*(1.-.5*u.v[1]);
   float sx=(q.x-pr.x)/(pr.z-pr.x);float sheen=exp(-sq((sx+fy*.6-(.2+.6*ph))/.09))*(.10+.12*ph);
   glass+=lin(float3(.85,.88,1.))*sheen;
   bool entrance=q.y>860.&&q.x>405.&&q.x<775.;
   float3 interior;
   if(entrance){float2 iq=float2(170.+fmod(q.x-410.,180.),840.+(q.y-868.)*.85);interior=lin(mix(plate1(iq),plate2(iq),.6))*1.18+lin(float3(1.,.72,.38))*.10;}
   else{interior=lin(s)*1.12;}
   interior*=1.+.35*u.v[11];
   col=mix(build,mix(glass,interior,on),pw);}
 // the frozen walker on the path is painted out with nearby floor
 {float2 d=(q-float2(452.,1098.))/float2(46.,50.);float wm=exp(-dot(d,d)*1.2)*step(1058.,q.y);if(wm>.0001){float3 fill=lin(plateS(q+float2(170.,0.)))*(.35+.75*u.v[0]);col=mix(col,fill,wm);}}
 // bloom around the lit panes
 if(q.y>500.&&q.y<1120.){float3 bl=lin(plate5(q));float bw=smoothstep(.15,.35,bl.r-bl.b)*(1.-smoothstep(1060.,1120.,q.y));
  col+=lin(float3(1.,.6,.25))*bw*u.v[0]*u.v[0]*.22*(1.+u.v[11]*.6)+lin(float3(1.,.7,.35))*u.v[10]*.10*bw;}
 // reflections on the wet floor follow the lit windows
 if(fl>0.){col*=mix(1.,.08+1.05*above,fl);}
 // the couple walking in: backlit by the library, rim light, shadow toward us, reflection on the wet floor
 if(u.v[8]>0.){
  float4 h0=people0(q);float a0=float(h0.a);float ha=smoothstep(.35,.85,a0)*u.v[8];
  if(q.y>u.v[6]){float2 mq=float2(q.x,2.*u.v[6]-q.y);float ra=float(people2(mq).a);col+=lin(float3(1.,.65,.35))*.10*smoothstep(.3,.9,ra)*u.v[8]*exp(-(q.y-u.v[6])/(160.*u.v[7]));
   float hh=(q.y-u.v[6])/.7;float2 sq=float2(u.v[5]+(q.x-u.v[5])/(1.+hh*.001),u.v[6]-hh);col*=1.-.45*smoothstep(.3,.9,float(people1(sq).a))*u.v[8]*smoothstep(0.,30.,hh)*exp(-hh/900.);}
  float2 fq=(q-float2(u.v[5],u.v[6]))/float2(380.*u.v[7],30.*u.v[7]);col*=1.-.5*u.v[8]*exp(-dot(fq,fq));
  if(ha>0.){
   float rim=clamp((a0-float(people2(q).a))*1.6,0.,1.)*smoothstep(.5,.95,a0);
   float rimW=smoothstep(.55,.15,(q.y-(u.v[6]-1186.*u.v[7]))/(1186.*u.v[7]));
   float3 hrgb=float3(h0.rgb)/max(a0,1e-4);
   float3 hc=lin(hrgb)*lin(float3(.75,.62,.55))*(.14+.22*u.v[0])+lin(float3(1.,.62,.3))*rim*(.25+.55*u.v[0])*(.35+.65*rimW);
   col=mix(col,hc,ha);}}
 // drizzle streaks in front of the light (closing at 8 s)
 if(u.v[4]>0.){float2 dp=(p+float2(u.v[2]*21.,u.v[2]*259.25))/float2(7.,34.);float2 cell=floor(dp);cell-=floor((cell.y+.5)/61.)*float2(24.,61.);float dh=hash(cell);float2 dc=fract(dp);
  col+=lin(float3(.9,.8,.7))*step(.93,dh)*exp(-sq((dc.x-.5)/.07))*smoothstep(0.,.3,dc.y)*(1.-smoothstep(.6,1.,dc.y))*.10;}
 col*=1.-.35*smoothstep(.5,1.4,length((p-float2(196.5,426.))/float2(220.,470.)));
 return float4(float3(pow(clamp(col,0.,1.),float3(1./2.2))),1.);}

};
fragment float4 rebuildFundScene(float4 pos [[position]], constant RFPUniforms &u [[buffer(0)]], texture2d<float> uP0 [[texture(0)]],texture2d<float> uP1 [[texture(1)]],texture2d<float> uP2 [[texture(2)]],texture2d<float> uP5 [[texture(3)]],texture2d<float> uH0 [[texture(4)]],texture2d<float> uH1 [[texture(5)]],texture2d<float> uH2 [[texture(6)]]) { RFPScene scene{u,uP0,uP1,uP2,uP5,uH0,uH1,uH2}; return scene.run(pos.xy/u.v[14]); }
