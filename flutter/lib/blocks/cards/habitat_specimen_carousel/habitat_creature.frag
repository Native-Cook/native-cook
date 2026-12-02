#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec4 U[26];
#define image_rect (U[0])
#define normals_rect (U[1])
#define box (U[2].xy)
#define pd (U[2].z)
#define headShift (U[2].w)
#define invX (U[3].xyz)
#define zoom (U[3].w)
#define invY (U[4].xyz)
#define front (U[4].w)
#define j0 (U[5])
#define j1 (U[6])
#define j2 (U[7])
#define j3 (U[8])
#define k0 (U[9].xy)
#define k1 (U[9].zw)
#define k2 (U[10].xy)
#define k3 (U[10].zw)
#define chest (U[11])
#define hips (U[12])
#define eyeA (U[13])
#define eyeB (U[14])
#define lid (U[15].xy)
#define origin (U[15].zw)
#define screen (U[16].xy)
#define phase (U[16].z)
#define role (U[16].w)
#define tint (U[17].xyz)
#define element (U[17].w)
#define light (U[18].xyz)
#define strength (U[18].w)
#define glowAt (U[19])
#define glowColor (U[20].xyz)
#define shade (U[20].w)
#define face (U[21])
#define flame (U[22])
#define flameArea (U[23])
#define flameState (U[24])
#define hidden (U[25].x)
uniform sampler2D image;
uniform sampler2D normals;
// Art square in points, and the feet line (art box coordinates).
// Canvas point -> art box, before the rig's bends.
// Joints: pivot.xy, centre.xy; radius, angle (radians). Joint 0 is the head.
// Chest: centre, radius, breath.
// Hips (art box y), the weight's sideways shift above them, the legs' hang below them, the blend.
// Blink closure, happy squint.
// Key light direction (x, y towards the light) and how much the baked volume shows.
// Signature light: position (art box), reach, amount; and its colour.
// The face: centre, radius, and how far its middle slides for the head's turn (art box).
// The live flame: its base, its drawn height (art box), on; the ellipse that holds the drawn
// flame; and grow (0..1 into the plume), ambient seconds, stretch, live (0 under Reduced Motion).

