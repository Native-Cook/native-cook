#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 uA; // time, light, display, polish
vec4 effect(vec2 p){
 vec2 q=(p-vec2(177.0,332.0))/vec2(124.0,39.0);
 float mask=exp(-dot(q,q)*1.8);
 float a=sin(p.x*0.053+sin(p.y*0.095+uA.x*0.6283185)*2.0);
 float b=cos(p.y*0.108-p.x*0.024-uA.x*1.256637);
 float line=pow(max(0.0,1.0-abs(a+b)*0.58),12.0);
 float alpha=mask*line*uA.y*(0.07+uA.z*0.04+uA.w*0.055);
 return vec4(vec3(0.78,0.74,1.0)*alpha,alpha);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
