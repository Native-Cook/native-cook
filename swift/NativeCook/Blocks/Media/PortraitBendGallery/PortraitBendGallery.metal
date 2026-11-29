#include <metal_stdlib>
using namespace metal;
struct PBGVertex { float4 position [[position]]; };
vertex PBGVertex PortraitBendGalleryVertex(uint id [[vertex_id]]) {
return { float4(id==1?3.:-1.,id==2?3.:-1.,0.,1.) };
}
struct PBGUniforms { float4 scene; float4 clock; float4 layout; };
struct PBGEngine {
PBGUniforms uni;
texture2d<float> uA0,uA1,uA2,uA3;
float mod(float x,float y){return x-y*floor(x/y);}
float4 sample0(float2 p){constexpr sampler sm(coord::normalized,address::clamp_to_edge,filter::linear);return uA0.sample(sm,p/float2(4096.,1536.));}
float4 sample1(float2 p){constexpr sampler sm(coord::normalized,address::clamp_to_edge,filter::linear);return uA1.sample(sm,p/float2(2048.,768.));}
float4 sample2(float2 p){constexpr sampler sm(coord::normalized,address::clamp_to_edge,filter::linear);return uA2.sample(sm,p/float2(1024.,384.));}
float4 sample3(float2 p){constexpr sampler sm(coord::normalized,address::clamp_to_edge,filter::linear);return uA3.sample(sm,p/float2(256.,96.));}
const float RR=1200.; const float RP=170.; const float TH=12.; const float PW=226.; const float GAP=20.;
const float Y0=150.; const float Y1=661.; const float FY=667.; const float STEP=.205;
const float3 CAM=float3(196.5,426.,-900.); const float3 C=float3(196.5,0.,-1200.);
const float2 PC=float2(196.5,405.5);
float3 lin(float3 c){return pow(c,float3(2.2));}
float hash(float2 p){p=fract(p*float2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float sq(float x){return x*x;}
// print k (0..3) at uv; lv 0 / 1 / 2 / 3 = ref's LOD 0 / 1.5 / 2.5 / 4 (cells 1024x1536, 512x768, 256x384, 64x96)
float3 photo(float k,float2 uv,float lv){uv=clamp(uv,.001,.999);float3 c;
 if(lv<.5){float2 h=float2(.5/1024.,.5/1536.);uv=clamp(uv,h,1.-h);c=sample0(float2((k+uv.x)*1024.,uv.y*1536.)).rgb;}
 else if(lv<1.5){float2 h=float2(.5/512.,.5/768.);uv=clamp(uv,h,1.-h);c=sample1(float2((k+uv.x)*512.,uv.y*768.)).rgb;}
 else if(lv<2.5){float2 h=float2(.5/256.,.5/384.);uv=clamp(uv,h,1.-h);c=sample2(float2((k+uv.x)*256.,uv.y*384.)).rgb;}
 else{float2 h=float2(.5/64.,.5/96.);uv=clamp(uv,h,1.-h);c=sample3(float2((k+uv.x)*64.,uv.y*96.)).rgb;}
 return lin(c);}
// studio: two tall softboxes and a top light, in world directions, reflected by the acrylic
float3 env(float3 R){float a=atan2(R.x,-R.z);float v=1.-smoothstep(.2,.55,abs(R.y+.05));
 float s1=exp(-sq((a+.80)/.11))*v;float s2=exp(-sq((a-.86)/.14))*v*.7;float top=smoothstep(.75,.95,-R.y)*.6;
 return lin(float3(.16,.08,.05))+float3(1.,.86,.72)*(s1*.95+s2*.65+top);}
float farHit(float2 o,float2 d,float r){float b=dot(o,d);float c=dot(o,o)-r*r;float a=dot(d,d);float disc=b*b-a*c;if(disc<0.)return -1.;return (-b+sqrt(disc))/a;}
// one bent acrylic panel: inner (concave) face toward the camera, the portrait printed on the back face
bool panel(float3 ro,float3 rd,float i,float rot,thread float& bt,thread float3& col,float lv){col=float3(0.);
 float a=i*STEP-rot;float3 Pc=C+RR*float3(sin(a),0.,cos(a));float3 o=normalize(float3(Pc.x-CAM.x,0.,Pc.z-CAM.z));float3 A=Pc-o*RP;
 float t=farHit(ro.xz-A.xz,rd.xz,RP);if(t<0.||t>bt)return false;float3 P=ro+rd*t;if(P.y<Y0||P.y>Y1)return false;
 float2 rel=P.xz-A.xz;float psi=atan2(dot(rel,float2(o.z,-o.x)),dot(rel,o.xz));float hw=PW*.5/RP;if(abs(psi)>hw)return false;
 float3 N=-normalize(float3(rel.x,0.,rel.y));
 float3 rr=refract(rd,N,1./1.49);float t2=farHit(P.xz-A.xz,rr.xz,RP+TH);float3 Q=P+rr*max(t2,0.);float2 rq=Q.xz-A.xz;
 float psi2=atan2(dot(rq,float2(o.z,-o.x)),dot(rq,o.xz));
 float u=psi2/(2.*hw)+.5;float v=(Q.y-Y0)/(Y1-Y0);float k=mod(i+(uni.scene.z),4.);
 float ed=min((hw-abs(psi))*RP,min(P.y-Y0,Y1-P.y));
 float2 uv=float2(.5+(u-.5)*(PW/((Y1-Y0)*2./3.)),v);
 float3 ph=photo(k,uv,lv);
 float fr=.04+.96*pow(1.-max(dot(N,-rd),0.),5.);float3 R=reflect(rd,N);float3 e=env(R);
 float3 c=ph*.92*(1.-fr)+e*fr*1.3;
 float eg=1.-smoothstep(0.,9.,ed);
 if(eg>0.){c=mix(c,photo(k,uv+float2(sign(psi)*.04*eg,0.),lv+1.)*1.2,eg*.6);c+=lin(float3(1.,.78,.58))*eg*eg*.9;}
 c+=float3(1.,.9,.8)*(1.-smoothstep(0.,1.2,ed))*.6;
 c+=e*.10;
 col=c;bt=t;return true;}
float3 scene(float3 ro,float3 rd,float rot,float lv,thread float& hitT){float bt=1e9;float3 col=float3(0.);
 float tr=farHit(ro.xz-C.xz,rd.xz,RR);float3 W=ro+rd*tr;float ang=atan2(W.x-C.x,W.z-C.z);float io=floor((ang+rot)/STEP+.5);
 float3 c;if(panel(ro,rd,io,rot,bt,c,lv)){hitT=bt;return c;}
 bool any=false;float3 c2;
 if(panel(ro,rd,io-1.,rot,bt,c2,lv)){col=c2;any=true;}
 if(panel(ro,rd,io+1.,rot,bt,c2,lv)){col=c2;any=true;}
 hitT=any?bt:-1.;return col;}
// ref's dust at drift time tau: a 7 pt grid, 5 % of the cells hold a mote, lit by the beam
float3 dust(float2 ps,float tau){float2 q=ps/7.+float2(tau*.2,-tau*.55);float2 cc=floor(q);float2 f=fract(q);float h=hash(cc);
 if(h>=.05)return float3(0.);
 float2 pp=float2(hash(cc+1.),hash(cc+2.))*.6+.2;float y=ps.y/852.;
 float beam=exp(-sq((ps.x-196.5)/(70.+y*120.)))*(1.-smoothstep(.12,.19,y));
 return lin(float3(1.,.85,.7))*(1.-smoothstep(0.,.12,length(f-pp)))*.5*beam;}
float4 render(float2 xy){
 float2 p=(xy-(float2(uni.layout.x,0.)))/(uni.layout.y);
 float Z=1.+.6*(uni.scene.w);float2 m=mix(PC,float2(196.5,426.),(uni.scene.w));float2 ps=PC+(p-m)/Z;
 float n=(4.);float3 col=float3(0.);float wa=0.;
 for(int s=0;s<4;s++){
  if(float(s)<n){
   float fs=float(s);float2 jo=float2(0.);float rot=(uni.scene.x);
   if(n>1.5){jo=(float2(mod(fs,2.),floor(fs/2.))-.5)*.33;rot=(uni.scene.x)+(fs/3.-.5)*(uni.scene.y)/60.;}
   float2 jp=ps+jo/Z;float3 rd=normalize(float3(jp,0.)-CAM);float ht=-1.;float3 c=float3(0.);bool keep=true;
   if((0.)<1.5)c=scene(CAM,rd,rot,0.,ht);
   if(ht<0.){
    if(rd.y>0.&&(FY-CAM.y)/rd.y<3000.){
     if((0.)>.5&&(0.)<1.5){keep=false;}
     else{float tf=(FY-CAM.y)/rd.y;float3 F=CAM+rd*tf;float3 rd2=float3(rd.x,-rd.y,rd.z);float h2;float3 rc=scene(F,rd2,rot,2.,h2);
      float fd=tf-900.;float3 fl=lin(float3(.09,.05,.035))*(1.-smoothstep(0.,900.,fd)*.5);float fresn=.24+.4*pow(1.-abs(rd.y),4.);
      c=fl+(h2>0.?rc*fresn*exp(-h2/750.):float3(0.));
      c+=lin(float3(1.,.8,.6))*.05*exp(-sq((jp.x-196.5)/90.))*smoothstep(700.,760.,jp.y);}}
    else{float y=jp.y/852.;c=mix(lin(float3(.20,.10,.06)),lin(float3(.08,.04,.03)),smoothstep(.1,.85,y));
     float beam=exp(-sq((jp.x-196.5)/(55.+y*120.)))*smoothstep(0.,.08,y)*(1.-smoothstep(.12,.19,y));c+=lin(float3(1.,.82,.62))*beam*.26;
     float2 sp=(jp-float2(196.5,-60.))/float2(260.,360.);c+=lin(float3(.9,.55,.3))*.12*exp(-dot(sp,sp));}}
   if(keep){col+=c;wa+=1.;}
  }
 }
 if(wa<.5)return float4(0.);
 col/=wa;
 // dust in the beam
 {float w=(uni.clock.x)/8.;col+=dust(ps,(uni.clock.x))*(1.-w)+dust(ps,(uni.clock.x)-8.)*w;}
 col+=lin(float3(1.,.8,.6))*(uni.clock.z)*.05;
 col*=1.-.4*smoothstep(.55,1.35,length((p-float2(196.5,430.))/float2(230.,470.)));
 col+=(hash(p*3.+(uni.clock.y))-.5)*.010;
 float al=wa/n;
 return float4(float3(pow(clamp(col,0.,1.),float3(1./2.2))*al),al);}

};
fragment float4 PortraitBendGalleryFragment(PBGVertex in [[stage_in]],constant PBGUniforms& u [[buffer(0)]],
texture2d<float> a0 [[texture(0)]],texture2d<float> a1 [[texture(1)]],texture2d<float> a2 [[texture(2)]],texture2d<float> a3 [[texture(3)]]) {
PBGEngine e{u,a0,a1,a2,a3}; return e.render(in.position.xy/u.layout.z)*u.clock.w;
}
