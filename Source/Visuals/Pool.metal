#include "Music.h"
// Pool light: the net of light on the floor of a deep pool. No picture of a net anywhere: rays go through a moving
// surface, bend, and land. Each ray carries a patch of light that is stretched by the Jacobian of the refraction,
// so where neighbouring rays cross the patches collapse into thin bright folds. The colours bend a little differently.
#define DOTS 112000
constant int FINE=26000,SOFT=8000,HUES=4;
constant float LEAN=.26; // the floor tips away from us a little
struct Bend {float2 g;float3 h;float lit;}; // slope, second derivatives xx yy xy (both already times the depth), and extra light
void sea(V s,float2 q,float t,thread Bend &o){
 float bass=s.bass,mid=s.mid,air=s.treble;
 for(int i=0;i<14;i++){
  float f=float(i),k=4.6*pow(1.125,f)+.7*sin(f*4.7),a=f*2.399+.5*sin(f*1.3);
  float2 d=float2(cos(a),sin(a));
  float c=i<4?.26+.10*bass:i<9?.24+.17*mid:.13+.24*air;
  float ph=k*dot(q,d)+t*sqrt(k)*.55+f*1.9;
  float sn=sin(ph),cs=cos(ph);
  o.g-=d*(c/k)*sn;o.h-=float3(d.x*d.x,d.y*d.y,d.x*d.y)*c*cs;
 }
}
// A pressure wave that leaves one point, so light bunches up along a travelling arc.
void ringed(float2 q,float2 at,float R,float w,float a,thread Bend &o){
 float2 d=q-at;float r=max(length(d),.004);d/=r;float x=(r-R)/w,y=(r+R)/w;if(abs(x)>3.2)return;
 // Its mirror image across the middle keeps the surface smooth there.
 float e=a*exp(-x*x),f=a*exp(-y*y),h1=-2./w*(x*e+y*f),h2=((4.*x*x-2.)*e+(4.*y*y-2.)*f)/(w*w),u=h1/r;
 o.lit+=(e+f)/(w*w);o.g+=d*h1;o.h+=float3(d.x*d.x,d.y*d.y,d.x*d.y)*(h2-u)+float3(u,u,0);
}
// The body colour without the grey that mixing leaves in it.
float3 rich(float3 c){float m=max(max(c.r,c.g),max(c.b,.01));return pow(c/m,float3(1.5))*m;}
Dot mote(uint i,V s){
 int layer=min(int(i)/FINE,HUES),n=layer<HUES?FINE:SOFT,j=int(i)-FINE*layer;
 Dot o=Dot{0,0,0,0,0};if(j>=n)return o;
 float2 ext=float2(s.wide*2.+.5,2.5);
 int nx=int(sqrt(float(n)*ext.x/ext.y));float d=ext.x/float(nx);
 int row=j/nx;float2 v=(float2(float(j%nx)+(row&1?.75:.25),float(row)+.5)*d)-ext*.5;
 if(v.y>ext.y*.5)return o;
 float down=1./(1.+LEAN*v.y);float2 q=v*down;
 float2x2 T=float2x2(float2(down,0),float2(0,down)-v*LEAN*down*down);
 float t=s.clock;Bend b;b.g=0;b.h=0;b.lit=0;
 sea(s,layer<HUES?q:q*.75+7.,layer<HUES?t:t*.8,b);
 for(int k=0;k<8;k++){
  float4 e=s.m->kicks[k];
  if(e.x<2.4)ringed(q,float2((e.z*2.-1.)*s.wide*.65,(e.w*2.-1.)*.6),.04+1.5*e.x,.17+.05*e.x,.050*e.y*smoothstep(0.,.05,e.x)*exp(-e.x*1.1)*(1.-smoothstep(1.5,2.4,e.x)),b);
  e=s.m->snares[k];
  if(e.x<1.4)ringed(q,float2((e.w*2.-1.)*s.wide*.85,(e.z*2.-1.)*.8),.02+.8*e.x,.085+.04*e.x,.0085*e.y*smoothstep(0.,.035,e.x)*exp(-e.x*2.)*(1.-smoothstep(.8,1.4,e.x)),b);
 }
 float bendy=layer<HUES?1.+.028*float(layer):1.5;
 float2x2 J=float2x2(float2(1.+b.h.x*bendy,b.h.z*bendy),float2(b.h.z*bendy,1.+b.h.y*bendy));
 float2 p=q+b.g*bendy;float up=1./max(1.-LEAN*p.y,.3);
 float2x2 F=float2x2(float2(up,0),float2(0,up)+p*LEAN*up*up);
 // How the patch around this ray is stretched.
 J=F*J*T;
 float2 X=J[0],Y=J[1];float blur=layer<HUES?s.px*.9:.032,size=1.12*d,z=blur*blur/(size*size);
 float xx=X.x*X.x+Y.x*Y.x+z,yy=X.y*X.y+Y.y*Y.y+z,xy=X.x*X.y+Y.x*Y.y;
 // Smeared a little towards the next colour, so the four of them read as one spectrum.
 if(layer<HUES){float2 v=F*b.g*(.024/size);xx+=v.x*v.x;yy+=v.y*v.y;xy+=v.x*v.y;}
 float m=.5*(xx+yy),r=sqrt(max(.25*(xx-yy)*(xx-yy)+xy*xy,1e-9));
 o.at=p*up;o.size=size*float2(sqrt(m+r),sqrt(max(m-r,1e-7)));o.angle=.5*atan2(2.*xy,xx-yy);
 float tight=size*size/(o.size.x*o.size.y);
 // Open water between the folds stays dark, and only the folds show the other colours.
 float keep=tight/(tight+1.3)*(layer==0||layer==HUES?smoothstep(.25,.6,tight):smoothstep(.8,1.8,tight)),hot=tight/(tight+6.);
 float place=mix(.35,1.,smoothstep(-.45,.5,swirl(q*.75+float2(t*.05,-t*.03))));
 float3 tone=layer==0?s.A*1.5:layer==1?mix(s.A,s.ice,.50)*1.8*hot:layer==2?mix(s.A,s.B,.7)*1.9*hot:layer==3?s.B*2.2*hot:rich(s.D)*1.4;
 o.color=tone*tight*keep*place*(1.+.30*min(b.lit,2.5))*(layer<HUES?.102:.085);
 return o;
}
float3 paint(V s){
 return mix(s.D,s.A,.4)*(.014+.032*smoothstep(-.6,.8,swirl(s.uv*.6+float2(s.clock*.04,3.))));
}
#include "Drawing.h"
