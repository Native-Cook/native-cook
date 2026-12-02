#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 page_rect; uniform sampler2D page;
uniform vec4 bear_rect; uniform sampler2D bear;
uniform vec4 hug_rect; uniform sampler2D hug;
uniform vec4 skin_rect; uniform sampler2D skin;
uniform vec4 ext[144];
uniform vec4 rad[25];
uniform vec4 grp[12];
uniform vec4 xf[36];
uniform vec4 uA; // t, gem, display, spotlight
uniform vec4 uB; // reset, polish, hue, reduced
uniform vec4 uC; // pitch, yaw, tiltX, tiltY
uniform vec4 uD; // polishX, breath, breathX, breathY
uniform vec4 uE; // core, assembled, device pixels per point, completion flash
const float PI=3.14159265;
vec2 sprUV(vec2 p, vec4 r, float deg){vec2 c=r.xy+r.zw*0.5;float a=-deg*3.14159265/180.0;vec2 d=p-c;d=vec2(d.x*cos(a)-d.y*sin(a),d.x*sin(a)+d.y*cos(a));return (d+c-r.xy)/r.zw;}
float dec(vec2 u){return step(0.0,u.x)*step(u.x,1.0)*step(0.0,u.y)*step(u.y,1.0);}

float sat(float x){return clamp(x,0.0,1.0);}
float phase(float t,float a,float b){return sat((t-a)/(b-a));}
float fadePhase(float t,float a,float b){float u=phase(t,a,b);return u*u*(3.0-2.0*u);}
vec3 rotX(vec3 p,float a){float c=cos(a);float s=sin(a);return vec3(p.x,p.y*c-p.z*s,p.y*s+p.z*c);}
vec3 rotY(vec3 p,float a){float c=cos(a);float s=sin(a);return vec3(p.x*c+p.z*s,p.y,-p.x*s+p.z*c);}
vec3 fwd(vec3 p){return rotY(rotX(p,uC.x),uC.y);}
vec3 toWorld(vec3 v,vec4 R0,vec4 R1,vec4 R2){return R0.xyz*v.x+R1.xyz*v.y+R2.xyz*v.z;}
vec3 worldPoint(vec3 p,vec4 R0,vec4 R1,vec4 R2){return toWorld(p-vec3(R0.w,R1.w,R2.w),R0,R1,R2);}
float softbox(vec3 r,vec3 c,vec3 rt,vec3 up,vec2 size){
 float facing=dot(r,c);vec2 uv=vec2(dot(r,rt),dot(r,up))/max(0.001,facing);
 vec2 q=abs(uv)-size;
 float ap=(1.0-smoothstep(-0.014,0.014,max(q.x,q.y)))*step(0.01,facing);
 vec2 l=uv/max(size,vec2(0.001));
 return ap*(0.12+0.88*exp(-dot(l,l)*2.4));
}
float pinLight(vec3 r,vec3 c,vec3 rt,vec3 up){
 float facing=dot(r,c);vec2 uv=vec2(dot(r,rt),dot(r,up))/max(0.001,facing);
 vec2 q=uv/0.006;float k=max(0.0,1.0-dot(q,q));return k*k*step(0.01,facing)*12.0;
}
vec3 environment(vec3 ray){
 vec3 r=normalize(ray);
 float key=softbox(r,vec3(-0.179928,0.779688,0.599760),vec3(0.957826,0.000000,0.287348),vec3(0.224042,0.626168,-0.746806),vec2(0.120000,0.055000))*8.0;
 float left=softbox(r,vec3(-0.615690,-0.554370,0.560000),vec3(0.672858,0.000000,0.739772),vec3(-0.410107,0.832270,0.373012),vec2(0.045000,0.300000))*7.0+softbox(r,vec3(0.169636,-0.269421,0.947964),vec3(0.984363,0.000000,-0.176149),vec3(0.047458,0.963022,0.265209),vec2(0.080000,0.250000))*7.0;
 float right=softbox(r,vec3(0.799775,0.127964,0.586502),vec3(0.591364,0.000000,-0.806405),vec3(-0.103191,0.991779,-0.075673),vec2(0.019000,0.120000))*14.0;
 float back=softbox(r,vec3(0.149441,0.647576,-0.747203),vec3(-0.980581,0.000000,-0.196116),vec3(-0.127000,0.762001,0.635001),vec2(0.100000,0.035000))*7.0;
 float lower=softbox(r,vec3(-0.475430,-0.745020,0.467880),vec3(0.701425,0.000000,0.712743),vec3(-0.531008,0.667042,0.522575),vec2(0.055000,0.055000))*0.42;
 float lowerRight=softbox(r,vec3(0.772905,-0.634005,0.025600),vec3(0.033104,0.000000,-0.999452),vec3(0.633657,0.773329,0.020988),vec2(0.050000,0.028000))*0.22;
 float bounce=pow(max(0.0,dot(r,vec3(-0.309426,-0.721995,-0.618853))),18.0)*0.025;
 float room=pow(max(0.0,dot(r,vec3(-0.275241,0.880771,0.385337)))*0.5+0.5,3.0)*0.003;
 float wall=pow(max(0.0,dot(r,vec3(0.618853,-0.309426,-0.721995)))*0.5+0.5,5.0)*0.018;
 float pins=pinLight(r,vec3(0.278374,-0.790470,0.545588),vec3(0.890753,0.000000,-0.454487),vec3(0.359258,0.612501,0.704113))+pinLight(r,vec3(0.189659,-0.940826,0.280847),vec3(0.828729,0.000000,-0.559650),vec3(0.526533,0.338889,0.779690));
 return vec3(room)*vec3(0.90,0.94,1.0)+vec3(left)*vec3(0.72,0.86,1.0)+vec3(key+right+back+lower+lowerRight+pins)+mix(vec3(1.0,0.12,0.55),vec3(0.48,0.09,1.0),uB.z)*(bounce+wall);
}
vec3 amethyst(vec3 c){return clamp(vec3(dot(c,vec3(0.58,0.42,0.0)),dot(c,vec3(-0.16,1.12,0.04)),dot(c,vec3(0.75,-0.25,0.5))),0.0,1.0);}
vec3 bearColour(vec3 c){return clamp(c*vec3(0.956408,1.032831,1.030621)+vec3(0.019412,0.024,-0.005808),0.0,1.0);}
vec3 backdrop(vec2 screen){
 vec3 bg=vec3(texture(page, (screen - page_rect.xy) / page_rect.zw).rgb);
 vec2 lamp=(screen-vec2(177.0,282.0))/vec2(120.0,94.0);
 bg=mix(bg,vec3(0.92,0.79,0.87),exp(-dot(lamp,lamp)*1.5)*sat(uA.z)*0.15);
 float keep=1.0-uB.x;
 vec2 p=screen-uC.zw*keep;
 vec4 rest=vec4((texture(bear, sprUV(p, bear_rect, 2.0)) * dec(sprUV(p, bear_rect, 2.0))));vec4 hg=vec4((texture(hug, sprUV(p, hug_rect, 2.0)) * dec(sprUV(p, hug_rect, 2.0))));
 float open=sat(uA.z)*keep;
 float a=rest.a*(1.0-open)*(1.0-smoothstep(292.0,332.0,p.y));
 float b=hg.a*open*(1.0-smoothstep(310.0,350.0,p.y));
 float radius=mix(-24.0,230.0,uB.z*keep);
 float wave=1.0-smoothstep(radius-18.0,radius+18.0,distance(p,vec2(175.0,278.0)));
 if(uB.z<=0.0){wave=0.0;} if(uB.z*keep>=1.0){wave=1.0;}
 vec3 rc=bearColour(rest.rgb/max(rest.a,0.001));vec3 hc=bearColour(hg.rgb/max(hg.a,0.001));
 rc=mix(rc,amethyst(rc),wave);hc=mix(hc,amethyst(hc),wave);
 bg=mix(bg,rc,a);bg=mix(bg,hc,b);
 return pow(max(bg,vec3(0.0)),vec3(2.2));
}
vec3 plaque(vec3 wp,vec3 wr){
 if(wr.z<=0.015){return vec3(0.0);}
 float travel=(0.58-wp.z)/wr.z;if(travel<=0.0||travel>4.0){return vec3(0.0);}
 vec3 q=wp+wr*travel;vec2 sc=vec2(175.0,278.0)+vec2(q.x,-q.y)*105.0;
 vec2 dl=sc-vec2(187.5,291.0);float c=cos(-0.36);float s=sin(-0.36);
 vec2 v=vec2(dl.x*c+dl.y*s,-dl.x*s+dl.y*c);
 vec2 pp=abs(v)-vec2(33.5,3.0);float sdf=length(max(pp,vec2(0.0)))+min(max(pp.x,pp.y),0.0)-38.0;
 vec3 albedo=mix(vec3(0.95,0.025,0.72),vec3(0.33,0.004,0.31),sat((v.y+41.0)/82.0));
 return albedo*0.97*(1.0-smoothstep(-1.0,3.0,sdf))*uA.y;
}
vec3 exitLight(vec3 pos,vec3 ray,vec4 R0,vec4 R1,vec4 R2){
 vec3 wp=worldPoint(pos,R0,R1,R2);vec3 wr=normalize(toWorld(ray,R0,R1,R2));
 vec3 light=environment(normalize(wr+wp*vec3(0.16,0.13,0.08)))+plaque(wp,wr);
 if(wr.z<-0.015){
  float travel=(-0.65-wp.z)/wr.z;
  if(travel>=0.0&&travel<=10.0){vec3 q=wp+wr*travel;light+=backdrop(vec2(175.0,278.0)+vec2(q.x,-q.y)*105.0+uC.zw*(1.0-uB.x));}
 }
 return light;
}
vec3 screenTx(vec3 pos,vec3 ray,vec3 n,float ior,vec4 R0,vec4 R1,vec4 R2){
 vec3 wp=worldPoint(pos,R0,R1,R2);vec3 wr=toWorld(refract(ray,n,1.0/ior),R0,R1,R2);
 if(wr.z>=-0.015){return vec3(0.0);}
 float travel=(-0.65-wp.z)/wr.z;if(travel<0.0||travel>10.0){return vec3(0.0);}
 vec3 q=wp+wr*travel;
 vec2 pt=vec2(175.0,278.0)+vec2(q.x,-q.y)*105.0+uC.zw*(1.0-uB.x);
 vec2 vi=vec2(175.0,245.0)+(pt-vec2(175.0,278.0))*0.58+vec2(wr.x,-wr.y)*90.0;
 return mix(backdrop(pt),backdrop(vi),0.65);
}
// Inside the closed union (g < 0) only exterior facets end a path; inside one display piece its
// open radial cut does too, and the seam shared by its two sectors never does.
vec4 traceExit(vec3 o,vec3 d,int g){
 float best=10000.0;vec3 bn=vec3(0.0,0.0,-1.0);
 for(int k=0;k<24;k++){
  if(g>=0&&(k/2)!=g){continue;}
  vec3 rel=o-grp[k/2].xyz;float pr=dot(rel,d);float rr=grp[k/2].w+0.01;float outside=dot(rel,rel)-rr*rr;
  if(pr*pr-outside<0.0||(pr>0.0&&outside>0.0)){continue;}
  float lo=-10000.0;float hi=10000.0;vec3 nOut=vec3(0.0,0.0,-1.0);int fO=0;bool miss=false;
  {vec3 pn=vec3(0.0,0.0,1.0);float pw=0.650000;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=0;}}}}{vec3 pn=ext[k*6+0].xyz;float pw=ext[k*6+0].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=1;}}}}{vec3 pn=ext[k*6+1].xyz;float pw=ext[k*6+1].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=2;}}}}{vec3 pn=ext[k*6+2].xyz;float pw=ext[k*6+2].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=3;}}}}{vec3 pn=ext[k*6+3].xyz;float pw=ext[k*6+3].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=4;}}}}{vec3 pn=ext[k*6+4].xyz;float pw=ext[k*6+4].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=5;}}}}{vec3 pn=ext[k*6+5].xyz;float pw=ext[k*6+5].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=6;}}}}{vec3 pn=rad[k].xyz;float pw=rad[k].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=7;}}}}{vec3 pn=(-rad[k+1].xyz);float pw=(-rad[k+1].w);float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){if(dist<0.0){miss=true;}}else{float a=dist/den;if(den<0.0){if(a>lo){lo=a;}}else{if(a<hi){hi=a;nOut=pn;fO=8;}}}}
  if(miss||hi<max(0.0,lo)||hi<=0.00001){continue;}
  int seamId=((k-(k/2)*2)==0)?8:7;
  bool ok=(g<0)?(fO<7):(fO!=seamId);
  if(ok&&hi<best){best=hi;bn=nOut;}
 }
 return vec4(bn,best);
}
vec3 filmic(vec3 c){vec3 x=max(vec3(0.0),c);return (x*(2.51*x+0.03))/(x*(2.51*x+0.59)+0.14);}
float breathDistance(vec2 pt){vec2 d=pt-uD.zw;float ripple=sin(pt.x*0.31+sin(pt.y*0.23))*1.3+sin(pt.y*0.71-pt.x*0.47)*0.65;return length(d)+ripple;}
float breathAt(vec2 pt){return (1.0-smoothstep(20.0,37.0,breathDistance(pt)))*uD.y;}
vec4 effect(vec2 p){
 float t=uA.x;float keep=1.0-uB.x;bool assembled=uE.y>0.5;float seam=1.5/uE.z;
 vec2 pt=p-uC.zw*keep;
 vec3 camO=vec3((pt.x-175.0)/105.0,-(pt.y-278.0)/105.0,5.5);
 float cov=0.0;float bestT=10000.0;int bestK=-1;vec3 bN=vec3(0.0,0.0,1.0);vec3 bO=vec3(0.0);vec3 bD=vec3(0.0,0.0,-1.0);
 vec4 b0=vec4(1.0,0.0,0.0,0.0);vec4 b1=vec4(0.0,1.0,0.0,0.0);vec4 b2=vec4(0.0,0.0,1.0,0.0);float bEdge=100.0;float bCap=100.0;
 float fringe=0.0;bool bHit=false;float bLo=0.0;
 for(int k=0;k<24;k++){
  vec4 R0=xf[(k/2)*3];vec4 R1=xf[(k/2)*3+1];vec4 R2=xf[(k/2)*3+2];
  vec3 o=vec3(dot(R0.xyz,camO)+R0.w,dot(R1.xyz,camO)+R1.w,dot(R2.xyz,camO)+R2.w);
  vec3 d=-vec3(R0.z,R1.z,R2.z);
  vec3 ux=vec3(R0.x,R1.x,R2.x)/105.0;vec3 uy=-vec3(R0.y,R1.y,R2.y)/105.0;
  vec3 rel=o-grp[k/2].xyz;float pr=dot(rel,d);float rr=grp[k/2].w+0.03;
  if(pr*pr-(dot(rel,rel)-rr*rr)<0.0){continue;}
  int seamId=((k-(k/2)*2)==0)?8:7;
  float lo=-10000.0;float hi=10000.0;vec3 nIn=vec3(0.0,0.0,1.0);int fI=0;int fO=0;vec2 gLo=vec2(0.0);vec2 gHi=vec2(0.0);float slack=10000.0;
  {vec3 pn=vec3(0.0,0.0,1.0);float pw=0.650000;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=0;gLo=ga;}}else{if(a<hi){hi=a;fO=0;gHi=ga;}}}}{vec3 pn=ext[k*6+0].xyz;float pw=ext[k*6+0].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=1;gLo=ga;}}else{if(a<hi){hi=a;fO=1;gHi=ga;}}}}{vec3 pn=ext[k*6+1].xyz;float pw=ext[k*6+1].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=2;gLo=ga;}}else{if(a<hi){hi=a;fO=2;gHi=ga;}}}}{vec3 pn=ext[k*6+2].xyz;float pw=ext[k*6+2].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=3;gLo=ga;}}else{if(a<hi){hi=a;fO=3;gHi=ga;}}}}{vec3 pn=ext[k*6+3].xyz;float pw=ext[k*6+3].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=4;gLo=ga;}}else{if(a<hi){hi=a;fO=4;gHi=ga;}}}}{vec3 pn=ext[k*6+4].xyz;float pw=ext[k*6+4].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=5;gLo=ga;}}else{if(a<hi){hi=a;fO=5;gHi=ga;}}}}{vec3 pn=ext[k*6+5].xyz;float pw=ext[k*6+5].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=6;gLo=ga;}}else{if(a<hi){hi=a;fO=6;gHi=ga;}}}}{vec3 pn=rad[k].xyz;float pw=rad[k].w;float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);if(7==seamId||assembled){sl+=seam;}slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=7;gLo=ga;}}else{if(a<hi){hi=a;fO=7;gHi=ga;}}}}{vec3 pn=(-rad[k+1].xyz);float pw=(-rad[k+1].w);float den=dot(pn,d);float dist=pw-dot(pn,o);if(abs(den)<0.0001){float gs=length(vec2(dot(pn,ux),dot(pn,uy)));float sl=dist/max(gs,0.000001);if(8==seamId||assembled){sl+=seam;}slack=min(slack,sl);}else{float a=dist/den;vec2 ga=-vec2(dot(pn,ux),dot(pn,uy))/den;if(den<0.0){if(a>lo){lo=a;nIn=pn;fI=8;gLo=ga;}}else{if(a<hi){hi=a;fO=8;gHi=ga;}}}}
  float gap=hi-lo;float gl=length(gHi-gLo);
  float sd=min(gl>0.000001?gap/gl:(gap>=0.0?10000.0:-10000.0),slack);
  float ck=sat(sd*uE.z+0.5);
  if(hi<=0.0){ck=0.0;}
  // The sectors partition the heart, so their pixel coverages add up across every seam.
  cov+=ck;
  bool hit=gap>=0.0&&slack>=0.0&&lo>0.0;
  if((hit&&lo<bestT)||(!hit&&!bHit&&ck>fringe)){
   if(!hit){fringe=ck;}
   float edge=100.0;float cap=100.0;
   edge=100.0;cap=100.0;vec3 hp=o+d*lo;{vec3 pn=vec3(0.0,0.0,1.0);float pw=0.650000;if(0!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=ext[k*6+0].xyz;float pw=ext[k*6+0].w;if(1!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=ext[k*6+1].xyz;float pw=ext[k*6+1].w;if(2!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=ext[k*6+2].xyz;float pw=ext[k*6+2].w;if(3!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=ext[k*6+3].xyz;float pw=ext[k*6+3].w;if(4!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=ext[k*6+4].xyz;float pw=ext[k*6+4].w;if(5!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=ext[k*6+5].xyz;float pw=ext[k*6+5].w;if(6!=fI){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=rad[k].xyz;float pw=rad[k].w;if(7!=seamId){cap=min(cap,abs(pw-dot(pn,hp)));}if(7!=fI&&!assembled&&7!=seamId){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}{vec3 pn=(-rad[k+1].xyz);float pw=(-rad[k+1].w);if(8!=seamId){cap=min(cap,abs(pw-dot(pn,hp)));}if(8!=fI&&!assembled&&8!=seamId){float cl=length(cross(nIn,pn));if(cl>0.05){edge=min(edge,abs(pw-dot(pn,hp))/cl);}}}
   bestT=hit?lo:bestT;bLo=lo;bestK=k;bN=nIn;bO=o;bD=d;b0=R0;b1=R1;b2=R2;bEdge=edge;bCap=cap;
   if(hit){bHit=true;}
  }
 }
 cov=min(1.0,cov)*keep;
 if(bestK<0||cov<=0.0){return vec4(0.0);}
 vec3 n=bN;vec3 ray=bD;
 vec3 pos=bO+bD*bLo;
 vec3 nw=normalize(toWorld(n,b0,b1,b2));
 vec3 camD=vec3(0.0,0.0,-1.0);
 // Facet clearing: the laser reaches each plane in turn and its frost evaporates edges first.
 float planeNoise=fract(sin(dot(n,vec3(127.1,311.7,91.3)))*43758.5453);
 float arrival=2.42+fract(atan(n.y,n.x)/(2.0*PI)+0.5)*1.03+planeNoise*0.12;
 float age=phase(t,arrival,arrival+0.18);
 float evaporation=1.0-pow(1.0-age,3.0);
 float grain=fract(sin(dot(floor(pos.xy*180.0),vec2(127.1,311.7)))*43758.5453);
 float threshold=clamp(bEdge*12.0,0.0,0.68)+0.12+grain*0.12;
 float cleared=smoothstep(threshold-0.10,threshold+0.10,evaporation);
 if(age<=0.0){cleared=0.0;}
 if(age>=1.0||t>=3.8||(uB.w>0.5&&uA.y>0.001)){cleared=1.0;}
 float wet=t<2.4?breathAt(p):0.0;
 cleared=max(cleared,smoothstep(0.55,0.96,wet));
 float mark=fadePhase(t,2.1,2.4)*(1.0-cleared)*exp(-bEdge*230.0);
 float la=(t-arrival)/0.032;float laser=fadePhase(t,2.4,2.42)*exp(-la*la)*exp(-bEdge*190.0);
 float etch=mark*0.12*cov;
 bool cutting=t>2.40001||(uB.w>0.5&&uA.y>0.001)||uD.y>0.0001;
 if(!cutting||(t<2.4&&wet<=0.0001)){return vec4(vec3(0.65,0.69,0.77)*etch,etch);}
 // Clear optics: refract in, up to two internal paths, three wavelengths on the way out.
 int g=assembled?-1:(bestK/2);
 float ior=2.42;
 vec3 r=refract(ray,n,1.0/ior);vec3 q=pos+r*0.0008;vec3 colour=vec3(0.0);float energy=1.0;
 for(int bounce=0;bounce<2;bounce++){
  vec4 h=traceExit(q,r,g);
  if(h.w>9999.0){colour+=exitLight(q,r,b0,b1,b2)*energy;energy=0.0;break;}
  vec3 hit=q+r*h.w;vec3 outward=h.xyz;
  vec3 leave=refract(r,-outward,ior);
  if(dot(leave,leave)>0.001){
   float f0=pow((ior-1.0)/(ior+1.0),2.0);float fres=f0+(1.0-f0)*pow(1.0-abs(dot(r,outward)),5.0);
   vec3 rr=refract(r,-outward,2.40);vec3 bb=refract(r,-outward,2.46);
   vec3 light=exitLight(hit,leave,b0,b1,b2);
   if(dot(rr,rr)>0.001){light.r=exitLight(hit,rr,b0,b1,b2).r;}
   if(dot(bb,bb)>0.001){light.b=exitLight(hit,bb,b0,b1,b2).b;}
   colour+=light*energy*(1.0-fres);energy*=fres;
   break;
  }
  r=reflect(r,outward);q=hit+r*0.001;
 }
 vec3 body=mix(vec3(1.0),vec3(0.97,0.92,1.0),uB.z);
 vec3 clear=screenTx(pos,ray,n,2.42,b0,b1,b2)*body*0.96;
 vec3 tail=clear+environment(normalize(toWorld(r,b0,b1,b2)));
 vec3 through=(colour+tail*energy*0.78)*0.96*body;
 float fres=0.173+0.827*pow(1.0-abs(dot(nw,-camD)),5.0);
 vec3 wp=worldPoint(pos,b0,b1,b2);
 vec3 reflected=reflect(camD,nw);
 vec3 reflection=environment(normalize(reflected+wp*vec3(0.16,0.13,0.08)))+plaque(wp,reflected);
 float clearWeight=mix(0.52,0.72,pow(abs(dot(nw,-camD)),4.0));
 vec3 radiance=mix(mix(through,clear,clearWeight),reflection,fres);
 if(!assembled){
  // Exposed cut faces have thickness: seen-through, lit, with a prismatic rim along the cut.
  float rim=exp(-bCap*105.0);
  float cutFace=1.0-smoothstep(0.10,0.32,abs(n.z));
  vec3 thick=mix(vec3(0.68,0.52,0.65),vec3(1.05,0.93,1.12),sat(abs(nw.x)*0.65+abs(nw.y)*0.45));
  vec3 prism=vec3(1.0,0.86,1.13)+vec3(0.15*sin(bCap*280.0),0.08,0.15*cos(bCap*280.0));
  radiance=mix(radiance,clear*0.48+thick,cutFace*0.9);
  radiance+=rim*prism*0.48;
 }
 float edgeGlow=exp(-bEdge*420.0);
 radiance+=edgeGlow*(reflection+environment(normalize(nw+vec3(-0.1,0.4,0.2))))*0.16;
 float core=exp(-length(p-vec2(185.0,289.0))/62.0)*uE.x*0.12;
 radiance+=vec3(1.0,0.86,0.90)*core*cleared;
 vec2 cam=camO.xy;
 float pb=(cam.x+cam.y*0.18-uD.x)/0.055;radiance+=vec3(exp(-pb*pb)*uB.y*0.5);
 vec3 crystal=pow(filmic(radiance),vec3(1.0/2.2));
 if(t<2.4&&uD.y>0.0001){
  // Breath on frost: a damp veil softens and brightens the ice before it turns to clear glass.
  float reveal=smoothstep(0.55,0.96,wet);
  float floorFade=1.0-smoothstep(306.0,368.0,p.y);
  vec4 sk=vec4((texture(skin, sprUV(p, skin_rect, -0.5)) * dec(sprUV(p, skin_rect, -0.5))))*floorFade;
  vec3 background=pow(backdrop(p),vec3(1.0/2.2));
  vec3 frost=background*(1.0-sk.a)+sk.rgb;
  vec3 soft=(vec3((texture(skin, sprUV(p+vec2(2.5,0.0), skin_rect, -0.5)) * dec(sprUV(p+vec2(2.5,0.0), skin_rect, -0.5))).rgb)+vec3((texture(skin, sprUV(p-vec2(2.5,0.0), skin_rect, -0.5)) * dec(sprUV(p-vec2(2.5,0.0), skin_rect, -0.5))).rgb)+vec3((texture(skin, sprUV(p+vec2(0.0,2.5), skin_rect, -0.5)) * dec(sprUV(p+vec2(0.0,2.5), skin_rect, -0.5))).rgb)+vec3((texture(skin, sprUV(p-vec2(0.0,2.5), skin_rect, -0.5)) * dec(sprUV(p-vec2(0.0,2.5), skin_rect, -0.5))).rgb))*0.25*floorFade;
  vec3 softened=background*(1.0-sk.a)+soft;
  vec3 thin=mix(frost,max(frost,softened),0.65*wet);
  vec3 damp=mix(thin,max(thin,vec3(0.96,0.97,1.0)),0.36*sqrt(wet));
  vec3 luma=vec3(0.2126,0.7152,0.0722);
  float minimum=min(1.0,dot(frost,luma)+0.018);
  float lum=dot(crystal,luma);
  vec3 clearGlass=mix(crystal,vec3(1.0),sat((minimum-lum)/max(0.001,1.0-lum)));
  float rd=(breathDistance(p)-30.0)/2.2;float ring=exp(-rd*rd)*uD.y*0.045;
  vec3 wetColour=mix(damp,clearGlass,reveal)+vec3(0.90,0.95,1.0)*ring;
  float alpha=max(1.0-pow(1.0-wet,3.0),ring)*cov;
  return vec4(wetColour*alpha,alpha);
 }
 float alpha=t<3.9?cov*cleared:cov;
 vec3 outc=crystal*alpha;
 outc=outc*(1.0-etch)+vec3(0.65,0.69,0.77)*etch;
 float lz=laser*0.7*cov;
 outc+=vec3(lz*0.9,lz*0.84,lz*0.74);
 float flash=uE.w*cov;
 vec3 extra=clamp(vec3(1.0,0.88,0.93)*flash,0.0,1.0);
 float ea=max(extra.r,max(extra.g,extra.b));
 outc=outc*(1.0-ea)+extra;
 float lzA=min(1.0,lz);
 return vec4(outc,min(1.0,alpha+(etch+ea+lzA-etch*ea)*(1.0-alpha)));
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
