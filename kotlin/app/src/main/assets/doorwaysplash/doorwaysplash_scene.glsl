#version 300 es
precision highp float;
uniform vec2 uRes;
out vec4 outColor;

uniform sampler2D uP; uniform sampler2D uL; uniform sampler2D uG; uniform sampler2D uG2; uniform sampler2D uG3;
uniform float uTh; uniform float uGa; uniform float uRoll; uniform float uSwing;

const float K=568./1024.; const vec2 OFF=vec2(-87.5,0.);
const vec4 DOOR=vec4(306.,130.,714.,1062.); const float F=1500.; const vec2 CAM=vec2(512.,640.);
const vec2 LC=vec2(196.5,426.);
uniform vec2 uMap; uniform float uPd; uniform float uXf; uniform float uO; uniform float uBreath; uniform float uT;
uniform float uGx; uniform float uGy; uniform float uGs; uniform float uStir; uniform float uLens; uniform float uDust;
vec4 uPSample(vec2 p){return texture(uP,p*1./vec2(1024.,1536.));}
vec4 uLSample(vec2 p){return texture(uL,p*1./vec2(1024.,1536.));}
vec4 uGSample(vec2 p){return texture(uG,p*1./vec2(1024.,1536.));}
vec4 uG2Sample(vec2 p){return texture(uG2,p*4./vec2(1024.,1536.));}
vec4 uG3Sample(vec2 p){return texture(uG3,p*8./vec2(1024.,1536.));}
vec3 lin(vec3 c){return pow(max(c,vec3(0.)),vec3(2.2));}
float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
// device pixels (the passes draw with an identity matrix) <-> design pt
vec2 design(vec2 pos){vec2 l=pos/uPd;return vec2((l.x-uMap.x)/uMap.y+196.5,l.y/uMap.y);}
vec2 screenOf(vec2 d){return vec2((d.x-196.5)*uMap.y+uMap.x,d.y*uMap.y)*uPd;}
// the doorway's light: the visible gap between the leaf's free edge (uXf) and the right jamb, a floor wedge widening
// toward the viewer, and an ambient falloff; times the breath
float light(vec2 q){float xf=uXf;float o=uO;
 float inGap=smoothstep(xf-4.,xf+8.,q.x)*(1.-smoothstep(DOOR.z-4.,DOOR.z+6.,q.x))*smoothstep(DOOR.y-10.,DOOR.y+20.,q.y)*(1.-smoothstep(DOOR.w-6.,DOOR.w+6.,q.y));
 float fy=max(q.y-DOOR.w,0.);float l=xf-fy*.55*o;float r=DOOR.z+fy*.55;
 float floorL=step(DOOR.w-4.,q.y)*smoothstep(l-40.,l+40.,q.x)*(1.-smoothstep(r-50.,r+50.,q.x))*exp(-fy/900.)*smoothstep(0.,.2,o);
 float amb=.32*o*exp(-pow(length((q-vec2(510.,700.))/vec2(560.,760.)),2.));
 return clamp(inGap+floorL+amb,0.,1.)*uBreath;}
// the dust's swirl round her chest
vec2 stirred(vec2 p,out float near){vec2 gp=vec2(uGx,uGy-380.*uGs/.54)*K+OFF;vec2 rel=p-gp;near=exp(-dot(rel,rel)/(90.*90.))*uStir;
 return p+near*vec2(-rel.y,rel.x)*.35;}
vec3 dust(vec2 p,float L,float front){float near;vec2 pp=stirred(p,near);float cell=front>.5?26.:9.;
 vec2 g=floor(pp/cell);float h=hash(g+(front>.5?17.:0.));vec2 cp=(g+.5+.4*(vec2(hash(g+3.),hash(g+7.))-.5))*cell;
 cp.y-=mod(uT*(front>.5?26./6.:4.5)+h*cell,cell)-cell*.5;cp.x+=sin(uT*6.2831853/6.+h*20.)*2.;
 float dd=length(pp-cp);float tw=.5+.5*sin(uT*2.*3.1416/3.+h*40.);
 if(front>.5)return lin(vec3(1.,.78,.5))*step(.9,h)*exp(-dd*dd/9.)*L*tw*.55;
 return lin(vec3(1.,.8,.55))*step(.86-.06*near,h)*exp(-dd*dd/.7)*L*tw*(1.4+near*2.);}

vec3 plate(vec2 q){return lin(uPSample(q).rgb);}
// the door leaf, hinged on the left jamb, swung inward by uTh: (u, v, depth), or u<0 where the pixel misses it
vec3 leafUV(vec2 q){float W=DOOR.z-DOOR.x;float H=DOOR.w-DOOR.y;float c=cos(uTh);float s=sin(uTh);
 float u=((q.x-CAM.x)-(DOOR.x-CAM.x))/(W*(c-(q.x-CAM.x)*s/F));float Z=u*W*s;
 float v=((q.y-CAM.y)*(F+Z)/F-(DOOR.y-CAM.y))/H;
 float ue=1.+.045*s;if(u<0.||u>ue||v<0.||v>1.)return vec3(-1.);return vec3(u,v,Z);}
vec2 rot(vec2 v,float a){float c=cos(a);float s=sin(a);return vec2(c*v.x-s*v.y,s*v.x+c*v.y);}
// her texture coordinate: feet at (uGx, uGy), scale uGs, the walking roll about her feet; the suitcase (x < 400,
// y > 780 in her image) swings about the hand at (307, 790)
vec2 girlUV(vec2 q){vec2 g=vec2(447.,1460.)+rot(q-vec2(uGx,uGy),-uRoll)/uGs;
 float sw=step(g.x,400.)*smoothstep(770.,800.,g.y);return mix(g,vec2(307.,790.)+rot(g-vec2(307.,790.),-uSwing),sw);}
