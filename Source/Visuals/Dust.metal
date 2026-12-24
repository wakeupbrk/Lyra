#include "Music.h"
// Gold dust: thin sheets of metallic powder, folding in black space.
#define DOTS 240000
#define LONG 2.2
float3 rnd(uint i,uint k){
 uint3 v=uint3(i,k,i^0x9e3779b9u)*1664525u+1013904223u;
 v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;v^=v>>16u;v.x+=v.y*v.z;v.y+=v.z*v.x;v.z+=v.x*v.y;
 return float3(v>>8u)/16777216.;
}
float3 spin(float3 p,float a,float b,float c){p.xz=turn(p.xz,a);p.yz=turn(p.yz,b);p.xy=turn(p.xy,c);return p;}
float2 struck(float4 kick){return float2((kick.z*2.-1.)*1.05,(kick.w*2.-1.)*.45);}
constant float speed=4.2;
// The sheet: q runs along and across it. Returns a place in space.
float3 sheet(float2 q,float k,V s){
 float t=s.clock,a=q.x,b=q.y;
 float w=1.05*sin(a*1.05+t*.21+k*2.1)+.45*sin(a*2.3-b*1.1-t*.17+k*4.);
 float h=.42*sin(a*1.6+b*1.3+w+t*.23+k)+.20*sin(a*3.1-b*2.4+1.4*w-t*.31+k*3.)+.07*sin(a*6.3+b*3.7+2.*w+t*.37);
 h*=1.+.20*s.bass+.12*s.kick;
 float bend=.12+.24*s.mid;
 float3 p=float3(a*1.25+.26*sin(b*2.2+w*1.3+t*.19+k),
  b*.52+.30*sin(a*1.35-t*.15+k*1.7)+bend*sin(a*2.4+b*1.5+t*.29+k*5.),h);
 for(int i=0;i<8;i++){
  float4 c=s.m->kicks[i];if(c.x>2.)continue;
  // Struck like a drum skin: a dent that springs back, with rings running out from it.
  float r=length((q-struck(c))*float2(1.,.8)),late=c.x-r/speed;if(late<=0.)continue;
  p.z-=.74*c.y*sin(late*13.)*exp(-late*4.6)*smoothstep(0.,.03,late)/(1.+r*.9)*smoothstep(2.,1.,c.x);
 }
 return p;
}
Dot mote(uint i,V s){
 Dot d;d.at=0;d.size=0;d.angle=0;d.color=0;d.hard=0;
 float3 r=rnd(i,1),j=rnd(i,2),g=rnd(i,3);
 // Of every 50: 20 soft specks, the powder too fine to see, which give the sheets their body, and 30 grains.
 // Each kind is strewn evenly over its own sheet, not at random: that makes silk instead of noise.
 uint block=i/50u,m0=i%50u;bool veil=m0<20u;uint n0=veil?m0:m0-20u,all=veil?20u:30u;
 uint c0=all/2u,c1=all*3u/10u,c2=all-c0-c1;
 float k=n0<c0?0.:n0<c0+c1?1.:2.;
 uint id=k<.5?block*c0+n0:k<1.5?block*c1+n0-c0:block*c2+n0-c0-c1;
 float2 even=float2(id*3242174889u,id*2447445414u)/4294967296.;
 float along=fract(even.x+(r.x-.5)*.003+s.clock*(.006+.002*k)),across=even.y+(r.y-.5)*.003;
 float2 q=float2((along*2.-1.)*LONG,across*2.-1.);
 float3 p=sheet(q,k,s),p1=sheet(q+float2(.02,0),k,s),n=normalize(cross(p1-p,sheet(q+float2(0,.02),k,s)-p));
 float hit=0;
 // The wave lights the grains it passes and throws them; a few fly high, then all settle back.
 for(int c=0;c<8;c++){
  float4 e=s.m->kicks[c];if(e.x>2.)continue;
  float late=e.x-length((q-struck(e))*float2(1.,.8))/speed;if(late<=0.)continue;
  hit+=e.y*smoothstep(0.,.03,late)*exp(-late*6.)*exp(-e.x*.9);
  if(!veil)p+=n*sign(j.z-.35)*e.y*(1.7*pow(j.x,5.)+.07*j.y)*late*3.4*exp(-late*3.4)*smoothstep(2.,1.2,e.x);
 }
 if(!veil)p+=n*(g.x-.5)*.012;
 float3 shift=float3(0,(k-1.)*.42,(k-1.)*.55);p+=shift;p1+=shift;
 float ends=smoothstep(0.,.10,along)*smoothstep(1.,.90,along)*smoothstep(1.,.70,abs(q.y));
 float a=.35*sin(s.clock*.031+.6)+.15,b=1.02+.22*sin(s.clock*.043),c=-.30+.10*sin(s.clock*.027);
 p=spin(p,a,b,c);p1=spin(p1,a,b,c);n=spin(n,a,b,c);
 float z=2.7+p.z;if(z<.35)return d;
 float f=2.35/z;
 d.at=p.xy*f*float2(s.wide/1.78,1.);
 float blur=max(0.,abs(z-2.55)*.010*f-.002);
 // Metal flakes: each lies almost flat on the sheet and mirrors the lamps.
 float3 m=normalize(n+(rnd(i,4)-.5)*(veil?.10:.60));if(m.z>0.)m=-m;
 float3 L=normalize(float3(-.5,-.7,-.55)),H=normalize(L+float3(0,0,-1)),H2=normalize(float3(.8,.25,-.5)+float3(0,0,-1));
 float lit=saturate(dot(m,L)),spec=pow(saturate(dot(m,H)),veil?14.:34.),spec2=pow(saturate(dot(m,H2)),veil?10.:24.);
 float3 tone=k<.5?mix(s.A,s.B,smoothstep(-.6,.7,q.y+.5*sin(q.x*1.3))):k<1.5?mix(s.D,s.A,.4+.4*sin(q.x*1.1+1.)):mix(s.B,s.A,.3);
 float strand=line(across*70.+k*31.,k)*.65+line(across*190.+k*7.,k+9.)*.35;strand=.22+1.9*strand*strand;
 float3 light=tone*(.06+.50*lit*lit+1.3*spec)+mix(tone,s.B,.6)*spec2*.6;
 float far=1.25*ends*smoothstep(4.6,2.2,z)*(1.+2.2*hit);
 if(veil){
  // Brushed along the sheet, just long enough to meet the next one.
  float2 go=(p1.xy*(2.35/max(2.7+p1.z,.35))-p.xy*f)*float2(s.wide/1.78,1.);
  float gap=2.*LONG/sqrt(float(DOTS)*.4*(k<.5?.5:k<1.5?.3:.2))/.02;
  float2 size=float2(max(length(go)*gap*1.05,s.px*1.3),s.px*1.3)+blur;
  d.size=size;d.angle=atan2(go.y,go.x);
  d.color=light*strand*far*min(6.*s.px*s.px/(size.x*size.y),1.);
  return d;
 }
 // Out of focus, a grain is spread over its circle.
 float turnby=g.y*6.283;d.at+=float2(cos(turnby),sin(turnby))*sqrt(g.z)*blur;
 d.size=s.px*(.80+.55*pow(j.y,6.))*(.6+.4*f);
 float glint=pow(.5+.5*sin(s.t*(1.5+3.*j.z)+j.x*80.),24.)*step(.90-.10*s.hat,g.x);
 light+=s.ice*(glint*(1.2+2.5*s.hat)*(.25+lit)+spec*step(.93,j.y)*2.);
 d.color=light*strand*far*5.4;
 return d;
}
float3 paint(V s){return 0;}
#include "Drawing.h"
