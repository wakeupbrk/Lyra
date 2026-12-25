#include "Music.h"
// Cymatics: a sheet of water on a shaking plate, seen from above, lit by a ring of small coloured lamps.
// Real standing waves: a few plane waves of one length crossing at even angles.
// Adds up n directions of one length k. x, y: slope, z: height, -1...1.
float3 standing(float2 q,float t,float k,int n,float turned,float seed,float go){
 float3 o=0;
 for(int i=0;i<n;i++){
  float f=float(i),an=turned+M_PI_F*f/float(n)+.015*sin(seed*7.+f*2.3);
  float2 d=float2(cos(an),sin(an)),e=float2(-d.y,d.x);
  // Never quite even: every wave bends a little, and is stronger in some places than in others.
  float x=dot(q,d),y=dot(q,e),b=y*1.1+seed+f*1.7+t*.10;
  float p=x*k+.26*sin(b)+go*sin(t*(.23+.03*f)+f*2.1+seed),live=.84+.16*sin(y*.8+x*.7+seed*5.+f*4.+t*.15);
  o+=live*float3(-(d*k+e*.29*cos(b))*sin(p),cos(p));
 }
 return o/float(n);
}
float slow(V s,float x){return .34*band(s,x)+.26*band(s,x,.07)+.22*band(s,x,.16)+.18*band(s,x,.30);}
// The body colour without the grey that mixing leaves in it.
float3 rich(float3 c){float m=max(max(c.r,c.g),max(c.b,.01));return pow(c/m,float3(1.5))*m;}
bool i7(float f){return fract(floor(f)*.5)<.25;}
// The lamps hang almost straight above, so they show in every crest, ridge and hollow: one colour on each side.
float3 lamps(V s,float2 g,float h,float w){
 float3 D=rich(s.D),low=mix(D,s.A,.08),c=0;float r=length(g);float2 n=g/max(r,1e-3);
 float a=smoothstep(-.6,.8,dot(n,float2(-.55,-.835))),b=smoothstep(-.6,.8,dot(n,float2(.80,.60)));
 float top=smoothstep(-.75,.45,h);
 float z=.030+w,k=.030/z,ring=bell((r-.112)/z)*k,in=smoothstep(.16,.03,r);
 c+=(mix(low*.9,s.A,top)*a+mix(low*.7,s.B*.85,top)*b)*ring*(.40+.60*top);
 c+=mix(D,s.A,top)*in*.10;
 // Small and hot.
 for(int i=0;i<5;i++){
  float f=float(i)*1.2566+.5;float2 d=g-float2(cos(f),sin(f))*.110;float y=.020+w;
  c+=mix(i%2==0?s.A:s.B,s.ice,.75)*exp(-dot(d,d)/(y*y))*(.020*.020)/(y*y)*(.35+1.25*top)*(i<2?.9:1.7);
 }
 // A second, wider ring of weaker lamps: fine sparks on the steep flanks of the waves.
 float f=atan2(g.y,g.x)*7./(2.*M_PI_F),q=fract(f)-.5;float2 e=float2((r-.29),q*r*.9);float y=.017+w;
 c+=mix(i7(f)?s.A:s.B,s.ice,.4)*exp(-dot(e*e,float2(1.,.28))/(y*y))*(.017*.017)/(y*y)*(.25+.75*top)*.75;
 // The dim room to one side gives the slopes their roundness.
 float side=dot(g,float2(.62,-.78));
 c+=low*smoothstep(.08,.75,side)*.13*smoothstep(-1.,.6,h)+D*smoothstep(.10,.8,-side)*.07;
 return c;
}
float3 paint(V s){
 float t=s.clock;
 float2 q=s.uv;
 q+=.06*float2(sin(q.y*1.7+t*.09),sin(q.x*1.5-t*.08));
 // A kick runs through the sheet: the water is carried along and leans as the wave passes, then settles.
 float push=0;float2 tilt=0;
 for(int i=0;i<8;i++){
  float4 k=s.m->kicks[i];if(k.x>2.4)continue;
  float2 at=float2((k.z*2.-1.)*s.wide*.5,(k.w*2.-1.)*.45),d=s.uv-at;float r=length(d);d/=max(r,.06);
  float on=smoothstep(0.,.04,k.x)*(1.-smoothstep(1.4,2.4,k.x)),late=max(k.x-r*.20,0.);
  push+=k.y*on*smoothstep(0.,.035,late)*exp(-late/.30);
  float x=(r-2.7*k.x-.05)/.34,e=exp(-x*x)*exp(-k.x*1.5)*on*k.y*smoothstep(0.,.25,r);
  tilt+=d*e*.34*sin(x*2.6);q-=d*e*.115*cos(x*2.6);
 }
 // The pattern goes from one symmetry to the next, slowly.
 float x=t*.085,f=fract(x);int now=int(floor(x))%4;f=smoothstep(.25,.95,f);
 const int ways[4]={3,5,4,6};const float fine[4]={12.5,15.,14.,16.};
 float bass=slow(s,.08),low=slow(s,.24),voice=slow(s,.42),high=slow(s,.60),air=slow(s,.88);
 float2 g=0;float h=0;
 float2 o=q-float2(.62+.1*sin(t*.03),-.30);
 // The bass: large slow cells that lift and flatten everything finer.
 float3 L=standing(o,t,3.9,3,1.1-t*.012,9.,1.2);
 for(int i=0;i<2;i++){
  int j=(now+i)%4;float m=i==0?cos(f*M_PI_F*.5):sin(f*M_PI_F*.5);
  if(m<.01)continue;
  float k=fine[j],an=.2+float(j)*.9+t*.010,z=float(j)+1.,n=1.7*sqrt(float(ways[j]));
  float3 B=standing(o,t,k,ways[j],an,z,.45);
  float3 M=standing(o,t,k*2.,ways[j],an,z+.3,.9);
  g+=m*n*(B.xy*(.0182+.0015*low+.0015*bass)+M.xy*(.0003+.0010*voice+.0004*high));
  h+=m*n*.5*(B.z+.35*M.z);
 }
 g*=.78+.40*smoothstep(-.45,.7,L.z);
 g/=1.+.50*min(push,1.3);
 g+=L.xy*(.010+.016*bass)+tilt;
 g+=standing(o,t*1.7,55.,3,.5,2.6,1.3).xy*.0018*air;
 float w=length(fwidth(g))*.35;
 return lamps(s,g,h,w)*1.2*(1.+.30*push);
}
#include "Drawing.h"
