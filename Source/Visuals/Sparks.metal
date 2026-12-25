#include "Music.h"
// Sparks: every kick throws a fan of glowing metal over a dark wet floor.
#define DOTS 122800
#define PER 2200   // sparks per kick
#define CLAP 260  // sparks per clap
constant float eye=3.2,horizon=-.20,tall=.84; // camera: distance, where the floor would vanish, height above it
float3 rnd(uint i,uint k){
 uint3 v=uint3(i,k,i^0x9e3779b9u)*1664525u+1013904223u;
 v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;v^=v>>16u;v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;
 return float3(v>>8u)/16777216.;
}
// World (x right, y up from the floor, z away) to the screen; z of the result is the scale there.
float3 seen(float3 p){float f=eye/max(eye+p.z,.25);return float3(p.x*f,horizon+(tall-p.y)*f,f);}
// Where a kick's sparks come from, and the middle of their fan.
void forge(float4 k,float wide,thread float3 &at,thread float3 &way){
 float a=fract(k.z*7.),h=k.w;
 if(k.z<.74){ // from the left or the right
  float side=k.z<.37?-1.:1.;
  at=float3(side*(wide+.40),.20+1.05*h,-.35+1.4*a);way=normalize(float3(-side,.60-.62*h,(.5-a)*.6));
 }else if(k.z<.87){ // from beside the viewer, away into the dark
  at=float3((h*2.-1.)*1.3,-.05,-2.35);way=normalize(float3((.5-h)*.9,.62,1.));
 }else{ // from above
  at=float3((h*2.-1.)*1.2,2.35,.2+.9*a);way=normalize(float3((.5-h)*1.1,-.55,(.5-a)*.5));
 }
}
struct Spark {float3 at,v;float drag,life,big,late;float3 r;};
Spark strike(float4 k,uint j,float wide,bool clap){
 uint seed=as_type<uint>(k.z)*31u^as_type<uint>(k.w)^(j*7919u);
 float3 a=rnd(seed,1),b=rnd(seed,2),c=rnd(seed,3);
 Spark s;float3 way;forge(clap?float4(k.xy,k.w,k.z*.5):k,wide,s.at,way);
 // Most fly in a flat sheet like off a grinding wheel, some go anywhere.
 float3 up=normalize(cross(way,float3(.2,.1,1.))),out=cross(way,up);
 float fan=(a.x+b.x-1.)*mix(.42,.85,fract(k.w*13.)),off=(a.y+c.x+c.y-1.5)*.30; // some kicks narrow, some wide
 float speed=mix(2.2,11.,pow(a.z,1.35))*(.62+.48*k.y)*(clap?.62:1.);
 s.v=(way*cos(fan)+up*sin(fan)+out*off)*speed;
 s.at+=up*(b.y-.5)*.16+out*(b.z-.5)*.3;
 s.drag=mix(1.3,3.2,c.z);s.life=mix(.5,2.1,pow(b.x,1.25));s.big=pow(b.z,5.);s.late=.42*pow(fract(a.x*37.),2.2);s.r=c;
 return s;
}
// Place of a spark at age t: air drag slows it, it falls, and it bounces.
float3 fly(Spark s,float t,V v){
 t=max(t,0.);float u=.86*(1.-exp(-s.drag*t))/s.drag+.14*t;
 float3 p=s.at,w=s.v;const float G=6.5;
 for(int n=0;n<4;n++){
  float hit=(w.y+sqrt(max(w.y*w.y+2.*G*p.y,0.)))/G;
  if(u<hit||n==3){p+=w*u;p.y-=.5*G*u*u;break;}
  p+=w*hit;p.y=0;u-=hit;
  float down=G*hit-w.y;w.y=down*mix(.25,.60,s.r.x);w.xz=w.xz*.62+(s.r.yz-.5)*down*.5;
 }
 p.y=max(p.y,0.);
 // The air itself moves: neighbours drift together.
 float g=t*t*.20/(1.+t);
 p+=g*float3(sin(p.y*3.1+v.clock*.7+s.r.x*2.),.8*sin(p.x*2.7-v.clock*.6+s.r.y*2.),sin(p.x*2.1+v.clock*.5))*smoothstep(0.,.25,p.y);
 return p;
}
float3 heat(V s,float x){ // 1 white hot ... 0 going out
 float3 c=mix(s.D*.7,s.A,smoothstep(.0,.30,x));c=mix(c,s.B,smoothstep(.48,.86,x));return mix(c,mix(s.ice,float3(1),.4),smoothstep(.84,1.,x))*(.14+1.9*x*x+1.2*x*x*x*x);
}
Dot none(){Dot d;d.at=9;d.size=0;d.angle=0;d.color=0;d.hard=0;return d;}
Dot streak(float3 a,float3 b,float width,float3 color){
 Dot d;float2 v=b.xy-a.xy;float l=length(v);
 d.at=(a.xy+b.xy)*.5;d.size=float2(l*.5/1.1+width,width);d.angle=l>1e-5?atan2(v.y,v.x):0.;d.color=color;d.hard=0;return d;
}
Dot mote(uint i,V s){
 uint kicks=8u*PER*6u,claps=8u*CLAP*5u;
 if(i<kicks+claps){
  bool clap=i>=kicks;uint n=clap?i-kicks:i,per=clap?CLAP:PER,parts=clap?5u:6u;
  uint slot=n/(per*parts),r=n%(per*parts),j=r/parts,part=r%parts;
  float4 k=clap?s.m->snares[slot]:s.m->kicks[slot];
  if(k.x>2.3||float(j)>float(per)*(.35+.75*k.y))return none();
  Spark e=strike(k,j,s.wide,clap);float t=k.x-e.late;if(t<=0.||t>e.life*1.25)return none();
  bool mirror=part>3u;uint seg=mirror?(part-4u)*2u:part;
  // The trail is drawn in pieces, so it bends with the path: hot head, cooling tail.
  const float cut[5]={0.,.013,.032,.062,.105};
  float t0=t-cut[seg],t1=t-cut[mirror?seg+2u:seg+1u];if(t0<=0.)return none();
  float3 a=fly(e,t0,s),b=fly(e,t1,s);
  if(mirror){a.y=-a.y;b.y=-b.y;}
  if(min(a.z,b.z)<-eye+.35)return none();
  float3 A=seen(a),B=seen(b);
  float x=saturate(1.-t0/e.life),hot=pow(x,.75)*(seg==0u?1.:seg==1u?.80:seg==2u?.58:.40);
  float blur=abs(a.z-.1)*.0011*A.z,w=(.0011+.0030*e.big)*A.z*(seg==0u?1.15:1.-.16*float(seg))+blur;
  float thin=(.0011+.0030*e.big)*A.z/w;
  float3 c=(mirror?heat(s,min(hot,.62))*.8:heat(s,hot))*(seg==0u?1.7:1.)*(.85+1.3*e.big)*thin*smoothstep(2.3,1.7,k.x)*smoothstep(1.25,.85,t/e.life)*(clap?.75:1.);
  // Fast parts of the trail spread their light over more of the picture.
  c/=1.+length(A.xy-B.xy)*1.6;
  if(mirror){
   // Wet stone: broken by its roughness, stronger far away than underfoot.
   float X=a.x,Z=a.z,m=.5+.9*swirl(float2(X,Z)*2.3+4.);
   c*=.40*saturate(m)*smoothstep(1.1,.1,-a.y);w=w*1.8+.0018;A.x+=.010*swirl(float2(X*9.,A.y*40.));
  }
  return streak(A,B,w,c);
 }
 // Embers that never land: they climb lazily and turn with the voice.
 uint n=i-kicks-claps;
 if(n>=1400u){
  // Far back, the voice pours a thin curtain of sparks that never quite stops.
  n-=1400u;uint seg=n%4u,j=n/4u;if(j>=1300u)return none();
  float3 a=rnd(j,21);const float T=2.4;float turn0=s.t/T+a.x,t=fract(turn0)*T,born=s.t-t;uint round=uint(floor(turn0));
  a=rnd(j,31u+round*7u);float3 b=rnd(j,32u+round*7u);
  float loud=band(s,.30+.35*b.z,min(t,8.));
  Spark e;float c=born*.19;
  e.at=float3(s.wide*.80*sin(c)+.5*(a.y-.5)*(.6+a.z),2.6,1.5+1.3*b.x);
  e.v=float3((a.y-.5)*2.2+.7*cos(c*1.7),-.8*a.z,(b.y-.5)*1.2);
  e.drag=mix(.8,1.8,b.z);e.life=mix(1.1,2.2,b.y);e.big=pow(a.z,6.);e.late=0;e.r=b;
  const float cut[5]={0.,.013,.032,.062,.105};
  float t0=t-cut[min(seg,2u)],t1=t-cut[min(seg,2u)+1u];if(t0<=0.)return none();
  float3 p=fly(e,t0,s),q=fly(e,t1,s);bool mirror=seg==3u;if(mirror){p=fly(e,t,s);q=fly(e,t-.05,s);p.y=-p.y;q.y=-q.y;}
  float3 A=seen(p),B=seen(q);float x=saturate(1.-t/e.life),w=(.0016+.0026*e.big)*A.z;
  float3 c0=heat(s,min(.9,pow(x,.7)*(seg==0u?1.:.72)))*(mirror?.30:1.)*(.8+1.2*e.big)*loud*loud*2.*smoothstep(T,T-.35,t);
  return streak(A,B,mirror?w*2.:w,c0/(1.+length(A.xy-B.xy)*2.));
 }
 float3 a=rnd(n,11),b=rnd(n,12);
 float life=fract(a.x+s.clock*(.018+.030*a.y)+s.t*.012);
 float3 p=float3((b.x*2.-1.)*(s.wide+.5),-.1+2.1*life,-1.1+3.4*b.y);
 float sw=.10+.22*s.mid;
 p.x+=sw*sin(p.y*2.3+a.z*6.3+s.clock*.31)+.10*sin(p.y*5.1+b.z*6.3-s.clock*.43);
 p.y+=.5*sw*sin(p.x*2.1+a.z*6.3+s.clock*.27);p.z+=sw*cos(p.y*2.+b.z*6.3+s.clock*.29);
 float3 A=seen(p);float blur=abs(p.z-.1)*.0016*A.z,w=(.0024+.0042*pow(b.z,5.))*A.z,W=w+blur;
 float glow=smoothstep(0.,.12,life)*smoothstep(1.,.45,life)*(.55+.45*sin(s.t*(1.+3.*a.z)+a.y*40.));
 Dot d;d.at=A.xy;d.size=W;d.angle=0;d.hard=0;
 d.color=mix(s.A,s.B,b.z*.8)*glow*2.6*pow(w/W,2.)*step(.35,a.z+.5*s.level);
 return d;
}
float3 paint(V s){
 if(s.uv.y<horizon+.03)return 0;
 // The floor: where this pixel meets it.
 float f=(s.uv.y-horizon)/tall,z=eye/f-eye;float2 q=float2(s.uv.x/f,z);
 float near=smoothstep(6.,.3,z);if(near<=0.)return 0;
 float e=.02;
 #define STONE(o) (fbm((o)*2.6,3)*.55+fbm((o)*15.+7.,2)*.16*smoothstep(3.5,0.,z))
 float h=STONE(q);float2 g=(float2(STONE(q+float2(e,0)),STONE(q+float2(0,e)))-h)/e;
 float pool=smoothstep(-.02,.22,swirl(q*.9+3.)+.4*swirl(q*2.3)); // standing water lies flat
 float3 N=normalize(float3(-g*mix(.085,.012,pool),1.)).xzy,P=float3(q.x,0,z),E=normalize(float3(0,tall,-eye)-P);
 float3 c=0;
 for(int i=0;i<8;i++){
  float4 k=s.m->kicks[i];if(k.x>2.)continue;
  float3 at,way;forge(k,s.wide,at,way);
  float glow=k.y*smoothstep(0.,.035,k.x)*exp(-k.x*3.2);
  // The light travels with the thick of the swarm.
  float3 L=at+way*2.1*(1.-exp(-k.x*2.6));L.y=max(L.y-1.2*k.x*k.x,.12);
  float3 l=L-P;float d2=dot(l,l);l/=sqrt(d2);
  float3 H=normalize(l+E);float nh=saturate(dot(N,H));
  float shine=pow(nh,mix(70.,420.,pool))*mix(1.,3.2,pool),dull=saturate(dot(N,l));
  float3 tone=mix(s.A,s.B,.35*exp(-k.x*3.));
  c+=tone*glow*(dull*.08+shine*2.2)/(.25+d2);
 }
 return c*near*1.6;
}
#include "Drawing.h"
