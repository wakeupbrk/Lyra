#include "Music.h"
// Strings: three bundles of fine glowing threads, plucked by the music.
// Each bundle is a twisting sheet of threads. Its shape is worked out at a few places across the sheet
// and every thread is read off a smooth curve between them, so hundreds of threads stay cheap.
constant int SPANS=6;          // stretches across the sheet
constant int EACH=20;          // threads in each
// A kick plucks the threads at one place. The bend splits in two halves that run apart and die away.
// Middle of the sheet, one edge, other edge: each feels it a moment later.
float3 pluck(constant float4 *hits,float wide,float x,float speed,float width,float life,float lag){
 float3 v=0;
 for(int i=0;i<8;i++){
  float4 k=hits[i];if(k.x>life*4.2)continue;
  float at=(k.z*1.2-.6)*wide,big=k.y*(k.w<.5?-1.:1.)*exp(-k.x/life)*smoothstep(life*4.2,life*2.8,k.x);
  float3 a=max(k.x-float3(1.,0.,2.)*lag,0.),w=width*(1.+.7*a);
  float3 l=(x-at-speed*a)/w,r=(x-at+speed*a)/w;l*=l;r*=r;
  float3 l2=1./(1.+.4*l),r2=1./(1.+.4*r);l2*=l2;r2*=r2;  // a wave with a dip on either side
  v+=big*smoothstep(0.,.05,a)*((1.-1.5*l)*l2*l2+(1.-1.5*r)*r2*r2)*.8;
 }
 return v;
}
struct Bundle {float a,mid,w,swing,ago,extra,x,edge;float3 bend;};
Bundle bundle(int b,float x,V s){
 Bundle o;float c=s.clock;o.x=x;o.bend=0;o.swing=0;o.ago=0;o.edge=0;
 if(b==0){  // the bass: near, slow and wide
  o.a=1.05*x+.20*c+.9*sin(x*.6-.09*c)+.4;
  o.mid=.16+.25*sin(x*.95+.10*c+.6)+.07*sin(x*2.1-.16*c+1.);
  o.w=.47+.16*sin(x*.8-.13*c)+.08*s.bass+.12*s.kick;
 }else if(b==1){  // the voice
  o.a=1.35*x-.25*c+.8*sin(x*.7+.11*c)+2.1;
  o.mid=-.06+.24*sin(x*.9-.12*c+2.6)+.06*sin(x*2.4+.19*c);
  o.w=.28+.11*sin(x*1.1+.17*c+2.);
 }else{  // the hats: thin, further back
  o.a=1.6*x+.31*c+1.1*sin(x*.8-.15*c)+4.;
  o.mid=-.16+.22*sin(x*.75+.13*c+4.2)+.06*sin(x*2.9-.21*c);
  o.w=.20+.09*sin(x*1.3-.2*c+1.);
 }
 return o;
}
void music(int b,thread Bundle &o,V s){
 float x=o.x,c=s.clock;
 if(b==0){
  o.swing=s.bass*.10*sin(x*1.7+.8);
  o.extra=.25*sin(x*.7+.12*c)-.08;
  o.bend=pluck(s.m->kicks,s.wide,x,1.9,.36,.62,.05);
 }else if(b==1){
  o.ago=max(0.,x+s.wide)*.17;o.edge=smoothstep(-1.,-.4,x/s.wide)*sin(x*3.1-1.2*s.t);
  o.extra=.22*sin(x*.9-.10*c+.5)+.05;
  o.bend=pluck(s.m->snares,s.wide,x,2.7,.22,.42,.02);
 }else{
  o.ago=band(s,.86,abs(x+.3)*.12);
  o.extra=.60;
 }
}
// Height, depth and light of the sheet. v: place across it, -1 ... 1, a little beyond for the loose threads.
float3 sheet(int b,Bundle o,float v,V s){
 float bend=mix(mix(o.bend.x,o.bend.y,saturate(-v)),o.bend.z,saturate(v)),c=s.clock,r=o.w*v,k;
 if(b==0){
  float z=sincos(o.a+v*1.25,k);
  float y=o.mid+r*k+.10*sin(o.a*.7+v*2.3)+o.swing*sin(s.t*5.2+v*1.1)+bend*(.36+.20*v);
  float l=.5+.5*sin(o.a+v*1.4-o.x*.8-.35*c);
  return float3(y,o.extra+r*z,l*l*l*(.85+.45*s.kick)+(.12+1.1*l)*min(abs(bend),1.));
 }
 if(b==1){
  float sing=band(s,.36+.20*v,o.ago),z=sincos(o.a+v*1.5,k);
  float y=o.mid+r*k+.06*sin(o.a*.8-v*2.6)+(sing-.3)*(.15+.09*v)*o.edge+bend*(.12-.09*v);
  float l=.5+.5*sin(o.a*1.1-v*1.7+o.x*.6-.4*c);
  return float3(y,o.extra+r*z,l*l*l*(.45+1.1*sing)+(.10+.6*l)*min(abs(bend),1.));
 }
 float z=sincos(o.a+v*1.9,k);
 float y=o.mid+r*k+.045*sin(o.a-v*3.)+(o.ago*.024+.002)*sin(o.x*17.+v*5.-s.t*21.)*(.6+.4*sin(o.x*3.1+v*2.));
 float l=.5+.5*sin(o.a*1.2+v*2.1-.5*c);
 return float3(y,o.extra+r*z,l*l*l*(.35+1.5*o.ago));
}
float3 paint(V s){
 float3 c=0;
 float thin=max(.00115,s.px*.62);
 // Far to near, so what lies in front can hide a little of what is behind.
 for(int n=0;n<3;n++){
  int b=n==0?2:n==1?0:1;
  float2 q=turn(s.uv,b==0?.20:b==1?-.24:.30);
  float dx=dfdx(q.x);
  Bundle o=bundle(b,q.x,s);
  float out=abs(q.y-o.mid)-o.w*1.14-(b==0?.80:b==1?.60:.13);
  if(out>0.)continue;
  music(b,o,s);
  float3 k[SPANS+3];float g[SPANS+3];
  for(int i=0;i<SPANS+3;i++){
   float u=(float(i)-1.)/float(SPANS)*2.-1.;  // threads lie close in the middle, loose at the rims
   k[i]=sheet(b,o,u*(.62+.52*u*u),s);g[i]=dfdx(k[i].x)/dx;
  }
  if(out>-3.*s.px)continue;  // slopes are read off the neighbouring pixel, which must have been worked out too
  float3 tint1=b==0?s.D:b==1?s.A:s.B,tint2=b==0?s.A:b==1?s.B:s.ice;
  float3 sum=0;float cover=0,glint=0,halo=0;
  for(int i=0;i<SPANS;i++){
   float3 p=k[i],e=k[i+1],r=k[i+2],w=k[i+3];
   // Where a stretch is pinched together and lit, the air around it catches a little light.
   float wide=.055+.5*abs(e.x-r.x),off=q.y-.5*(e.x+r.x);
   float k2=wide*wide/(wide*wide+off*off*.8);
   halo+=max(e.z+r.z,0.)*.0010*k2*k2/(wide*wide);
   // Only the threads that pass close by need drawing. dev: the most the curve can leave the straight line.
   float step1=r.x-e.x,dev=.148*(abs(.5*(r.x-p.x)-step1)+abs(.5*(w.x-e.x)-step1));
   float steep=max(abs(g[i+1]),abs(g[i+2])),far=max(abs(e.y),abs(r.y))+.05;
   float room=thin*(1.+6.5*smoothstep(.14,1.05,far))*7.*sqrt(1.+steep*steep)+dev;
   if(q.y<min(e.x,r.x)-room||q.y>max(e.x,r.x)+room)continue;
   int from=0,to=EACH;
   if(abs(step1)>1e-4){
    float at=(q.y-e.x)/step1,side=room/abs(step1);
    from=clamp(int(floor(clamp((at-side)*float(EACH)-.85,-1.,99.))),0,EACH);to=clamp(int(ceil(clamp((at+side)*float(EACH)+.85,-1.,99.))),0,EACH);
   }
   float3 c1=.5*(r-p),c2=p-2.5*e+2.*r-.5*w,c3=1.5*(e-r)+.5*(w-p);
   for(int j=from;j<to;j++){
    float h=hash2(float2(i*EACH+j,b*7+3)),h2=fract(h*57.31);
    float f=(float(j)+.15+.7*h)/float(EACH);
    float3 at=e+f*(c1+f*(c2+f*c3));
    float slope=mix(g[i+1],g[i+2],f),d=q.y-at.x;
    float blur=thin*(1.+6.5*smoothstep(.14,1.05,abs(at.y))),m=1./(1.+d*d/((1.+slope*slope)*blur*blur)*.55);
    float line=(m*m*m+.014*m)*thin/blur,hot=max(e.z+f*(r.z-e.z),0.);
    float power=h2*h2;power*=power;
    sum+=mix(tint1,tint2,saturate(h2*.6+.6*hot-.1))*(line*(.055+2.*hot)*(.14+2.6*power));
    glint+=line*hot*power*power*(thin*thin)/(blur*blur);
    cover+=line;
   }
  }
  // Where the threads crowd together they stay threads instead of filling in.
  sum=(sum*(b==2?1.1:1.8)+s.ice*glint*(b==2?3.:6.))/(1.+.24*cover)+tint1*halo*(b==2?.6:1.)*smoothstep(0.,-.12,out);
  c=c*(1.-.6*saturate(cover*.5))+sum;
 }
 // Bright knots stay coloured and end in a pale glint, never in a flat patch.
 float m=max(max(c.r,c.g),max(c.b,1e-4));
 return c*(1.5*(1.-exp(-.95*m))/m)+s.ice*.34*smoothstep(1.0,3.6,m);
}
#include "Drawing.h"