bool outside(vec2 g){return g.x<0.||g.x>1024.||g.y<0.||g.y>1536.;}
vec4 raw0(vec2 g){return outside(g)?vec4(0.):uGSample(g);}
vec4 raw2(vec2 g){return outside(g)?vec4(0.):uG2Sample(g*.25);}
vec4 raw3(vec2 g){return outside(g)?vec4(0.):uG3Sample(g*.125);}
vec3 unpre(vec4 c){return vec3(c.rgb)/max(float(c.a),.0001);}
// her colour (linear) and eroded alpha: no keyed halo in the hair, green clamped
vec4 girlOf(vec4 c){float a=smoothstep(.35,.85,float(c.a));vec3 col=unpre(c);col.g=min(col.g,max(col.r,col.b)*1.02);return vec4(lin(col),a*uGa);}
vec4 render(vec2 pos){
 vec2 pb=design(pos);
 // the screen point p the lens maps to pb, for the back dust
 vec2 p=pb;
 if(uLens>.5){for(int i=0;i<4;i++){vec2 dv=(p-LC)/LC;p=LC+(pb-LC)/(1.-.045*dot(dv,dv));}}
 vec2 q=(pb-OFF)/K;
 vec3 lit=plate(q);vec3 dark=lit*.02+lin(vec3(.022,.026,.045));
 float L=light(q);vec3 col=mix(dark,lit,L);
 // dust behind her (most motes): before her layer
 if(uDust>.5)col+=dust(p,L,0.);
 // contact shadow and a soft reflection where her feet meet the floor
 if(uGa>0.&&uGy>DOOR.w){vec2 fq=(q-vec2(uGx,uGy))/vec2(150.*uGs/.54,14.*uGs/.54);col*=1.-.55*uGa*exp(-dot(fq,fq));
  if(q.y>uGy){vec2 mq=vec2(q.x,2.*uGy-q.y);vec4 rc=raw2(girlUV(mq));col+=lin(unpre(rc))*lin(vec3(1.,.7,.45))*.12*smoothstep(.3,.9,float(rc.a))*uGa*exp(-(q.y-uGy)/(120.*uGs));}}
 // her long shadow, cast by the door light toward the viewer
 if(q.y>uGy-6.&&uGa>0.){float h=(q.y-uGy)/.95;vec2 b=vec2(uGx+(q.x-uGx)/(1.+h*.0009),uGy-h);float sa=girlOf(raw0(girlUV(b))).a;
  col*=1.-.72*sa*smoothstep(0.,40.,h)*clamp(L*2.,0.,1.)*exp(-h/1400.);}
 // the door leaf in perspective, its free edge catching the light
 vec3 lf=leafUV(q);
 vec2 gq=girlUV(q);vec4 g0=raw0(gq);vec4 gl4=girlOf(g0);float inside=step(uGy,DOOR.w+2.);
 float inOpen=step(DOOR.x,q.x)*step(q.x,DOOR.z)*step(DOOR.y,q.y)*step(q.y,DOOR.w);
 if((lf.x<0.||inside<.5)&&gl4.a>0.){  // her layer goes behind the leaf only while she is inside
  float vis=inside>.5?inOpen:1.;float Lg=clamp(light(vec2(uGx,uGy-300.)),0.,1.);
  float near=clamp((uGy-1000.)/290.,0.,1.);                              // lifts slightly as she nears the camera
  vec3 gc=gl4.rgb*lin(vec3(1.,.72,.52))*(.16+.26*near)*Lg;           // her front falls dark and warm
  float a0=float(g0.a);float rim=clamp((a0-float(raw3(gq).a))*2.6,0.,1.)*a0;
  gc+=lin(vec3(1.,.5,.16))*rim*1.8*Lg*uBreath;                          // strong orange rim
  col=mix(col,gc,gl4.a*vis);}
 if(lf.x>=0.&&(inside>.5||gl4.a<.5)){vec2 lt=vec2(202.,78.)+vec2(min(lf.x,1.),lf.y)*vec2(618.,1380.);
  vec3 wood=lin(unpre(uLSample(lt)))*(.10+.22*cos(uTh));
  if(lf.x>1.){wood=lin(vec3(.55,.30,.14))*(.25+.9*uBreath)+lin(vec3(1.,.55,.2))*.35;}  // the leaf's edge face, lit by the room
  wood+=lin(vec3(1.,.5,.18))*.9*smoothstep(.93,1.,lf.x)*sin(uTh)*uBreath;          // the free edge catches the light
  wood+=lin(vec3(1.,.45,.15))*.18*lf.x*sin(uTh)*uBreath;
  col=wood;}
 // god rays toward the doorway's heart
 vec2 src=vec2(560.,560.);vec3 rays=vec3(0.);
 for(int i=0;i<24;i++){float f=float(i)/24.;vec2 s=mix(q,src,f*.55);float ls=light(s);float lu=dot(plate(s),vec3(.3,.59,.11));rays+=lin(vec3(1.,.55,.2))*ls*smoothstep(.3,.9,lu);}
 col+=rays/24.*.5;
 return vec4(vec3(pow(clamp(col,0.,1.),vec3(1./2.2))),1.);}

void main(){outColor=render(vec2(gl_FragCoord.x,uRes.y-gl_FragCoord.y));}
