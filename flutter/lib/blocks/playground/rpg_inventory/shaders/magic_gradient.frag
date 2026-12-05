#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
// Mutable uniform equivalent of the source's cached 2/3-stop Canvas gradients.
uniform vec2 uStart;
uniform vec2 uEnd;
uniform float uRadius;
uniform float uLinear;
uniform float uMiddle;
uniform vec4 uA;
uniform vec4 uB;
uniform vec4 uC;
uniform float uMiddle2;
uniform vec4 uD;
out vec4 fragColor;
void main(){
 vec2 p=FlutterFragCoord().xy;
 vec2 d=uEnd-uStart;
 float t=uLinear>.5?dot(p-uStart,d)/max(dot(d,d),.00001):length(p-uStart)/max(uRadius,.00001);
 t=clamp(t,0.,1.);
 vec4 c;
 if(uMiddle2>0.) { c=t<=uMiddle?mix(uA,uB,t/uMiddle):(t<=uMiddle2?mix(uB,uC,(t-uMiddle)/(uMiddle2-uMiddle)):mix(uC,uD,(t-uMiddle2)/(1.-uMiddle2))); }
 else { c=uMiddle<=0.?mix(uA,uB,t):(t<=uMiddle?mix(uA,uB,t/uMiddle):mix(uB,uC,(t-uMiddle)/(1.-uMiddle))); }
 fragColor=vec4(c.rgb*c.a,c.a);
}
