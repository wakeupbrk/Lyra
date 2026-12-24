#include "Music.h"
// Ferrofluid: black magnetic liquid. The bass pulls spikes out of it, every kick sends a swell outward.
struct Pull {float2 rings[8];int n;float base,rest,t,top,hat,swell,late;texture2d<float> past;};
constant float K=17.,FLANK=.43,TALL=.88;
float bump(float d){float w=saturate(1.-d*d*.27);return w*w*w*w;} // like bell(), but cheap
// How strongly the magnet pulls here: 0 smooth pool ... about 1 tall spikes.
float tug(float2 q,thread const Pull &g){
 float r=length(q*float2(.74,1.));
 float a=g.base*exp(-r*r*.75)+g.rest*(.5+.5*exp(-r*r*.12));
 for(int i=0;i<g.n;i++){
  float2 k=g.rings[i];float d=(r-k.x)/(.36+.10*k.x);
  a+=k.y*(bump(d)-.42*bump(d+1.7)*saturate(k.x*1.5-.1)); // a crest with a dip behind it
 }
 // The melody runs through the outer ones, a little later the further out; hats make them shiver.
 float out=smoothstep(.55,1.7,r);
 if(out>0.)a+=out*(.24*g.past.sample(smoothly,float2(.44,(r*18.+g.late+.5)/512.),level(0)).r+.10*g.hat*(.5+.5*sin(q.x*7.+q.y*3.-g.t*5.)*sin(q.y*8.-q.x*2.+g.t*4.)));
 a=.006+.5*(a+sqrt(a*a+.002));
 a*=1.-.7*smoothstep(2.8,5.,r);
 return a*(.88+.20*sin(q.x*2.3+g.t*.5)*sin(q.y*2.9-g.t*.4+1.));
}
// What changes slowly from place to place: the pull, the height of the pool, and where we are among the spikes.
float fold(float x){return sin(x+.62*sin(x+.5));}
float4 calm(float3 p,float a,float t,float swell){
 float2 q=p.xz*(1.-.24*max(p.y,0.)),w=q; // the outer spikes lean away from the middle
 float2 v=q+.30*float2(sin(q.y*1.5+t*.23),sin(q.x*1.3-t*.19));
 float pool=swell*(.62*fold(v.x*1.5+v.y*2.0+1.1*sin(v.x*1.1-v.y*.6+t*.2)+t*.24)+.26*fold(v.y*4.4-v.x*2.1+1.5*sin(v.x*1.6-t*.17)-t*.30));
 w+=.09*float2(sin(q.y*1.7+t*.21),sin(q.x*1.5-t*.17+2.));
 w*=1.+.09*(1.-exp(-dot(q,q)*.35));
 return float4(a,pool,turn(w,.2+.05*sin(t*.06)));
}
// Height above the liquid (x), and how far sideways the nearest flank is (y).
float2 skin(float y,float4 m){
 float2 w=m.zw*K;
 float c=3.-cos(w.x)-cos(.5*w.x+.8660254*w.y)-cos(.5*w.x-.8660254*w.y);
 float e=mix(2.2,.030,smoothstep(.0,.40,m.x)),l=sqrt(max(c,0.)+e)-sqrt(e),v=max(1.-FLANK*l,0.);
 float tall=max(m.x*TALL*smoothstep(.03,.30,m.x),.0015),h=y-m.y+tall*.10,u=max(h/tall,0.);
 return float2(h-tall*v*sqrt(v),(l-(1.-pow(min(u,60.),.6667))/FLANK)/(K*.88));
}
float dist(float y,float4 m){float2 d=skin(y,m);return d.x<=0.||d.y<=0.?min(d.x,0.):d.x*d.y/length(d);}
struct Lamps {float3 left,right,back,over,thin,rim;};
// A softbox: crisp edge, brighter towards one end, as in a photograph.
float box(float3 r,float3 n,float2 size,float soft,float fall){
 float d=dot(r,n);if(d<=.03)return 0;
 float3 x=normalize(cross(float3(0,1,.001),n)),y=cross(n,x);
 float2 at=float2(dot(r,x),dot(r,y))/d,q=abs(at)-size;
 float g=saturate(.5+.5*at.y/size.y);g=.30+.70*(g*g*1.6-g*.6);
 return smoothstep(soft,-soft,max(q.x,q.y))*mix(1.,max(g,0.),fall)*smoothstep(.03,.2,d);
}
// A long light with one crisp hot edge that dies away softly behind it.
float2 sheet(float3 r,float3 n,float tilt,float wide,float soft,float fall){
 float d=dot(r,n);if(d<=.03)return 0;
 float3 x=normalize(cross(float3(0,1,.001),n)),y=cross(n,x);
 float2 at=turn(float2(dot(r,x),dot(r,y))/d,tilt);
 float on=smoothstep(-soft,soft,at.y)*smoothstep(wide,wide*.35,abs(at.x))*smoothstep(.03,.25,d);
 return float2(on*exp(-max(at.y,0.)*fall),on*exp(-max(at.y,0.)*fall*9.));
}
float3 hot(float3 c,float3 ice,float v){return c*v*1.5+ice*.75*v*v*v;}
float3 studio(float3 r,V s,thread const Lamps &l,float soft,float2 g){
 float3 c=mix(s.D,s.A,.4)*.05*smoothstep(-.3,.9,r.y);
 c+=hot(s.A,s.ice,box(r,l.left,float2(.30,1.15),soft,.85)*1.25*g.x);
 c+=hot(s.B,s.ice,box(r,l.right,float2(.20,1.15),soft,.80)*1.0*g.x);
 float2 e=sheet(r,l.back,.16,2.2,soft,g.y);
 c+=mix(s.D,s.A,.15)*e.x*1.05+mix(s.D,s.B,.6)*e.y*.55;
 e=sheet(r,l.over,-.22,2.6,soft,g.y*.9);
 c=max(c,s.A*e.x*.85+mix(s.A,s.ice,.6)*e.y*.65);
 e=sheet(r,l.thin,.10,2.4,soft,g.y*1.4);
 c=max(c,(mix(s.B,s.A,.2)*e.x*.45+s.ice*e.y*.35)*g.x*g.x);
 c+=s.ice*box(r,l.rim,float2(.035,.9),soft,.3)*1.5*g.x;
 return c;
}
float3 paint(V s){
 Pull g;g.n=0;g.hat=s.hat;g.past=s.past;g.late=s.m->hit.w;g.t=s.clock;
 g.base=.02+.40*s.bass;g.rest=.22*smoothstep(.25,.85,s.level)*(.35+.65*s.bass);
 g.swell=mix(.17,.045,smoothstep(.2,.7,s.level));
 float most=g.base+g.rest;
 for(int i=0;i<8;i++){
  float4 k=s.m->kicks[i];float v=k.y*smoothstep(0.,.045,k.x)*exp(-k.x/.62)*smoothstep(2.3,1.6,k.x);
  if(v<.012)continue;v-=.012;
  g.rings[g.n++]=float2(1.75*k.x,v*.86);most+=v*.55;
 }
 most+=.12;g.top=g.swell*.85+.02+TALL*.95*most;
 float3 ro=float3(0,2.25,-2.35),at=float3(0,.16,.13);
 float3 f=normalize(at-ro),x=normalize(cross(float3(0,1,0),f)),y=cross(f,x);
 float3 rd=normalize(f*2.35+x*s.uv.x-y*s.uv.y);
 float z0=(g.top-ro.y)/rd.y,end=(-.10-g.swell-ro.y)/rd.y,z=z0,dz=3./(end-z0);
 // Four careful looks along the ray, and a smooth curve through them.
 float4 k0,k1,k2,k3;
 {float3 p=ro+rd*z0,o=rd/dz;k0=calm(p,tug(p.xz,g),g.t,g.swell);p+=o;k1=calm(p,tug(p.xz,g),g.t,g.swell);p+=o;k2=calm(p,tug(p.xz,g),g.t,g.swell);p+=o;k3=calm(p,tug(p.xz,g),g.t,g.swell);}
 float4 d1=k1-k0,d2=k2-2.*k1+k0,d3=k3-3.*k2+3.*k1-k0;
 float4 c1=d1-.5*d2+d3/3.,c2=.5*d2-.5*d3,c3=d3/6.,m;
 // The pull bends faster than the rest, so it gets nine looks.
 float as[11];for(int i=0;i<11;i++){int k=clamp(i-1,0,8);as[i]=k==0?k0.x:k==8?k3.x:tug((ro+rd*mix(z0,end,float(k)/8.)).xz,g);}
 float last=1.,edge=1.,d=0;  // edge: how closely the ray slipped past a spike, in pixels, to soften its outline
 for(int i=0;i<40;i++){
  float j=(z-z0)*dz;m=k0+j*(c1+j*(c2+j*c3));
  {float u=clamp(j*8./3.,0.,7.999);int i=int(u);u-=float(i);float a=as[i],b=as[i+1],c=as[i+2],d=as[i+3];
   m.x=max(b+.5*u*(c-a+u*(2.*a-5.*b+4.*c-d+u*(3.*(b-c)+d-a))),.01);}
  d=dist(ro.y+rd.y*z,m);
  if(d<.0005*z||z>end)break;
  float w=d/(.00105*z);if(w>last)edge=min(edge,last);last=w;
  z+=d*.92;
 }
 float3 p=ro+rd*z;float a=m.x;
 float2 o=float2(1,-1)*.0010*z;
 #define F(v) skin((p+v).y,calm(p+v,a,g.t,g.swell)).x
 float3 n=normalize(o.xyy*F(o.xyy)+o.yyx*F(o.yyx)+o.yxy*F(o.yxy)+o.xxx*F(o.xxx));
 float3 r=reflect(rd,n);
 float face=saturate(-dot(rd,n)),fres=.34+.66*pow(1.-face,4.);
 Lamps l;float w1=.30*sin(s.clock*.17),w2=.28*sin(s.clock*.13+2.);
 l.left=normalize(float3(-1.,.34,-.20+w1));l.right=normalize(float3(1.,.36,-.05+w2));
 l.back=normalize(float3(w2,.66,1.));l.over=normalize(float3(-.2+w1,1.,.46));l.thin=normalize(float3(.2+w2,1.,-.25));l.rim=normalize(float3(-.62+w2,.42,-.8));
 // Do the neighbours stand in the way of the light?
 float open=1.,go=.03;
 {float3 q=p+n*.01;float4 e0=calm(q,a,g.t,g.swell),e1=(calm(q+r*.5,a,g.t,g.swell)-e0)*2.;
 for(int i=0;i<6;i++){
  float h=q.y+r.y*go;if(h>g.top||go>.9)break;
  float d=dist(h,e0+e1*go);
  open=min(open,smoothstep(-.001,.05,d/go*.6+.01));go+=clamp(d*1.1,.035,.18);
 }}
 float w=clamp(length(fwidth(r))*.7,.010,.25);
 float3 c=studio(r,s,l,w,float2(smoothstep(.03,.22,a),mix(4.5,15.,smoothstep(.02,.35,a))))*fres*(.30+.70*open)*smoothstep(.03,.24,face);
 float far=smoothstep(7.5,3.0,z);far*=sqrt(far)*smoothstep(.1,1.,edge)*(z<end?smoothstep(4.,1.,d/(.001*z)):1.);
 return c*far*2.1;
}
#include "Drawing.h"
