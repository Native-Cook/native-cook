#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 resolution;
uniform vec2 stage;
uniform vec3 creature;
uniform float position;
uniform float time;
uniform float reduced;
uniform float influence;
uniform float flare;
uniform float flareElement;
// The incoming specimen's hop height (points) and the landed one's contact squash.
uniform vec2 lift;

float seamLine(float y,float f,float phase) {
  float bow=sin(3.14159265*f);
  return 1.08-1.16*f+bow*(.040*sin(y*5.5+phase)+.018*sin(y*14.0-phase*2.0+1.3));
}
float bell(vec2 p) { return exp(-dot(p,p)); }
// exp(-x²) without pow(): pow() of a negative base is undefined on the GPU (black specks).
float gauss(float x) { return exp(-x*x); }
float grain(float n) { return fract(sin(n*127.1+311.7)*43758.5453); }
vec3 fireHabitat(vec2 uv,vec2 scene,float phase,float current,float boost) {
  float halo=bell((uv-vec2(.50,.34))/vec2(.61,.38));
  vec3 color=mix(vec3(.075,.041,.033),vec3(.31,.135,.060),halo*(1.0+boost*.55));
  // The hot column narrows as it rises and curls with a single upward current.
  float rise=clamp(1.0-scene.y,0.0,1.0);
  float bend=.025*sin(scene.y*11.0+phase*2.0)+.015*sin(scene.y*23.0+phase)+current*rise*.13;
  float column=(scene.x-.50-bend)/(.12+.13*scene.y+boost*.05);
  float plume=exp(-column*column);
  float convection=.5+.5*sin(scene.y*22.0+phase*2.0+sin(scene.x*13.0+phase));
  float extent=smoothstep(.02,.20,scene.y)*(1.0-smoothstep(.87,1.05,scene.y));
  color+=vec3(.092,.033,.006)*plume*extent*(.35+.65*convection)*(1.0-rise*.40)*(1.0+boost*2.2);
  return color;
}
vec3 waterHabitat(vec2 uv,vec2 scene,float phase,float current,float boost) {
  float halo=bell((uv-vec2(.50,.35))/vec2(.65,.38));
  vec3 color=mix(vec3(.018,.067,.105),vec3(.051,.235,.29),halo*(1.0+boost*.35));
  // Interference drifts like refracted surface light, confined to the floor plane.
  vec2 p=(scene-vec2(current*.10*scene.y,0.0))*vec2(8.0,6.0);
  float a=sin(p.x*1.7+sin(p.y*1.4+phase)+phase);
  float b=sin(p.y*1.8+sin(p.x*1.1-phase*2.0)-phase);
  float c=sin((p.x-p.y)*1.2+phase*2.0);
  float caustic=pow(clamp(1.0-abs(a+b+c)*.62,0.0,1.0),8.0);
  float ground=smoothstep(.55,.78,scene.y)*(1.0-smoothstep(.96,1.18,scene.y));
  color+=vec3(.13,.30,.32)*caustic*ground*.26*(1.0+boost*2.5);
  float radius=length((scene-vec2(.5-current*.10,.88))*vec2(1.0-abs(current)*.18,3.8));
  float ripple=pow(max(.5+.5*sin(radius*52.0-phase*2.0-boost*9.0),0.0),22.0);
  color+=vec3(.07,.18,.19)*ripple*ground*exp(-radius*2.4)*.24*(1.0+boost*3.0);
  return color;
}
vec3 grassHabitat(vec2 uv,vec2 scene,float phase,float current,float boost) {
  float halo=bell((uv-vec2(.50,.34))/vec2(.64,.39));
  vec3 color=mix(vec3(.028,.080,.053),vec3(.13,.255,.115),halo*(1.0+boost*.45));
  // Broad, soft canopy dapples: no opaque leaves, spots or straight light shafts.
  float wind=.035*sin(phase)+.016*sin(phase*2.0+scene.y*4.0)+current*.10*(.2+scene.y);
  vec2 canopy=vec2(scene.x-wind,scene.y);
  float patches=.5+.5*sin(canopy.x*9.0+sin(canopy.y*6.0+phase)*.65);
  patches*=.5+.5*cos(canopy.y*8.0-canopy.x*4.0+.22*sin(phase));
  float dapple=pow(max(patches,0.0),2.6);
  float canopyArea=(1.0-smoothstep(.72,1.06,scene.y))*smoothstep(-.35,.10,scene.y);
  color+=vec3(.16,.18,.065)*dapple*canopyArea*.46*(1.0+boost*1.6);
  return color;
}
vec3 habitat(float index,vec2 uv,vec2 scene,float phase,float current) {
  float boost=flare*(1.0-step(.5,abs(index-flareElement)));
  if(index<.5) return fireHabitat(uv,scene,phase,current,boost);
  if(index<1.5) return waterHabitat(uv,scene,phase,current,boost);
  return grassHabitat(uv,scene,phase,current,boost);
}
// Contact shadow of a specimen standing at cx with scale s (exchangePose in HabitatMotion).
float shadowAt(vec2 xy,float cx,float s,float spread) {
  float cy=stage.x+creature.z+creature.x*(.5+.472*s);
  float rx=creature.x*s*spread;
  vec2 q=(xy-vec2(cx,cy))/vec2(rx,rx*.12+.001);
  vec2 wide=q*vec2(.62,.42);
  return exp(-dot(q,q)*2.6)*.62+exp(-dot(wide,wide)*2.0)*.22;
}
float spreadOf(float index) { return index<.5 ? .30 : (index<1.5 ? .36 : .31); }
vec4 effect(vec2 xy) {
  vec2 uv=xy/resolution;
  vec2 scene=vec2(uv.x,(xy.y-stage.x)/stage.y);
  float p=mod(position+300.0,3.0);
  float a=floor(p);
  float f=p-a;
  float b=mod(a+1.0,3.0);
  float phase=6.28318530718*fract(time)*(1.0-reduced);
  float current=clamp(influence,-1.0,1.0)*(1.0-reduced);
  float k=sin(3.14159265*f)*(1.0-reduced);
  float seam=reduced>.5 ? (f<.5 ? 2.0 : -1.0) : seamLine(uv.y,f,phase);
  // A meadow grows into frame as a scalloped hedge rather than a clean wipe.
  if(b>1.5) seam-=.011*abs(sin(uv.y*46.0+phase))*k;
  float edge=(uv.x-seam)*resolution.x;
  float side=smoothstep(-1.0,1.0,edge);
  vec3 color=vec3(0.0);
  if(side<.999) {
    vec2 bend=vec2(0.0);
    // Entering water lenses the old habitat just ahead of its crest.
    if(b>.5&&b<1.5) bend=vec2(-.014*gauss(max(-edge,0.0)/28.0)*k,0.0);
    color+=habitat(a,uv+bend,scene+bend,phase,current)*(1.0-side);
  }
  if(side>.001) color+=habitat(b,uv,scene,phase,current)*side;
  if(k>.001) {
    float behind=max(-edge,0.0);
    float ahead=max(edge,0.0);
    if(b<.5) {
      // Fire: the old world chars just behind a flickering ember rim.
      color*=1.0-.55*k*exp(-behind/20.0)*(1.0-side);
      float flicker=.75+.25*sin(uv.y*61.0+phase*6.0)*sin(uv.y*23.0-phase*4.0);
      color+=vec3(1.0,.42,.11)*gauss(edge/4.5)*flicker*.95*k;
      color+=vec3(.55,.18,.04)*exp(-ahead/34.0)*side*.30*k;
      float row=floor(xy.y/5.0);
      float spark=step(.93,grain(row+floor(phase*3.0)*13.0));
      color+=vec3(1.0,.62,.25)*spark*gauss((edge+7.0+grain(row)*16.0)/2.5)*k;
    } else if(b<1.5) {
      // Water: a foam crest with a moving glint, and refracted light just ahead.
      float foam=gauss(edge/2.2)*(.55+.45*sin(uv.y*92.0+phase*5.0));
      color+=vec3(.70,.93,.98)*foam*.85*k;
      color+=vec3(.10,.32,.36)*exp(-ahead/30.0)*side*.45*k;
    } else {
      // Grass: a sunlit hedge edge with soft shade on the side it covers.
      color*=1.0-.30*k*exp(-behind/26.0)*(1.0-side);
      color+=vec3(.55,.80,.30)*gauss(edge/2.6)*.32*k+vec3(.20,.32,.10)*exp(-ahead/14.0)*side*.25*k;
    }
  }
  // Each shadow belongs to its world: it is wiped by the same front as the specimen standing in it.
  float motion=1.0-reduced;
  float u=1.0-f;
  // The shadow stays on the floor: it shrinks and pales while its specimen is in the air, and
  // spreads as it lands.
  float air=clamp(lift.x/creature.x,0.0,1.0);
  float shade=shadowAt(xy,resolution.x*.5-creature.y*.5*f*f*motion,1.0-.05*f*motion,spreadOf(a)*(1.0+.12*lift.y))*(1.0-side);
  if(side>.001) shade+=shadowAt(xy,resolution.x*.5+creature.y*u*u*motion,1.0+.05*u*u*motion,spreadOf(b)*(1.0-air*1.1))*side*(1.0-air*1.6);
  color*=1.0-min(shade,.85);
  float reading=smoothstep(.49,.76,uv.y);
  color=mix(color,color*.23+vec3(.005,.011,.010),reading*.92);
  color*=1.0-.16*(uv.x-.5)*(uv.x-.5)*4.0;
  return vec4(color,1.0);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
