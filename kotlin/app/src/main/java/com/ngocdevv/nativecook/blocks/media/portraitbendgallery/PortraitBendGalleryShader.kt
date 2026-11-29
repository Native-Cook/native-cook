package com.ngocdevv.nativecook.blocks.media.portraitbendgallery

/** Full approved renderer, including the four turn samples and reflected pass, on API 26+. */
internal val PORTRAIT_BEND_GLSL = """#version 300 es
precision highp float;
uniform float uAlpha; uniform vec2 uResolution; uniform float uDensity;
out vec4 fragColor;

uniform sampler2D uA0; uniform sampler2D uA1; uniform sampler2D uA2; uniform sampler2D uA3;
uniform vec2 uOrigin; uniform float uScale;
uniform float uRot; uniform float uRotV; uniform float uDust; uniform float uGrain; uniform float uFlash;
uniform float uShift; uniform float uZoom; uniform float uSamples; uniform float uFloor;
vec4 sample0(vec2 p){return texture(uA0,p/vec2(4096.,1536.));}
vec4 sample1(vec2 p){return texture(uA1,p/vec2(2048.,768.));}
vec4 sample2(vec2 p){return texture(uA2,p/vec2(1024.,384.));}
vec4 sample3(vec2 p){return texture(uA3,p/vec2(256.,96.));}
const float RR=1200.; const float RP=170.; const float TH=12.; const float PW=226.; const float GAP=20.;
const float Y0=150.; const float Y1=661.; const float FY=667.; const float STEP=.205;
const vec3 CAM=vec3(196.5,426.,-900.); const vec3 C=vec3(196.5,0.,-1200.);
const vec2 PC=vec2(196.5,405.5);
vec3 lin(vec3 c){return pow(c,vec3(2.2));}
float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float sq(float x){return x*x;}
// print k (0..3) at uv; lv 0 / 1 / 2 / 3 = ref's LOD 0 / 1.5 / 2.5 / 4 (cells 1024x1536, 512x768, 256x384, 64x96)
vec3 photo(float k,vec2 uv,float lv){uv=clamp(uv,.001,.999);vec3 c;
 if(lv<.5){vec2 h=vec2(.5/1024.,.5/1536.);uv=clamp(uv,h,1.-h);c=sample0(vec2((k+uv.x)*1024.,uv.y*1536.)).rgb;}
 else if(lv<1.5){vec2 h=vec2(.5/512.,.5/768.);uv=clamp(uv,h,1.-h);c=sample1(vec2((k+uv.x)*512.,uv.y*768.)).rgb;}
 else if(lv<2.5){vec2 h=vec2(.5/256.,.5/384.);uv=clamp(uv,h,1.-h);c=sample2(vec2((k+uv.x)*256.,uv.y*384.)).rgb;}
 else{vec2 h=vec2(.5/64.,.5/96.);uv=clamp(uv,h,1.-h);c=sample3(vec2((k+uv.x)*64.,uv.y*96.)).rgb;}
 return lin(c);}
// studio: two tall softboxes and a top light, in world directions, reflected by the acrylic
vec3 env(vec3 R){float a=atan(R.x,-R.z);float v=1.-smoothstep(.2,.55,abs(R.y+.05));
 float s1=exp(-sq((a+.80)/.11))*v;float s2=exp(-sq((a-.86)/.14))*v*.7;float top=smoothstep(.75,.95,-R.y)*.6;
 return lin(vec3(.16,.08,.05))+vec3(1.,.86,.72)*(s1*.95+s2*.65+top);}
float far(vec2 o,vec2 d,float r){float b=dot(o,d);float c=dot(o,o)-r*r;float a=dot(d,d);float disc=b*b-a*c;if(disc<0.)return -1.;return (-b+sqrt(disc))/a;}
// one bent acrylic panel: inner (concave) face toward the camera, the portrait printed on the back face
bool panel(vec3 ro,vec3 rd,float i,float rot,inout float bt,out vec3 col,float lv){col=vec3(0.);
 float a=i*STEP-rot;vec3 Pc=C+RR*vec3(sin(a),0.,cos(a));vec3 o=normalize(vec3(Pc.x-CAM.x,0.,Pc.z-CAM.z));vec3 A=Pc-o*RP;
 float t=far(ro.xz-A.xz,rd.xz,RP);if(t<0.||t>bt)return false;vec3 P=ro+rd*t;if(P.y<Y0||P.y>Y1)return false;
 vec2 rel=P.xz-A.xz;float psi=atan(dot(rel,vec2(o.z,-o.x)),dot(rel,o.xz));float hw=PW*.5/RP;if(abs(psi)>hw)return false;
 vec3 N=-normalize(vec3(rel.x,0.,rel.y));
 vec3 rr=refract(rd,N,1./1.49);float t2=far(P.xz-A.xz,rr.xz,RP+TH);vec3 Q=P+rr*max(t2,0.);vec2 rq=Q.xz-A.xz;
 float psi2=atan(dot(rq,vec2(o.z,-o.x)),dot(rq,o.xz));
 float u=psi2/(2.*hw)+.5;float v=(Q.y-Y0)/(Y1-Y0);float k=mod(i+uShift,4.);
 float ed=min((hw-abs(psi))*RP,min(P.y-Y0,Y1-P.y));
 vec2 uv=vec2(.5+(u-.5)*(PW/((Y1-Y0)*2./3.)),v);
 vec3 ph=photo(k,uv,lv);
 float fr=.04+.96*pow(1.-max(dot(N,-rd),0.),5.);vec3 R=reflect(rd,N);vec3 e=env(R);
 vec3 c=ph*.92*(1.-fr)+e*fr*1.3;
 float eg=1.-smoothstep(0.,9.,ed);
 if(eg>0.){c=mix(c,photo(k,uv+vec2(sign(psi)*.04*eg,0.),lv+1.)*1.2,eg*.6);c+=lin(vec3(1.,.78,.58))*eg*eg*.9;}
 c+=vec3(1.,.9,.8)*(1.-smoothstep(0.,1.2,ed))*.6;
 c+=e*.10;
 col=c;bt=t;return true;}
vec3 scene(vec3 ro,vec3 rd,float rot,float lv,out float hitT){float bt=1e9;vec3 col=vec3(0.);
 float tr=far(ro.xz-C.xz,rd.xz,RR);vec3 W=ro+rd*tr;float ang=atan(W.x-C.x,W.z-C.z);float io=floor((ang+rot)/STEP+.5);
 vec3 c;if(panel(ro,rd,io,rot,bt,c,lv)){hitT=bt;return c;}
 bool any=false;vec3 c2;
 if(panel(ro,rd,io-1.,rot,bt,c2,lv)){col=c2;any=true;}
 if(panel(ro,rd,io+1.,rot,bt,c2,lv)){col=c2;any=true;}
 hitT=any?bt:-1.;return col;}
// ref's dust at drift time tau: a 7 pt grid, 5 % of the cells hold a mote, lit by the beam
vec3 dust(vec2 ps,float tau){vec2 q=ps/7.+vec2(tau*.2,-tau*.55);vec2 cc=floor(q);vec2 f=fract(q);float h=hash(cc);
 if(h>=.05)return vec3(0.);
 vec2 pp=vec2(hash(cc+1.),hash(cc+2.))*.6+.2;float y=ps.y/852.;
 float beam=exp(-sq((ps.x-196.5)/(70.+y*120.)))*(1.-smoothstep(.12,.19,y));
 return lin(vec3(1.,.85,.7))*(1.-smoothstep(0.,.12,length(f-pp)))*.5*beam;}
vec4 render(vec2 xy){
 vec2 p=(xy-uOrigin)/uScale;
 float Z=1.+.6*uZoom;vec2 m=mix(PC,vec2(196.5,426.),uZoom);vec2 ps=PC+(p-m)/Z;
 float n=uSamples;vec3 col=vec3(0.);float wa=0.;
 for(int s=0;s<4;s++){
  if(float(s)<n){
   float fs=float(s);vec2 jo=vec2(0.);float rot=uRot;
   if(n>1.5){jo=(vec2(mod(fs,2.),floor(fs/2.))-.5)*.33;rot=uRot+(fs/3.-.5)*uRotV/60.;}
   vec2 jp=ps+jo/Z;vec3 rd=normalize(vec3(jp,0.)-CAM);float ht=-1.;vec3 c=vec3(0.);bool keep=true;
   if(uFloor<1.5)c=scene(CAM,rd,rot,0.,ht);
   if(ht<0.){
    if(rd.y>0.&&(FY-CAM.y)/rd.y<3000.){
     if(uFloor>.5&&uFloor<1.5){keep=false;}
     else{float tf=(FY-CAM.y)/rd.y;vec3 F=CAM+rd*tf;vec3 rd2=vec3(rd.x,-rd.y,rd.z);float h2;vec3 rc=scene(F,rd2,rot,2.,h2);
      float fd=tf-900.;vec3 fl=lin(vec3(.09,.05,.035))*(1.-smoothstep(0.,900.,fd)*.5);float fresn=.24+.4*pow(1.-abs(rd.y),4.);
      c=fl+(h2>0.?rc*fresn*exp(-h2/750.):vec3(0.));
      c+=lin(vec3(1.,.8,.6))*.05*exp(-sq((jp.x-196.5)/90.))*smoothstep(700.,760.,jp.y);}}
    else{float y=jp.y/852.;c=mix(lin(vec3(.20,.10,.06)),lin(vec3(.08,.04,.03)),smoothstep(.1,.85,y));
     float beam=exp(-sq((jp.x-196.5)/(55.+y*120.)))*smoothstep(0.,.08,y)*(1.-smoothstep(.12,.19,y));c+=lin(vec3(1.,.82,.62))*beam*.26;
     vec2 sp=(jp-vec2(196.5,-60.))/vec2(260.,360.);c+=lin(vec3(.9,.55,.3))*.12*exp(-dot(sp,sp));}}
   if(keep){col+=c;wa+=1.;}
  }
 }
 if(wa<.5)return vec4(0.);
 col/=wa;
 // dust in the beam
 {float w=uDust/8.;col+=dust(ps,uDust)*(1.-w)+dust(ps,uDust-8.)*w;}
 col+=lin(vec3(1.,.8,.6))*uFlash*.05;
 col*=1.-.4*smoothstep(.55,1.35,length((p-vec2(196.5,430.))/vec2(230.,470.)));
 col+=(hash(p*3.+uGrain)-.5)*.010;
 float al=wa/n;
 return vec4(vec3(pow(clamp(col,0.,1.),vec3(1./2.2))*al),(al));}

void main(){fragColor=render(vec2(gl_FragCoord.x,uResolution.y-gl_FragCoord.y)/uDensity)*uAlpha;}
"""