float seamLine(float y,float f,float ph) {
  float bow=sin(3.14159265*f);
  return 1.08-1.16*f+bow*(.040*sin(y*5.5+ph)+.018*sin(y*14.0-ph*2.0+1.3));
}
float gauss(float x) { return exp(-x*x); }
float hash(float n) { return fract(sin(n*127.1+311.7)*43758.5453); }
float noise(vec2 p) {
  vec2 i=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
  float n=i.x+i.y*57.0;
  return mix(mix(hash(n),hash(n+1.0),f.x),mix(hash(n+57.0),hash(n+58.0),f.x),f.y);
}
float fbm(vec2 p) { float v=0.0; float w=.5; for(int i=0;i<4;i++){ v+=w*noise(p); p=p*2.03+17.0; w*=.5; } return v; }
const float LOOP_S=13.50;
// Noise rising through the flame that loops with the ambient clock: two samples a loop apart,
// blended across it, so the flicker never jumps when the loop starts again.
float rising(vec2 p,float speed) {
  float s=flameState.y;
  return mix(fbm(p-vec2(0.0,s*speed)),fbm(p-vec2(0.0,(s-LOOP_S)*speed)),s/LOOP_S);
}
// The drawn flame's own pixels: flame colours inside its ellipse, down to the tail tip it burns from.
float flameMask(vec2 p,vec4 c) {
  vec2 e=(p-flameArea.xy)/flameArea.zw;
  float inside=(1.0-smoothstep(.88,.93,dot(e,e)))*(1.0-smoothstep(flameArea.y+flameArea.w*.82,flameArea.y+flameArea.w*.90,p.y));
  return inside*smoothstep(.02,.14,(c.r-c.b)/max(c.a,.001));
}
// The live flame at an art-box point. At rest it is the drawn flame itself, licked sideways by
// rising noise, swaying at the tip and stretching on two waves. In the move a plume with the drawn
// flame's teardrop, cel edge and colours takes over from it as it starts to swell, then grows.
vec4 liveFlame(vec2 p) {
  float grow=flameState.x;
  float live=flameState.w;
  float hr=flame.z;
  float h=hr*(1.0+1.25*grow)*(1.0+flameState.z);
  vec2 q=p-flame.xy;
  float v=-q.y/h;
  if(v<-.1||v>1.25||abs(q.x)>h*.6) return vec4(0.0);
  float lt=flameState.y/LOOP_S*6.2831853;
  float sway=(sin(lt*9.0+v*3.0)*.05+sin(lt*17.0-v*6.0)*.025)*v*v*live;
  float u=q.x/h-sway;
  float n=.5;
  float m=.5;
  if(live>.5) { n=rising(vec2(u*7.5,v*4.2),5.5); m=rising(vec2(u*15.0+3.1,v*8.0),9.0); }
  vec2 src=flame.xy+vec2((u+(n-.5)*.09*v)*hr,q.y*hr/h);
  vec4 art=texture(image, (src - image_rect.xy) / image_rect.zw);
  vec4 drawn=art*flameMask(src,art);
  if(grow<=.001) return drawn;
  float x=clamp(v+.05,0.0,1.0);
  float profile=.82*pow(x,.9)*(1.0-x);
  float w=u+(n-.5)*.10*(.2+v);
  float f=(1.0-abs(w)/max(profile,.0001))*1.15+(n-.5)*(.35+1.3*v)+(m-.5)*(.2+.5*v)-smoothstep(.75,1.1,v)*.35;
  // The top splits into licking tongues that run upwards, as the drawn flame's tip does.
  f-=smoothstep(.42,.95,v)*(.55+.45*sin(w*34.0+n*6.0-lt*17.0))*.85;
  vec4 plume=vec4(0.0);
  if(f>0.0) {
    // Shaded like the drawn flame: a crisp outline over nested flames that blend softly, red
    // outside, orange, a yellow heart low down (colours sampled from the art), each with its own noise.
    float mid=(1.0-abs(w+(m-.5)*.05)/max(profile*.66,.0001))*1.1+(m-.5)*(.4+1.1*v)-smoothstep(.38,.78,v)*1.0;
    float heart=(1.0-abs(w)/max(profile*.42,.0001))*1.05+(n-.5)*.55-smoothstep(.16,.46,v)*1.1;
    vec3 hot=mix(vec3(1.0,.27,.17),vec3(1.0,.40,.26),smoothstep(.55,1.0,v));
    hot=mix(hot,vec3(1.0,.56,.20),smoothstep(-.05,.32,mid));
    hot=mix(hot,vec3(1.0,.96,.30),smoothstep(-.05,.36,heart));
    float body=smoothstep(0.0,.05,f);
    plume=vec4(hot*body,body);
  }
  // The plume burns through the drawn flame (along the same rising noise) while it is still the
  // drawn flame's size: each pixel is one or the other, so the two never ghost.
  float take=smoothstep(n-.08,n+.08,smoothstep(0.0,.15,grow)*1.3-.15);
  return mix(drawn,plume,take);
}
float weight(vec2 a,vec4 j,vec2 k) {
  if(k.x<=0.0) return 0.0;
  return 1.0-smoothstep(k.x*.45,k.x*1.1,length(a-j.zw));
}
// A bend whose angle fades with the weight, so the region curls instead of tearing off.
vec2 bend(vec2 a,vec4 j,vec2 k) {
  float w=weight(a,j,k);
  if(w<=0.0) return vec2(0.0);
  float t=k.y*w;
  float c=cos(t);
  float s=sin(t);
  vec2 r=a-j.xy;
  return vec2(c*r.x-s*r.y,s*r.x+c*r.y)+j.xy-a;
}
vec2 field(vec2 a) {
  vec2 d=bend(a,j0,k0)+bend(a,j1,k1)+bend(a,j2,k2)+bend(a,j3,k3);
  d.x+=headShift*weight(a,j0,k0);
  // The head's turn: the face's middle slides, its outline stays.
  d.x+=face.w*(1.0-smoothstep(face.z*.15,face.z*.95,length(a-face.xy)));
  float wb=1.0-smoothstep(chest.z*.3,chest.z*1.25,length(a-chest.xy));
  d+=vec2((a.x-chest.x)*.5,a.y-box.y)*chest.w*wb;
  d.x+=hips.y*(1.0-smoothstep(hips.x-hips.w,box.y,a.y));
  d.y+=max(a.y-hips.x,0.0)*hips.z;
  return d;
}
// Lids are skin taken from just above the eye; the ellipse is 2 units larger than the eye white.
vec4 lidded(vec4 c,vec2 a,vec4 eye,float closed,float squint) {
  if(eye.z<=0.0||(closed<=.001&&squint<=.001)) return c;
  vec2 e=(a-eye.xy)/(eye.zw+2.0);
  float rr=dot(e,e);
  if(rr>=1.0) return c;
  float half_=sqrt(max(1.0-e.x*e.x,0.0));
  float v=(e.y/half_+1.0)*.5;
  float upper=max(closed*.86,squint*.30);
  float lower=max(closed*.14,squint*.42);
  float lash=min(abs(v-upper),abs(v-(1.0-lower)))*(eye.w+2.0)*2.0*half_;
  float covered=step(v,upper)+step(1.0-lower,v);
  if(covered<.5) {
    if(lash<1.6&&(upper>.02||lower>.02)) return vec4(c.rgb*(.55+.45*lash/1.6),c.a);
    return c;
  }
  // Skin from just above the eye; the art draws a dark lid line there on some eyes, so of three
  // samples going up the lightest opaque one is the skin. Where the head's outline runs just above
  // the eye (Bulbasaur's far eye) there is no skin above it, so the whole lid takes the skin beside
  // the eye, towards the middle of the face: decided once per eye, so a lid never shows a seam.
  float top=eye.y-(eye.w+2.0)*half_;
  vec4 skin=texture(image, (vec2(a.x,top-3.0) - image_rect.xy) / image_rect.zw);
  vec4 s2=texture(image, (vec2(a.x,top-8.0) - image_rect.xy) / image_rect.zw);
  vec4 s3=texture(image, (vec2(a.x,top-14.0) - image_rect.xy) / image_rect.zw);
  if(s2.a>=.95&&dot(s2.rgb,vec3(1.0))>dot(skin.rgb,vec3(1.0))) skin=s2;
  if(s3.a>=.95&&dot(s3.rgb,vec3(1.0))>dot(skin.rgb,vec3(1.0))) skin=s3;
  vec2 inward=face.xy-eye.xy;
  vec4 side=texture(image, (eye.xy+inward/max(length(inward),.001)*(max(eye.z,eye.w)+6.0) - image_rect.xy) / image_rect.zw);
  float trust=step(.95,texture(image, (vec2(eye.x,eye.y-eye.w-5.0) - image_rect.xy) / image_rect.zw).a);
  vec3 tone=mix(side.rgb/max(side.a,.001),skin.rgb/max(skin.a,.001),trust);
  vec4 lidc=vec4(tone*c.a*.92,c.a);
  if(lash<1.6) lidc.rgb*=.55+.45*lash/1.6;
  return lidc;
}
vec4 effect(vec2 p) {
  if(hidden>.5) return vec4(0.0);
  vec2 sp=origin+p*zoom;
  float y=sp.y/screen.y;
  float k=sin(3.14159265*front);
  float seam=seamLine(y,front,phase);
  if(element>1.5) seam-=.011*abs(sin(y*46.0+phase))*k;
  float edge=sp.x-seam*screen.x;
  float side=smoothstep(-1.0,1.0,edge);
  float keep=role>.5 ? side : 1.0-side;
  if(keep<.001) return vec4(0.0);
  vec2 q=vec2(dot(invX,vec3(p,1.0)),dot(invY,vec3(p,1.0)));
  vec2 a=q;
  for(int i=0;i<3;i++) a=q-field(a);
  if(a.x<-2.0||a.y<-2.0||a.x>box.x+2.0||a.y>box.x+2.0) return vec4(0.0);
  float behind=max(-edge,0.0);
  vec2 at=a;
  // Entering water lenses the outgoing specimen just ahead of its crest, as it lenses the habitat.
  if(role<.5&&element>.5&&element<1.5) at.x-=.014*screen.x*gauss(behind/28.0)*k/zoom;
  vec4 c=texture(image, (at - image_rect.xy) / image_rect.zw);
  // The drawn flame is replaced by the live one, drawn over the lit body.
  vec4 fire=vec4(0.0);
  if(flame.w>.5) {
    fire=liveFlame(at);
    if(c.a>=.01) c*=1.0-flameMask(at,c);
  }
  if(c.a<.01&&fire.a<.002) return vec4(0.0);
  vec4 body=vec4(0.0);
  if(c.a>=.01) {
    c=lidded(c,at,eyeA,lid.x,lid.y);
    c=lidded(c,at,eyeB,lid.x,lid.y);
    // Volume: the baked normal turns the flat art towards or away from the key light.
    vec3 n=normalize(texture(normals, (at - normals_rect.xy) / normals_rect.zw).rgb*2.0-1.0);
    vec3 L=normalize(vec3(light.xy,.85));
    float lambert=dot(n,L)-L.z;
    vec3 h=normalize(L+vec3(0.0,0.0,1.0));
    float sheen=pow(max(dot(n,h),0.0),28.0);
    vec3 rgb=c.rgb*(1.0+light.z*.30*lambert)+vec3(1.0,.97,.9)*sheen*light.z*.07*c.a;
    // The habitat's floor bounces its colour onto surfaces that face down.
    rgb+=tint*max(n.y,0.0)*.10*light.z*c.a;
    vec2 left=vec2(-.62,-.78)*pd;
    vec2 right=vec2(.62,-.78)*pd;
    // A soft back light: the rim fades smoothly into the form instead of reading as an outline.
    float l=texture(image, (at+left*1.5 - image_rect.xy) / image_rect.zw).a*.30+texture(image, (at+left*3.0 - image_rect.xy) / image_rect.zw).a*.30+texture(image, (at+left*5.0 - image_rect.xy) / image_rect.zw).a*.25+texture(image, (at+left*7.5 - image_rect.xy) / image_rect.zw).a*.15;
    float r=texture(image, (at+right*1.5 - image_rect.xy) / image_rect.zw).a*.30+texture(image, (at+right*3.0 - image_rect.xy) / image_rect.zw).a*.30+texture(image, (at+right*5.0 - image_rect.xy) / image_rect.zw).a*.25+texture(image, (at+right*7.5 - image_rect.xy) / image_rect.zw).a*.15;
    float rim=clamp(c.a-l,0.0,1.0)+clamp(c.a-r,0.0,1.0)*.6;
    rim=rim*rim*(3.0-2.0*rim);
    rgb=rgb*(1.0-shade)+tint*rim*strength*c.a;
    // The signature move lights the body that makes it.
    if(glowAt.w>.001) {
      vec2 toward=glowAt.xy-at;
      vec3 dir=normalize(vec3(toward,glowAt.z*.35));
      float reach=exp(-dot(toward,toward)/(glowAt.z*glowAt.z));
      rgb+=glowColor*(.35+.65*max(dot(n,dir),0.0))*reach*glowAt.w*.55*c.a;
    }
    if(k>.001) {
      if(element<.5) {
        if(role<.5) rgb*=1.0-.55*k*exp(-behind/20.0);
        float flicker=.75+.25*sin(y*61.0+phase*6.0)*sin(y*23.0-phase*4.0);
        rgb+=vec3(1.0,.42,.11)*gauss(edge/4.5)*flicker*.95*k*c.a;
      } else if(element<1.5) {
        rgb+=vec3(.70,.93,.98)*gauss(edge/2.2)*(.55+.45*sin(y*92.0+phase*5.0))*.85*k*c.a;
      } else {
        if(role<.5) rgb*=1.0-.30*k*exp(-behind/26.0);
        rgb+=vec3(.55,.80,.30)*gauss(edge/2.6)*.32*k*c.a;
      }
    }
    body=vec4(min(rgb,vec3(c.a)),c.a);
  }
  return (fire+body*(1.0-fire.a))*keep;
}

out vec4 fragColor;
void main() { fragColor = effect(FlutterFragCoord().xy); }
