#version 300 es
precision highp float;
out vec4 O;
uniform sampler2D uP0;
uniform sampler2D uP1;
uniform sampler2D uP2;
uniform sampler2D uP5;
uniform sampler2D uH0;
uniform sampler2D uH1;
uniform sampler2D uH2;
uniform float uProg;
uniform float uNight;
uniform float uT;
uniform float uC;
uniform float uRain;
uniform float uHx;
uniform float uHy;
uniform float uHs;
uniform float uHa;
uniform float uRoll;
uniform float uHit;
uniform float uFund;
uniform vec2 uRes,uOrigin; uniform float uPd,uS; uniform float uOn[25];
const vec4 uPane[25] = vec4[25](vec4(410.0,600.0,483.0,659.0),vec4(410.0,668.0,483.0,775.0),vec4(490.0,560.0,552.0,659.0),vec4(490.0,668.0,552.0,775.0),vec4(572.0,560.0,648.0,659.0),vec4(572.0,668.0,648.0,775.0),vec4(655.0,600.0,768.0,659.0),vec4(655.0,668.0,768.0,775.0),vec4(168.0,650.0,232.0,812.0),vec4(240.0,650.0,303.0,812.0),vec4(310.0,650.0,348.0,812.0),vec4(168.0,830.0,232.0,1018.0),vec4(240.0,830.0,303.0,1018.0),vec4(310.0,830.0,348.0,1018.0),vec4(410.0,836.0,770.0,862.0),vec4(410.0,868.0,515.0,1055.0),vec4(520.0,878.0,578.0,1058.0),vec4(582.0,868.0,688.0,1052.0),vec4(692.0,868.0,742.0,1055.0),vec4(875.0,800.0,935.0,842.0),vec4(945.0,800.0,1010.0,842.0),vec4(875.0,850.0,935.0,1000.0),vec4(945.0,850.0,1010.0,1000.0),vec4(5.0,842.0,32.0,1020.0),vec4(38.0,842.0,64.0,1020.0));
const vec2 uPaneB[25] = vec2[25](vec2(1.0,0.0),vec2(0.0,0.9219),vec2(1.0,0.0508),vec2(0.0,0.5469),vec2(1.0,0.3203),vec2(0.0,0.2969),vec2(1.0,0.4336),vec2(0.0,0.9795),vec2(2.0,0.1865),vec2(2.0,0.459),vec2(2.0,0.8047),vec2(0.0,0.8633),vec2(0.0,0.3672),vec2(0.0,0.0625),vec2(0.0,0.1699),vec2(0.0,0.4441),vec2(0.0,0.1855),vec2(0.0,0.7813),vec2(0.0,0.6641),vec2(0.0,0.168),vec2(0.0,0.207),vec2(0.0,0.6406),vec2(0.0,0.4712),vec2(0.0,0.96),vec2(0.0,0.5664));
const float K=568./1024.; const vec2 OFF=vec2(-87.5,0.); const vec2 D=vec2(1024.,1536.);
vec3 lin(vec3 c){return pow(c,vec3(2.2));}
float sq(float x){return x*x;}
vec2 uvOf(vec2 q){return clamp(q/D,0.,1.);}
vec3 plateS(vec2 q){return texture(uP0,(uvOf(q)*vec2(760.,1140.))/vec2(760.0,1140.0)).rgb;}
vec3 plate1(vec2 q){return texture(uP1,(uvOf(q)*vec2(380.,570.))/vec2(380.0,570.0)).rgb;}
vec3 plate2(vec2 q){return texture(uP2,(uvOf(q)*vec2(190.,285.))/vec2(190.0,285.0)).rgb;}
vec3 plate5(vec2 q){return texture(uP5,(uvOf(q)*vec2(23.,35.))/vec2(23.0,35.0)).rgb;}
float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
vec2 rot(vec2 v,float a){float c=cos(a),s=sin(a);return vec2(c*v.x-s*v.y,s*v.x+c*v.y);}
vec2 peopleUV(vec2 q){return vec2(511.,1384.)+rot(q-vec2(uHx,uHy),-uRoll)/uHs;}
bool outside(vec2 g){return g.x<0.||g.x>1024.||g.y<0.||g.y>1536.;}
vec4 people0(vec2 q){vec2 g=peopleUV(q);if(outside(g))return vec4(0);return texture(uH0,(g)/vec2(1024.0,1536.0));}
vec4 people1(vec2 q){vec2 g=peopleUV(q);if(outside(g))return vec4(0);return texture(uH1,(g*.5)/vec2(512.0,768.0));}
vec4 people2(vec2 q){vec2 g=peopleUV(q);if(outside(g))return vec4(0);return texture(uH2,(g*.25)/vec2(256.0,384.0));}
void main(){vec2 fc=vec2(gl_FragCoord.x,uRes.y-gl_FragCoord.y)/uPd;vec2 p=(fc-uOrigin)/uS;vec2 q=(p-OFF)/K;
 // wet pavement: rain rings ripple the reflections
 float fl=smoothstep(1080.,1120.,q.y);vec2 rq=q;
 if(fl>0.&&uRain>0.){vec2 g=floor(q/vec2(90.,40.));for(int j=0;j<4;j++){vec2 gg=g+vec2((j==1||j==3)?1.:0.,j>=2?1.:0.);float h=hash(gg);float ph=fract(uT*.625+h);vec2 c=(gg+vec2(hash(gg+2.),hash(gg+5.)))*vec2(90.,40.);vec2 d=(q-c)/vec2(1.,.35);float r=length(d);float ring=exp(-sq((r-ph*60.)/4.))*(1.-ph);rq+=normalize(d+1e-4)*ring*5.*fl*step(.35,h);}}
 vec3 s=plateS(rq);vec3 col=lin(s);
 // sky: the dusk deepens to night; stars and slow clouds come out
 float sky=smoothstep(-.08,.06,s.b-s.r)*smoothstep(.12,.25,dot(s,vec3(.3,.59,.11)))*(1.-smoothstep(560.,700.,q.y));
 if(sky*uNight>0.){
  vec3 night=mix(lin(vec3(.03,.05,.16)),lin(vec3(.10,.10,.30)),q.y/700.);
  float cl=noise(q*vec2(.004,.012)+vec2(uC*.05,0.))*noise(q*vec2(.009,.02)-vec2(uC*.03,0.));
  night+=lin(vec3(.35,.30,.55))*cl*.35;
  float st=step(.996,hash(floor(q/3.)))*(.5+.5*sin(uC*3.+hash(floor(q/3.)+1.)*30.));night+=vec3(1.)*st*.8;
  col=mix(col,mix(col*.7,night,.92),sky*uNight);}
 // the facade: dark at the start, lit by the interior as the panes fill
 float facade=step(500.,q.y)*(1.-sky)*(1.-step(1100.,q.y));
 vec3 build=col*mix(1.,.45,uNight*(1.-sky))*mix(1.,.24+.76*uProg,facade);
 col=build;
 // one pass over the 25 panes: the pane under q (pane rows) and the strongest lit pane above q's column (floor)
 bool rows=q.y>528.&&q.y<1058.;
 float pw=0.;float on=0.;vec4 pr=vec4(0.);float ph=0.;bool found=false;float above=0.;
 if(rows||fl>0.){for(int i=0;i<25;i++){vec4 r=uPane[i];
  if(rows&&!found){vec2 b=uPaneB[i];
   float top=b.x==1.?528.+abs(q.x-562.)*.80:(b.x==2.?775.-(q.x-165.)*.65:-1e4);float yt=max(r.y,top+6.);
   if(q.x>r.x&&q.x<r.z&&q.y>yt&&q.y<r.w){pw=smoothstep(0.,3.,min(min(q.x-r.x,r.z-q.x),min(q.y-yt,r.w-q.y)));on=uOn[i];pr=r;ph=b.y;found=true;}}
  if(fl>0.){float ov=smoothstep(r.x-30.,r.x+10.,q.x)*(1.-smoothstep(r.z-10.,r.z+30.,q.x));above=max(above,ov*uOn[i]*(r.w>860.?1.:.6));}}}
 if(found){
   // unlit pane: the sky in the glass, the scene mirrored in it and a sheen; lit pane: the warm interior
   float fy=clamp((q.y-pr.y)/(pr.w-pr.y),0.,1.);
   vec3 glass=mix(lin(vec3(.30,.36,.58)),lin(vec3(.05,.06,.12)),fy)*mix(1.,.55,uNight);
   vec3 refl=lin(plate2(vec2(1024.-q.x,2.*pr.y-q.y-40.)));
   glass+=refl*.22*(1.-.5*uNight);
   float sx=(q.x-pr.x)/(pr.z-pr.x);float sheen=exp(-sq((sx+fy*.6-(.2+.6*ph))/.09))*(.10+.12*ph);
   glass+=lin(vec3(.85,.88,1.))*sheen;
   bool entrance=q.y>860.&&q.x>405.&&q.x<775.;
   vec3 interior;
   if(entrance){vec2 iq=vec2(170.+mod(q.x-410.,180.),840.+(q.y-868.)*.85);interior=lin(mix(plate1(iq),plate2(iq),.6))*1.18+lin(vec3(1.,.72,.38))*.10;}
   else{interior=lin(s)*1.12;}
   interior*=1.+.35*uFund;
   col=mix(build,mix(glass,interior,on),pw);}
 // the frozen walker on the path is painted out with nearby floor
 {vec2 d=(q-vec2(452.,1098.))/vec2(46.,50.);float wm=exp(-dot(d,d)*1.2)*step(1058.,q.y);if(wm>.0001){vec3 fill=lin(plateS(q+vec2(170.,0.)))*(.35+.75*uProg);col=mix(col,fill,wm);}}
 // bloom around the lit panes
 if(q.y>500.&&q.y<1120.){vec3 bl=lin(plate5(q));float bw=smoothstep(.15,.35,bl.r-bl.b)*(1.-smoothstep(1060.,1120.,q.y));
  col+=lin(vec3(1.,.6,.25))*bw*uProg*uProg*.22*(1.+uFund*.6)+lin(vec3(1.,.7,.35))*uHit*.10*bw;}
 // reflections on the wet floor follow the lit windows
 if(fl>0.){col*=mix(1.,.08+1.05*above,fl);}
 // the couple walking in: backlit by the library, rim light, shadow toward us, reflection on the wet floor
 if(uHa>0.){
  vec4 h0=people0(q);float a0=float(h0.a);float ha=smoothstep(.35,.85,a0)*uHa;
  if(q.y>uHy){vec2 mq=vec2(q.x,2.*uHy-q.y);float ra=float(people2(mq).a);col+=lin(vec3(1.,.65,.35))*.10*smoothstep(.3,.9,ra)*uHa*exp(-(q.y-uHy)/(160.*uHs));
   float hh=(q.y-uHy)/.7;vec2 sq=vec2(uHx+(q.x-uHx)/(1.+hh*.001),uHy-hh);col*=1.-.45*smoothstep(.3,.9,float(people1(sq).a))*uHa*smoothstep(0.,30.,hh)*exp(-hh/900.);}
  vec2 fq=(q-vec2(uHx,uHy))/vec2(380.*uHs,30.*uHs);col*=1.-.5*uHa*exp(-dot(fq,fq));
  if(ha>0.){
   float rim=clamp((a0-float(people2(q).a))*1.6,0.,1.)*smoothstep(.5,.95,a0);
   float rimW=smoothstep(.55,.15,(q.y-(uHy-1186.*uHs))/(1186.*uHs));
   vec3 hrgb=vec3(h0.rgb)/max(a0,1e-4);
   vec3 hc=lin(hrgb)*lin(vec3(.75,.62,.55))*(.14+.22*uProg)+lin(vec3(1.,.62,.3))*rim*(.25+.55*uProg)*(.35+.65*rimW);
   col=mix(col,hc,ha);}}
 // drizzle streaks in front of the light (closing at 8 s)
 if(uRain>0.){vec2 dp=(p+vec2(uT*21.,uT*259.25))/vec2(7.,34.);vec2 cell=floor(dp);cell-=floor((cell.y+.5)/61.)*vec2(24.,61.);float dh=hash(cell);vec2 dc=fract(dp);
  col+=lin(vec3(.9,.8,.7))*step(.93,dh)*exp(-sq((dc.x-.5)/.07))*smoothstep(0.,.3,dc.y)*(1.-smoothstep(.6,1.,dc.y))*.10;}
 col*=1.-.35*smoothstep(.5,1.4,length((p-vec2(196.5,426.))/vec2(220.,470.)));
 O=vec4(vec3(pow(clamp(col,0.,1.),vec3(1./2.2))),1.);}
