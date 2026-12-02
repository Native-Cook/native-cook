#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
float sq(float x) { return x*x; }
vec3 sq3(vec3 x) { return x*x; }
uniform vec4 bounds;
uniform vec4 shape;
uniform vec2 light;
uniform float catchStrength;
uniform float opticalStrength;
uniform float peelCurl;
uniform vec4 peelAvoidance;

float roundedDistance(vec2 p, vec2 halfSize, float radius) {
  vec2 q=abs(p)-halfSize+radius;
  return length(max(q,0.0))+min(max(q.x,q.y),0.0)-radius;
}
float coverage(float dist) { return 1.0-smoothstep(-0.5,0.5,dist); }
// The only deforming region is a 20 pt blank lip along the top material edge.
// Its projected silhouette recedes as the warm underside rolls toward the face.
float topContour(float x, float width, float radius) {
  float corner=max(0.0,radius-min(x,width-x));
  return radius-sqrt(max(0.0,radius*radius-corner*corner));
}
float curlEnvelope(float x, float width) {
  float u=clamp(x/width,0.0,1.0);
  float envelope=smoothstep(0.0,0.18,u)*(1.0-smoothstep(0.82,1.0,u));
  if (peelAvoidance.z<=0.0 || peelAvoidance.w<=0.0) return envelope;
  vec4 avoid=vec4(peelAvoidance.xy-bounds.xy,peelAvoidance.zw);
  float top=topContour(x,width,shape.x);
  // The 10 pt guard includes the backing/cast's 4 pt translation, so every
  // additional channel clears rigid actors by at least 6 pt; a 24 pt taper
  // lets the rolled edge flatten gradually without forming a vertical notch.
  float horizontal=smoothstep(avoid.x-34.0,avoid.x-10.0,x)*
    (1.0-smoothstep(avoid.x+avoid.z+10.0,avoid.x+avoid.z+34.0,x));
  float vertical=smoothstep(avoid.y-34.0,avoid.y-10.0,top+26.0)*
    (1.0-smoothstep(avoid.y+avoid.w+10.0,avoid.y+avoid.w+34.0,top));
  return envelope*(1.0-horizontal*vertical);
}
float curlTrim(float x, float width) {
  return 7.0*peelCurl*curlEnvelope(x,width)*(0.72+0.28*clamp(x/width,0.0,1.0));
}
float peeledDistance(vec2 p, vec2 size, float radius) {
  float intact=roundedDistance(p-size*0.5,size*0.5,radius);
  if (p.y>radius+20.0) return intact;
  float trim=curlTrim(p.x,size.x);
  if (trim<=0.0) return intact;
  return roundedDistance(p-vec2(0.0,trim)-size*0.5,size*0.5,radius);
}
// Ray/rounded-rectangle intersection keeps the source continuously on its real edge.
vec2 perimeterSource(vec2 halfSize, float radius, float angle) {
  vec2 direction=vec2(cos(angle),sin(angle));
  vec2 absolute=abs(direction);
  float extent=min(halfSize.x/max(absolute.x,0.0001),halfSize.y/max(absolute.y,0.0001));
  vec2 point=absolute*extent;
  vec2 corner=halfSize-radius;
  if (point.x>corner.x && point.y>corner.y) {
    float projection=dot(absolute,corner);
    extent=projection+sqrt(max(0.0,projection*projection-dot(corner,corner)+radius*radius));
  }
  return direction*extent;
}
float sourceWindow(vec2 delta, vec2 normal, float tangentWidth, float normalWidth) {
  float t=dot(delta,vec2(-normal.y,normal.x))/tangentWidth;
  float n=dot(delta,normal)/normalWidth;
  return exp(-0.5*(t*t+n*n));
}
vec4 effect(vec2 pixel) {
  if (shape.z<=0.0) return vec4(0.0);
  vec2 stage=pixel+vec2(0.0,40.0);
  vec2 size=bounds.zw;
  float radius=shape.x;
  vec2 p=stage-bounds.xy;
  vec2 centre=size*0.5;
  vec2 halfSize=size*0.5;
  vec2 uv=p/size;
  if (p.x < -28.0 || p.x > size.x+28.0 || p.y < -28.0 || p.y > size.y+28.0) return vec4(0.0);
  float formation=shape.w>0.5 ? 0.0 : smoothstep(0.80,0.98,shape.z);
  float eclipse=shape.w>0.5 ? 0.0 : smoothstep(0.72,0.98,shape.z);
  float optical=clamp(max(catchStrength,opticalStrength),0.0,1.0)*eclipse;
  float shift=light.y*size.x*0.09+light.x*size.y*0.072;
  float drive=clamp(shift/max(1.0,size.x*0.09+size.y*0.072),-1.0,1.0);
  // A shallow tilt stays on the corner arc; larger tilt explores the raised edge.
  float sourceDrive=drive*abs(drive);
  float frontDistance=roundedDistance(p-centre,halfSize,radius);
  if (peelCurl>0.0) frontDistance=peeledDistance(p,size,radius);
  float frontAlpha=coverage(frontDistance);
  float backDistance=roundedDistance(p-centre-vec2(2.3,3.3),halfSize,radius);
  if (peelCurl>0.0) backDistance=peeledDistance(p-vec2(2.3,3.3),size,radius);
  float backAlpha=coverage(backDistance);
  float shadowDistance=max(0.0,roundedDistance(p-centre-vec2(1.5,4.0),halfSize,radius));
  if (peelCurl>0.0) shadowDistance=max(0.0,peeledDistance(p-vec2(1.5,4.0),size,radius));
  float canvasEdge=min(min(pixel.x,393.0-pixel.x),min(pixel.y,690.0-pixel.y));
  float edgeFade=smoothstep(0.0,6.0,canvasEdge);
  vec3 outputColor=vec3(0.0);
  float outputAlpha=0.0;
  // Emission is behind the opaque card, never a bloom layer over face or text.
  if (frontAlpha<1.0 && eclipse>0.0) {
    vec2 source=perimeterSource(halfSize,radius,-2.074+3.14159265*sourceDrive);
    vec2 cornerDelta=max(abs(source)-(halfSize-radius),0.0)*sign(source);
    vec2 normal=cornerDelta/max(length(cornerDelta),0.0001);
    vec2 delta=p-centre-source;
    float outside=max(0.0,frontDistance);
    float aureole=exp(-0.5*outside*outside/81.0)*sourceWindow(delta,normal,58.0,36.0);
    float leak=exp(-outside/1.25)*sourceWindow(delta,normal,70.0,50.0);
    // Elongation follows the edge; the intact front clips it into a crescent.
    float bloom=sourceWindow(delta,normal,22.0,7.0);
    float warmAlpha=clamp(eclipse*(0.13+0.18*optical)*aureole+eclipse*(0.24+0.22*optical)*leak+0.58*optical*bloom,0.0,0.88)*edgeFade;
    vec3 warmColor=mix(vec3(0.94,0.87,0.99),vec3(1.0,0.94,0.73),0.42+0.44*optical);
    vec2 oppositeDelta=p-centre+source;
    float reflected=exp(-0.5*outside*outside/36.0)*sourceWindow(oppositeDelta,-normal,30.0,22.0);
    float reflectedAlpha=eclipse*(0.055+0.045*optical)*reflected*edgeFade;
    vec3 reflectedColor=mix(vec3(0.62,0.91,1.0),vec3(0.79,0.72,1.0),0.5+0.5*drive);
    outputColor=reflectedColor*reflectedAlpha+warmColor*warmAlpha*(1.0-reflectedAlpha);
    outputAlpha=reflectedAlpha+warmAlpha*(1.0-reflectedAlpha);
  }
  float shadowAlpha=0.17*exp(-shadowDistance*shadowDistance/18.0)*edgeFade;
  outputColor=vec3(0.055,0.065,0.09)*shadowAlpha+outputColor*(1.0-shadowAlpha);
  outputAlpha=shadowAlpha+outputAlpha*(1.0-shadowAlpha);
  vec3 backColor=mix(vec3(0.52,0.31,0.10),vec3(0.86,0.64,0.28),clamp(uv.y,0.0,1.0));
  outputColor=backColor*backAlpha+outputColor*(1.0-backAlpha);
  outputAlpha=backAlpha+outputAlpha*(1.0-backAlpha);
  float opacity=shape.w>0.5 ? shape.z : smoothstep(0.015,0.17,shape.z);
  if (frontAlpha<=0.0) return vec4(outputColor*opacity,outputAlpha*opacity);

  float innerDistance=roundedDistance(p-centre,halfSize-3.0,max(1.0,radius-3.0));
  if (peelCurl>0.0 && p.y<radius+20.0) {
    float trim=curlTrim(p.x,size.x);
    if (trim>0.0) innerDistance=roundedDistance(p-vec2(0.0,trim)-centre,
      halfSize-3.0,max(1.0,radius-3.0));
  }
  float pearlAlpha=coverage(innerDistance);
  float goldValue=clamp(0.58+0.16*(1.0-uv.y)+0.14*(1.0-uv.x)+0.045*(light.x-light.y),0.0,1.0);
  vec3 gold=mix(vec3(0.74,0.49,0.17),vec3(1.0,0.89,0.63),goldValue);
  float ridge=exp(-sq((frontDistance+1.05)/0.48));
  gold=mix(gold,vec3(1.0,0.98,0.84),0.72*ridge);
  vec3 pearl=mix(vec3(1.0,0.995,0.979),vec3(0.974,0.951,0.908),clamp(uv.y,0.0,1.0));
  pearl+=0.012*(light.x*(uv.x-0.5)-light.y*(uv.y-0.5));
  float lip=exp(-max(0.0,-innerDistance)/1.4);
  pearl*=1.0-0.026*lip;

  // The same tilted light plane crosses the lower pearl and the gold rim.
  float dist=(0.55*p.x+p.y-size.y*0.87-shift)/1.141271;
  float core=exp(-0.5*dist*dist/49.0);
  float shoulder=exp(-0.5*dist*dist/324.0);
  float filmPhase=dist*0.11+0.60*light.y-0.35*light.x;
  vec3 spectrum=0.5+0.5*cos(vec3(0.0,2.1,4.2)+filmPhase);
  vec3 film=0.58+0.42*spectrum;
  float foil=formation*(0.50*core+0.22*shoulder);
  float lower=smoothstep(size.y*shape.y+1.0,size.y*shape.y+17.0,p.y);
  pearl=mix(pearl,film,foil*lower);
  pearl+=vec3(0.08+0.035*optical)*formation*core*lower;
  gold=mix(gold,mix(film,vec3(1.0),0.45),formation*(0.82*core+0.18*shoulder));
  vec3 frontColor=clamp(mix(gold,pearl,pearlAlpha),0.0,1.0);
  if (peelCurl>0.0 && p.y<radius+26.0) {
    float envelope=curlEnvelope(p.x,size.x);
    float depth=20.0*peelCurl*envelope;
    float top=p.y-topContour(p.x,size.x,radius);
    float trim=curlTrim(p.x,size.x);
    float turn=clamp((top-trim)/max(0.5,depth-trim),0.0,1.0);
    // A convex warm reverse face, a narrow reflected rim and an occluded return.
    // Upper-left illumination casts onto the face below/right of the hinge.
    float reverseFace=smoothstep(trim+1.1,trim+2.4,top)*(1.0-smoothstep(depth-1.0,depth+0.5,top));
    float belly=exp(-sq((turn-0.28)/0.28));
    float returnShade=smoothstep(0.52,1.0,turn);
    vec3 underside=mix(vec3(0.88,0.79,0.62),vec3(1.0,0.96,0.85),belly);
    underside*=1.0-0.19*returnShade;
    underside+=0.018*(1.0-uv.x);
    frontColor=mix(frontColor,underside,reverseFace*peelCurl);
    float reflectedRim=exp(-sq((top-trim-1.15)/0.52))*peelCurl*envelope;
    frontColor=mix(frontColor,vec3(1.0,0.965,0.82),0.72*reflectedRim);
    float castShadow=smoothstep(depth-0.5,depth+0.6,top)*exp(-max(0.0,top-depth)/2.0);
    float contact=exp(-sq((top-depth-0.25)/0.65));
    float shadowSupport=1.0-smoothstep(depth+2.0,depth+3.0,top);
    float localShadow=(0.15*castShadow+0.13*contact)*peelCurl*envelope*shadowSupport;
    frontColor*=1.0-localShadow;
  }
  return vec4((frontColor*frontAlpha+outputColor*(1.0-frontAlpha))*opacity,
    (frontAlpha+outputAlpha*(1.0-frontAlpha))*opacity);
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
