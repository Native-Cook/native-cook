#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 resolution;
uniform vec2 source;
uniform float clock;
uniform float until;
uniform float unit;
uniform vec3 color;
uniform float reduced;
float sdHeart(vec2 p) {
  p.x=abs(p.x);
  if(p.y+p.x>1.0) return length(p-vec2(.25,.75))-.35355339;
  vec2 m=p-.5*max(p.x+p.y,0.0);
  return sqrt(min(dot(p-vec2(0.0,1.0),p-vec2(0.0,1.0)),dot(m,m)))*sign(p.x-p.y);
}
float grain(float n) { return fract(sin(n*91.7+17.3)*43758.5453); }
vec4 effect(vec2 xy) {
  vec3 rgb=vec3(0.0);
  float alpha=0.0;
  for(int i=0;i<14;i++) {
    float slot=float(i);
    float born=floor((clock-slot*.18)/2.52)*2.52+slot*.18;
    float age=clock-born;
    if(born<0.0||born>until||age<0.0||age>1.3) continue;
    float u=age/1.3;
    float rise=(1.0-(1.0-u)*(1.0-u))*(1.0-reduced);
    float sx=(grain(slot)-.5)*80.0*unit+sin(age*5.0+slot)*8.0*unit*(1.0-reduced);
    vec2 c=source+vec2(sx,-rise*95.0*unit-10.0*unit);
    float pop=.6+.4*smoothstep(0.0,.16,age);
    float size=(9.0+grain(slot+3.0)*6.0)*unit*pop;
    vec2 q=(xy-c)/size;
    q.y=-q.y+.55;
    float d=sdHeart(q)*size;
    float fade=smoothstep(0.0,.12,u)*(1.0-smoothstep(.62,1.0,u));
    float fill=(1.0-smoothstep(-.6,.6,d))*fade;
    float glow=exp(-max(d,0.0)/(3.0*unit))*.35*fade;
    float core=(1.0-smoothstep(-.6,.6,length(q-vec2(-.22,.72))*size-size*.12))*fade*.55;
    rgb+=color*fill+vec3(1.0)*core*fill+color*glow;
    alpha=max(alpha,max(fill,glow));
  }
  return vec4(min(rgb,vec3(alpha)),alpha);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
