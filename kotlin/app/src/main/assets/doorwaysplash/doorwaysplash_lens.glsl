#version 300 es
precision highp float;
uniform vec2 uRes;
out vec4 outColor;

uniform sampler2D image;
uniform float uFlareP; uniform float uFlareS; uniform float uFlareX;

const float K=568./1024.; const vec2 OFF=vec2(-87.5,0.);
const vec4 DOOR=vec4(306.,130.,714.,1062.); const float F=1500.; const vec2 CAM=vec2(512.,640.);
const vec2 LC=vec2(196.5,426.);
uniform vec2 uMap; uniform float uPd; uniform float uXf; uniform float uO; uniform float uBreath; uniform float uT;
uniform float uGx; uniform float uGy; uniform float uGs; uniform float uStir; uniform float uLens; uniform float uDust;
vec4 imageSample(vec2 p){return texture(image,vec2(p.x/uRes.x,1.-p.y/uRes.y));}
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

vec3 tap(vec2 s){vec2 t=s-.5;vec2 fr=fract(t);vec2 b=floor(t)+.5;
 vec3 c00=vec3(imageSample(b).rgb);vec3 c10=vec3(imageSample(b+vec2(1.,0.)).rgb);
 vec3 c01=vec3(imageSample(b+vec2(0.,1.)).rgb);vec3 c11=vec3(imageSample(b+vec2(1.,1.)).rgb);
 return mix(mix(c00,c10,fr.x),mix(c01,c11,fr.x),fr.y);}
vec3 flare(vec2 fd,float sweep){float fy=fd.y/2.;return lin(vec3(1.,.6,.3))*uO*(exp(-fy*fy)*exp(-abs(fd.x)/(55.+120.*sweep))*(.28+.4*sweep)+exp(-dot(fd,fd)/60.)*.8);}
vec4 render(vec2 pos){
 vec2 p=design(pos);
 vec2 dv=(p-LC)/LC;float r2=dot(dv,dv);
 vec3 col;vec2 pb=p;
 if(uLens>.5){pb=LC+(p-LC)*(1.-.045*r2);vec2 fr=(p-LC)*.004*r2;
  col=vec3(tap(screenOf(pb+fr)).r,tap(screenOf(pb)).g,tap(screenOf(pb-fr)).b);}
 else{col=tap(pos);}
 col=lin(col);
 vec2 q=(pb-OFF)/K;
 // dust in front of her: few, large, soft bokeh
 if(uDust>.5)col+=dust(p,light(q),1.);
 // anamorphic flare: parked at the hot corner, sweeping across in the second beat (0.1 s crossfades, #65 answer 5)
 if(uFlareP>0.)col+=uFlareP*flare(p-(vec2(uXf,150.)*K+OFF),0.);
 if(uFlareS>0.)col+=uFlareS*flare(p-(vec2(-200.+1400.*uFlareX,520.)*K+OFF),1.);
 col*=1.-.55*smoothstep(.35,1.25,r2);
 return vec4(vec3(pow(clamp(col,0.,1.),vec3(1./2.2))),1.);}

void main(){outColor=render(vec2(gl_FragCoord.x,uRes.y-gl_FragCoord.y));}
