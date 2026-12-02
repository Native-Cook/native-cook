#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
float sq(float x) { return x*x; }
vec3 sq3(vec3 x) { return x*x; }
uniform float phase; uniform float power; uniform float kind;
  vec4 effect(vec2 p) {
    float dx=p.x-79.0;
    float arcY=mix(122.0,115.5,kind)+0.0075*dx*dx;
    float normal=(p.y-arcY)/sqrt(1.0+0.000225*dx*dx);
    float taper=exp(-sq(sq(dx/30.0))*1.6);
    float band=exp(-0.5*sq(normal/1.4));
    float shoulder=exp(-0.5*sq(normal/3.2));
    vec3 spectrum=vec3(exp(-0.5*sq((normal-1.0)/1.25)),
      exp(-0.5*sq(normal/1.25)),exp(-0.5*sq((normal+1.0)/1.25)));
    spectrum/=max(max(spectrum.r,spectrum.g),max(spectrum.b,0.001));
    vec3 color=mix(vec3(1.0,0.81,0.30),spectrum,kind);
    float a=power*taper*(0.48*band+0.07*shoulder);
    return vec4(color*a,a);
  }

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
