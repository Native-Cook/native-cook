#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 P[7];
#define resolution (P[0].xy)
#define secs (P[0].z)
#define element (P[0].w)
#define layer (P[1].x)
#define floorY (P[1].y)
#define unit (P[1].z)
#define fadeTop (P[1].w)
#define anchorA (P[2].xy)
#define anchorB (P[2].zw)
#define aimA (P[3].xy)
#define aimB (P[3].zw)
#define emitA (P[4].xy)
#define emitB (P[4].zw)
#define screen (P[5].xy)
#define front (P[5].z)
#define phase (P[5].w)
#define role (P[6].x)
#define incoming (P[6].y)
#define particles (P[6].z)
// Effects soften out towards the top of the screen instead of meeting a hard edge.
// 1 when this layer draws the move's particles too; 0 while the WebGPU particle world does.
uniform vec4 leaf[12];
uniform vec4 leafState[12];

float seamLine(float y,float f,float ph) {
  float bow=sin(3.14159265*f);
  return 1.08-1.16*f+bow*(.040*sin(y*5.5+ph)+.018*sin(y*14.0-ph*2.0+1.3));
}
float hash(float n) { return fract(sin(n*127.1+311.7)*43758.5453); }
float noise(vec2 p) {
  vec2 i=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
  float n=i.x+i.y*57.0;
  return mix(mix(hash(n),hash(n+1.0),f.x),mix(hash(n+57.0),hash(n+58.0),f.x),f.y);
}
float fbm(vec2 p) { float v=0.0; float w=.5; for(int i=0;i<4;i++){ v+=w*noise(p); p=p*2.03+17.0; w*=.5; } return v; }
float window(float x,float a,float b,float c,float d) { return smoothstep(a,b,x)*(1.0-smoothstep(c,d,x)); }
float dot2(vec2 v) { return dot(v,v); }
float gauss(float x) { return exp(-x*x); }
const float MOVE=1.800;
const float GRAVITY=1500.0;
// The live flame's height (CREATURE_LIFE's liveFlame): the drawn flame's at rest, a plume at the peak.
float flameHeight(float t) { return unit*74.0*(1.0+1.25*window(t,.10,.28,.60,.96)); }
// The flame itself is drawn by CREATURE_LIFE, in the art's own space; this layer adds what leaves it.
vec4 fire(vec2 xy,float t) {
  vec3 light=vec3(0.0); float alpha=0.0;
  // Embers leave the plume's tip where it was when they left, rise on its buoyancy and burn out.
  for(int i=0;i<26;i++) {
    if(particles<.5) break;
    float id=float(i);
    float te=.12+.52*hash(id+1.0);
    float age=secs-te*MOVE;
    if(age<=0.0||age>.75) continue;
    vec2 tip=emitA+vec2(0.0,-flameHeight(te)*1.02);
    vec2 velocity=vec2((hash(id+3.0)-.62)*95.0,-(110.0+150.0*hash(id+5.0)))*unit;
    vec2 pos=tip+velocity*age+vec2(sin(age*9.0+id)*7.0,-age*age*60.0)*unit;
    float radius=(1.1+1.5*hash(id+7.0))*unit;
    float d2=dot2(xy-pos);
    if(d2>radius*radius*36.0) continue;
    float life=1.0-age/.75;
    float glow=exp(-d2/(radius*radius))*life+exp(-d2/(radius*radius*9.0))*.25*life;
    light+=vec3(1.0,.58+.3*life,.18)*glow;
    alpha+=glow*.8;
  }
  return vec4(light,clamp(alpha,0.0,1.0));
}
vec4 water(vec2 xy,float t) {
  vec3 light=vec3(0.0); float alpha=0.0;
  float speed=640.0*unit;
  float g=GRAVITY*unit;
  for(int c=0;c<2;c++) {
    vec2 origin=c==0?anchorA:anchorB;
    vec2 born=c==0?emitA:emitB;
    vec2 aim=normalize(c==0?aimA:aimB);
    // Spray at the muzzle while it fires: a short cone along the jet, not a disc.
    float muzzle=window(t,.13,.20,.58,.74);
    vec2 mq=xy-origin;
    float along=dot(mq,aim);
    float across=dot(mq,vec2(-aim.y,aim.x));
    float spread=(5.0+.45*max(along,0.0))*unit;
    float puff=gauss(across/spread)*gauss((along-12.0*unit)/(16.0*unit))*smoothstep(-2.0*unit,4.0*unit,along)*muzzle*.55;
    light+=vec3(.80,.96,1.0)*puff; alpha+=puff*.6;
    // A continuous stream: each segment joins two parcels of water fired 36 ms apart, each on its
    // own ballistic path, so the jet bends under the same gravity as the drops it sheds.
    float wobble=sin(t*40.0+float(c)*2.0)*.015;
    vec2 dir=vec2(aim.x*cos(wobble)-aim.y*sin(wobble),aim.x*sin(wobble)+aim.y*cos(wobble));
    // Union of segments (min distance), so joints never double up into beads.
    vec2 previous=origin;
    bool hasPrevious=false;
    float nearest=1e4; float nearestAge=0.0;
    for(int k=0;k<16;k++) {
      float age=float(k)*.036;
      float emitted=t-age/MOVE;
      if(emitted<.15||emitted>.60) { hasPrevious=false; continue; }
      vec2 pos=origin+dir*speed*age+vec2(0.0,.5*g*age*age);
      if(hasPrevious) {
        // Age is interpolated along the segment, so width and ripples run continuously.
        vec2 pa=xy-previous; vec2 ba=pos-previous;
        float h=clamp(dot(pa,ba)/max(dot(ba,ba),.0001),0.0,1.0);
        float gap=length(pa-ba*h);
        if(gap<nearest) { nearest=gap; nearestAge=age-.036+h*.036; }
      }
      previous=pos; hasPrevious=true;
    }
    if(nearest<80.0*unit) {
      // The jet thickens and frays as it travels; its edge ripples with the flow.
      float radius=(10.0+nearestAge*34.0)*unit*(1.0+.05*sin(nearestAge*55.0-t*48.0)+.03*sin(nearestAge*140.0-t*90.0));
      float breakup=1.0-smoothstep(.30,.56,nearestAge);
      float body=(1.0-smoothstep(radius*.55,radius,nearest))*breakup;
      float coreLine=(1.0-smoothstep(0.0,radius*.22,nearest))*breakup;
      float rim=gauss((nearest-radius*.72)/(radius*.18+.3))*breakup;
      // Shaded like a cylinder of water: deep at the edges, a bright specular streak above the axis.
      float across=clamp(nearest/radius,0.0,1.0);
      vec3 water=mix(vec3(.70,.92,1.0),vec3(.22,.52,.74),across*across);
      light+=water*body*.85+vec3(1.0)*coreLine*.45+vec3(.85,.97,1.0)*rim*.18;
      alpha+=body*.82+coreLine*.12;
    }
    // Spray: drops torn off the jet's surface close to the muzzle keep a little of its speed, fall
    // under gravity, land on the floor at their own depth and splash there (a ring on the floor).
    for(int i=0;i<24;i++) {
      if(particles<.5) break;
      float id=float(i)+float(c)*40.0;
      float te=(.15+.40*hash(id))*MOVE;
      float shed=.012+.09*hash(id+1.0);
      float age=secs-te-shed;
      if(age<=0.0||age>2.2) continue;
      float spread=(hash(id+2.0)-.5)*1.2;
      float keep=.06+.34*hash(id+3.0);
      vec2 at=born+dir*speed*shed+vec2(0.0,.5*g*shed*shed);
      vec2 jet=dir*speed+vec2(0.0,g*shed);
      vec2 v=vec2(jet.x*cos(spread)-jet.y*sin(spread),jet.x*sin(spread)+jet.y*cos(spread))*keep;
      float ground=floorY+(3.0+12.0*hash(id+4.0))*unit-at.y;
      float land=(-v.y+sqrt(max(v.y*v.y+2.0*g*ground,0.0)))/g;
      float radius=(1.8+2.4*hash(id+6.0))*unit;
      if(age<land) {
        vec2 pos=at+v*age+vec2(0.0,.5*g*age*age);
        float d2=dot2(xy-pos);
        if(d2>radius*radius*9.0) continue;
        float drop=(1.0-smoothstep(radius*.5,radius,sqrt(d2)))*smoothstep(0.0,.04,age);
        float sheen=exp(-dot2(xy-pos+vec2(radius*.35))/(radius*radius*.25))*drop;
        light+=vec3(.6,.88,.98)*drop*.8+vec3(1.0)*sheen*.6;
        alpha+=drop*.75+sheen*.3;
      } else {
        float s=(age-land)/.34;
        if(s>=1.0) continue;
        vec2 p=at+v*land+vec2(0.0,.5*g*land*land);
        float reach=radius*(1.6+4.0*s);
        vec2 rq=(xy-p)/vec2(reach,reach*.3);
        float r=length(rq);
        if(r>2.0) continue;
        float ring=gauss((r-1.0)/.25)*(1.0-s)*(1.0-s);
        float flash=gauss(r/.5)*(1.0-smoothstep(0.0,.3,s));
        light+=vec3(.75,.95,1.0)*(ring*.75+flash*.5);
        alpha+=ring*.6+flash*.4;
      }
    }
  }
  return vec4(light,clamp(alpha,0.0,1.0));
}
// The leaves come from the bulb's physics (HabitatParticles.leafUniforms): position and attitude,
// then opacity, size, how settled on the floor, and which layer it falls in.
vec4 leaves(vec2 xy,float wanted) {
  vec3 light=vec3(0.0); float alpha=0.0;
  for(int i=0;i<12;i++) {
    vec4 l=leaf[i];
    vec4 s=leafState[i];
    if(s.x<=.002||abs(s.w-wanted)>.5) continue;
    vec2 d=xy-l.xy;
    float reach=unit*22.0*s.y;
    if(abs(d.x)>reach||abs(d.y)>reach) continue;
    // A contact shadow grows under a leaf as it settles on the floor.
    vec2 sq=(d-vec2(0.0,2.0*unit))/(unit*s.y*vec2(16.0,3.0));
    float shadow=exp(-dot(sq,sq)*1.6)*.38*s.z*s.x;
    light*=1.0-shadow; alpha=alpha*(1.0-shadow)+shadow;
    float cs=cos(l.z); float sn=sin(l.z);
    vec2 local=vec2(d.x*cs+d.y*sn,-d.x*sn+d.y*cs)/(unit*s.y);
    // Rolling on its long axis foreshortens the leaf and turns its paler underside to the view.
    float face=cos(l.w);
    float width=max(abs(face),.12);
    float along=local.x/17.0;
    float halfWidth=6.6*width*max(0.0,1.0-along*along)*(1.0+.16*along);
    float body=(1.0-smoothstep(halfWidth-.7,halfWidth+.3,abs(local.y)))*step(abs(along),1.0);
    if(body<=0.0) continue;
    float vein=(1.0-smoothstep(.1,.5,abs(local.y)/max(width,.35)))*step(abs(along),.9);
    vec3 top=mix(vec3(.22,.50,.16),vec3(.52,.80,.30),clamp(.5+local.y/(halfWidth+.01)*.45,0.0,1.0));
    vec3 under=mix(vec3(.50,.68,.30),vec3(.70,.84,.44),clamp(.5-local.y/(halfWidth+.01)*.45,0.0,1.0));
    vec3 green=mix(under,top,step(0.0,face))*(.62+.38*abs(face))+vec3(.10,.14,.05)*vein;
    // Leaves behind the creature sit deeper in the habitat's shade.
    if(wanted<.5) green*=.74;
    float a=body*s.x;
    light=light*(1.0-a)+green*a;
    alpha=alpha*(1.0-a)+a;
  }
  return vec4(light,alpha);
}
vec4 grass(vec2 xy,float t) {
  vec3 light=vec3(0.0); float alpha=0.0;
  // The bulb's own glow is light on the body (CREATURE_LIFE's glowAt), never a haze over it.
  // Solar Beam: the bulb gathers sunlight, then fires one golden column straight up.
  float beam=window(t,.30,.36,.56,.74);
  if(beam>0.0) {
    vec2 q=xy-anchorA;
    float up=-q.y;
    float flick=1.0+.10*sin(t*160.0)+.06*sin(t*97.0+q.y*.08);
    float w=unit*(11.0+8.0*beam)*flick*(1.0+max(up,0.0)/(320.0*unit));
    float side=gauss(q.x/w);
    float coreW=gauss(q.x/(w*.32));
    float along=smoothstep(-6.0*unit,4.0*unit,up);
    float swirl=.5+.5*sin(up*.08/unit-t*60.0+q.x*.3/unit);
    float halo=gauss(q.x/(w*2.6));
    light+=(vec3(1.0,.90,.50)*side*.75+vec3(1.0,1.0,.92)*coreW*.9+vec3(.75,1.0,.45)*side*swirl*.25+vec3(.9,1.0,.5)*halo*.22)*along*beam;
    alpha+=(side*.65+coreW*.3+halo*.18)*along*beam;
  }
  // The charge before it fires: light pulled into the bulb tip.
  float charge=window(t,.12,.30,.30,.38);
  if(charge>0.0) {
    for(int i=0;i<10;i++) {
      float id=float(i);
      float a=id*.628+t*9.0;
      float r=(70.0*unit)*(1.0-smoothstep(.12,.34,t))+6.0*unit;
      vec2 p=anchorA+vec2(cos(a),sin(a)*.6)*r;
      float d2=dot2(xy-p);
      float s=exp(-d2/(unit*unit*6.0))*charge;
      light+=vec3(1.0,.95,.6)*s; alpha+=s*.8;
    }
  }
  // Pollen: light motes thrown out with the beam, slowed by the air, drifting on the breeze.
  for(int i=0;i<40;i++) {
    if(particles<.5) break;
    float id=float(i);
    float te=.36+.30*hash(id+11.0);
    float age=secs-te*MOVE;
    if(age<=0.0||age>1.45) continue;
    float angle=-1.5708+(hash(id+12.0)-.5)*2.5;
    float speed=(120.0+220.0*hash(id+13.0))*unit;
    float travel=speed*(1.0-exp(-age*2.6))/2.6;
    vec2 pos=emitA+vec2(cos(angle),sin(angle))*travel+vec2(age*26.0+sin(age*5.0+id)*5.0,age*age*10.0)*unit;
    float radius=(1.3+1.8*hash(id+14.0))*unit;
    float d2=dot2(xy-pos);
    if(d2>radius*radius*30.0) continue;
    float life=smoothstep(0.0,.08,age)*(1.0-smoothstep(1.05,1.45,age));
    float twinkle=.7+.3*sin(age*18.0+id*2.3);
    float mote=(exp(-d2/(radius*radius))+exp(-d2/(radius*radius*7.0))*.25)*life*twinkle;
    light+=vec3(1.0,.95,.62)*mote; alpha+=mote*.8;
  }
  vec4 sum=vec4(light,clamp(alpha,0.0,1.0));
  vec4 ahead=leaves(xy,1.0);
  return ahead+sum*(1.0-ahead.a);
}
vec4 effect(vec2 xy) {
  if(secs<=0.0||secs>=3.90||role<-.5) return vec4(0.0);
  if(layer<.5&&element<1.5) return vec4(0.0);
  // Only on the performer's side of a habitat front (the same seam that wipes the specimen).
  float y=xy.y/screen.y;
  float k=sin(3.14159265*front);
  float seam=seamLine(y,front,phase);
  if(incoming>1.5) seam-=.011*abs(sin(y*46.0+phase))*k;
  float side=smoothstep(-1.0,1.0,xy.x-seam*screen.x);
  float keep=role>.5 ? side : 1.0-side;
  if(keep<.001) return vec4(0.0);
  float t=secs/MOVE;
  vec4 c=layer<.5 ? leaves(xy,0.0) : element<.5 ? fire(xy,t) : element<1.5 ? water(xy,t) : grass(xy,t);
  return c*keep*smoothstep(fadeTop*.35,fadeTop+40.0*unit,xy.y)*(1.0-smoothstep(3.40,3.90,secs));
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
