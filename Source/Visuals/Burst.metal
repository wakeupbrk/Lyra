#include "Music.h"
// Ink burst: jets of pigment shot into black water by the kicks.
#define FLUID
#define EDDY .0;u+=thick(vel,v.uv,u)
#define CALM calm(s)
#define FADE fade(s,vel)
#define inject(s) pour(s,vel)
#define VIEW .43 // the outermost edge of the pool stays out of sight
// Dye: x lead, y light, z body colour, w black ink that cuts dark threads between them.
// Thickness of the liquid: evens out the smallest eddies, so the ink stays silky.
float2 thick(texture2d<float> vel,float2 uv,float2 u){
 float2 e=1.5/float2(vel.get_width(),vel.get_height()),a=0;
 for(int i=0;i<4;i++)a+=vel.sample(smoothly,uv+e*(float2(i&1,i>>1)*2.-1.)).xy;
 return (a*.25-u)*.22;
}
// The whole pool surges with a kick and eases off after it. Everything already in the water moves with the beat.
float surge(V s,float ago){
 float e=.50;
 for(int i=0;i<8;i++){float4 k=s.m->kicks[i];float a=k.x-ago;if(a>0.&&a<2.)e+=1.25*k.y*smoothstep(0.,.04,a)*exp(-a/.24);}
 return e;
}
float calm(V s){return .982*clamp(surge(s,0.)/surge(s,1./60.),.8,1.35);}
// How much of the picture is covered, 0...1. Keeps the pool from emptying or filling up.
float full(V s){
 float v=0;
 for(int i=0;i<24;i++){float4 d=s.dye.sample(smoothly,(float2(i%6,i/6)+.5)/float2(6,4));v+=smoothstep(.04,.25,d.x+d.y+d.z);}
 return v/24.;
}
// What is here now, before the new ink: the dye where it has just come from.
float4 come(V s,texture2d<float> vel){
 float2 st=s.p*.5+.5,k=float2(.5/s.wide,.5)/60.,b=vel.sample(smoothly,st-vel.sample(smoothly,st).xy*k*.5).xy;
 return s.dye.sample(smoothly,st-b*k);
}
float4 fade(V s,texture2d<float> vel){
 float4 d=come(s,vel);float t=d.x+d.y+d.z;
 return float4(float3(1.-.0045*smoothstep(.25,.75,full(s))-.0030*smoothstep(.8,2.2,t)),.9975);
}
// Where a kick at time t0 fires from, and which way.
void nozzle(float4 k,float t0,float wide,thread float2 &at,thread float2 &dir){
 float a=t0*.37+6.283*k.z;
 at=float2(wide*.60*sin(t0*.23+k.z*5.),.55*cos(t0*.31+k.w*4.+1.));
 // Aim across the middle, never straight out of the picture.
 float2 to=-at+float2(.5*cos(a),.45*sin(a*1.3));
 dir=turn(normalize(to+1e-3),(k.w-.5)*1.5);
}
float shove(float age,float life){return smoothstep(0.,.03,age)*exp(-age/life);}
float2 push(V s){
 float2 f=0;
 for(int i=0;i<8;i++){
  float4 k=s.m->kicks[i];if(k.x>1.)continue;
  float2 at,dir;nozzle(k,s.t-k.x,s.wide,at,dir);
  float r=length(s.uv-at);
  f+=dir*k.y*(17.*bell(r/.15)+5.*bell(r/.5))*shove(k.x,.13);
 }
 for(int i=0;i<8;i++){
  float4 k=s.m->snares[i];if(k.x>1.)continue;
  float2 at,dir;nozzle(float4(k.xy,k.w,k.z),s.t-k.x+40.,s.wide,at,dir);
  f+=dir*30.*k.y*bell(length(s.uv-at)/.06)*shove(k.x,.09);
 }
 // The voice stirs the whole pool.
 float2 q=s.uv*.9;float c=s.clock*.10,e=.05;
 float h=swirl(q+float2(c,-c*.7)),x=swirl(q+float2(e,0)+float2(c,-c*.7)),y=swirl(q+float2(0,e)+float2(c,-c*.7));
 f+=float2(y-h,h-x)/e*(.22+.75*s.mid);
 return f;
}
// One frame of ink is laid along the way it has already flown, so fast jets stay smooth.
float4 pour(V s,texture2d<float> vel){
 float4 f=0;float2 v=vel.sample(smoothly,s.p*.5+.5).xy/60.;
 for(int i=0;i<16;i++){
  bool clap=i>7;float4 k=clap?s.m->snares[i-8]:s.m->kicks[i];if(k.x>.8)continue;
  float2 at,dir;nozzle(clap?float4(k.xy,k.w,k.z):k,s.t-k.x+(clap?40.:0.),s.wide,at,dir);
  // Swells open, then closes to a thread.
  float open=smoothstep(0.,.04,k.x)*(clap?smoothstep(.32,.08,k.x):smoothstep(.62,.14,k.x));if(open<=0.)continue;
  float r=(clap?.030:.125)*(.35+.65*open);
  if(length(s.uv-at-v*.5)>r*2.6+length(v))continue;
  float h=fract(k.z*7.3+k.w*3.1);float4 sum=0;
  float2 go=s.uv,hop=v/8.;
  for(int j=0;j<8;j++){
   float2 q=go-hop*.5-at;go-=hop;hop=vel.sample(smoothly,float2(go.x/s.wide,go.y)*.5+.5).xy/480.;
   q=float2(dot(q,dir),dot(q,float2(-dir.y,dir.x)))/r;
   // Several colours leave the nozzle side by side, so the folds have layers.
   float lane=clap?.5:q.y*.85+.33*sin(q.y*2.3+k.z*40.)+k.w*6.,n=floor(lane),x=lane-n,m=fract(h+n*.381);
   float3 ink=m<.45?float3(1,0,0):m<.74?float3(0,1,0):float3(0,0,1);
   float cut=clap?1.:smoothstep(.0,.09,x)*smoothstep(1.,.91,x);
   sum+=float4(ink*cut,.8*(1.-cut))*bell(length(q));
  }
  f+=sum/8.*(clap?44.:36.)*sqrt(k.y)*smoothstep(0.,.25,open);
 }
 // Two fine pipettes that never stop: they draw slow ribbons when there is little else in the water.
 float all=full(s),thin=smoothstep(.45,.10,all);
 for(int i=0;i<2;i++){
  float c=s.clock*.33+float(i)*17.;
  float2 at=float2(s.wide*.72*sin(c*.83+float(i)*2.1),.62*sin(c*1.17+.6*sin(c*.5)));
  f.xyz+=(i==0?float3(0,1,0):float3(.9,0,.1))*9.*thin*bell(length(s.uv-at)/(.030+.030*s.mid));
 }
 // Never pour into what is already full; pour more while the pool is empty.
 float4 d=come(s,vel);
 return f*smoothstep(2.4,1.,d.x+d.y+d.z)*mix(2.2,.8,smoothstep(.2,.6,all));
}
float4 body(V s,float2 uv){return s.dye.sample(smoothly,float2(uv.x/s.wide,uv.y)*VIEW+.5);}
float high(V s,float2 uv){float4 d=body(s,uv);return (1.-exp(-2.0*(d.x+d.y+d.z)))*(1.-.5*smoothstep(0.,.5,d.w));}
float2 slope(V s,float e){
 return float2(high(s,s.uv+float2(e,0))-high(s,s.uv-float2(e,0)),high(s,s.uv+float2(0,e))-high(s,s.uv-float2(0,e)))/(2.*e);
}
float3 paint(V s){
 float4 d=body(s,s.uv);
 float t=d.x+d.y+d.z,h=1.-exp(-2.0*t);
 float2 g=slope(s,s.px*1.5)*.026+slope(s,s.px*6.)*.060+slope(s,s.px*22.)*.16;
 float3 n=normalize(float3(-g,1.));
 float3 w=pow(d.xyz/max(t,1e-3),float3(3.));w/=w.x+w.y+w.z+1e-4;
 float3 col=s.A*w.x+mix(s.B,s.ice,.1)*w.y+s.D*w.z;
 float cover=smoothstep(.06,.30,h);
 float3 l=normalize(float3(-.45,-.65,.50));
 float dif=saturate(dot(n,l)*.85+.15);dif*=dif;
 // Wet: a hot thin glint along every roll that faces the lamp, and a long strip light from the other side.
 float3 r=reflect(float3(0,0,-1),n),m=normalize(l+float3(0,0,1));
 float hot=pow(saturate(dot(n,m)),90.)*smoothstep(.10,.5,length(g));
 float strip=panel(r,normalize(float3(.75,.30,.50)),float2(.10,.55),.14);
 float black=smoothstep(.08,.5,d.w/(t+.15));
 float3 c=col*cover*(.07+1.9*dif)*(.28+.72*h)*(1.-.85*black);
 c+=(mix(col,s.ice,.75)*hot*.62+mix(col,s.B,.5)*strip*.30)*cover*(.3+.7*h)*(1.-.6*black);
 return c;
}
#include "Drawing.h"
