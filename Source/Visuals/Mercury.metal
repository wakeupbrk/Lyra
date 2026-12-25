#include "Music.h"
// Mercury: an equaliser of liquid metal. In silence a row of heavy beads hanging on a thread of mercury;
// the music pulls every bead into a column, neighbours flow together, and drops fly off the tips.
constant float GAP=.30;
// Weight: the height follows the sound like a heavy thing on a spring, from what was heard just before.
constant float heavy[8]={.17,.23,.215,.165,.11,.065,.03,.015};
float weight(V s,float x){float h=0;for(int i=0;i<8;i++)h+=heavy[i]*band(s,x,float(i)*.014+.002);return h;}
// One column. x: how far it reaches, y: how far its drop has flown, z: thickness, w: sideways shift.
// join: thickness of the thread to the next one, ride: how far a kick has thrown the whole column up or down.
float lift(float h){return h*(.30+1.1*h-.40*h*h);}
struct Column {float4 a;float join,ride;};
Column column(int n,V s){
 float k=float(n),z=hash2(float2(k,11.)),far=min(abs(k)/7.,1.25);
 // The deepest notes stand in the middle, the highest at the sides.
 float x=saturate((n>=0?2.*k:-2.*k-1.)/13.);x=x*mix(sqrt(x),1.,.35)*.89+.02;
 float h=weight(s,x);h=saturate(h+.9*(h-.5*(band(s,x-.07,.05)+band(s,x+.07,.05))));
 float up=max(curve(s.m->peaks,x),h);
 // A kick starts in the middle and runs outwards through all of them.
 float push=0,ride=0;
 for(int j=0;j<8;j++){
  float4 b=s.m->kicks[j];if(b.x>2.)continue;
  float w=b.y*smoothstep(0.,.045,b.x)*exp(-b.x/.60)*smoothstep(2.,1.3,b.x)*bell((abs(k)*GAP-2.2*b.x+.12)/(.34+.25*b.x));
  push+=w;ride+=w*(b.z<.5?-1.:1.);
 }
 push=min(push,1.3);
 float tall=.60-.12*far;
 Column o;
 float reach=tall*lift(h)+.30*push+.015;
 o.a=float4(reach,(reach+1.35*max(tall*lift(up)+.015-reach,0.))+.02,.132+.020*z-.036*smoothstep(0.,.7,reach)+.012*push,k*GAP+.02*sin(s.clock*.5+k*1.9));
 o.join=.024+.06*push+.03*s.level;o.ride=.080*clamp(ride,-1.3,1.3);
 return o;
}
struct Pour {Column c[3];float mid,flow;};
float shape(float3 p,thread const Pour &o){
 float f=(p.x-o.mid)/GAP;int side=f<0.?0:2;f=saturate(abs(f));
 float y=p.y-.014*sin(p.x*2.1+o.flow*.7)-mix(o.c[1].ride,o.c[side].ride,f*f*(3.-2.*f)),d=1e3;y=y>0.?y:y*-1.10;
 for(int j=0;j<3;j++){
  float4 a=o.c[j].a;
  float dx=p.x-a.w,flat2=dx*dx+p.z*p.z,over=max(y-a.x,0.);
  float thick=a.z*(1.+.08*sin(p.y*8.-o.flow+a.w*8.)*smoothstep(.05,.3,a.x));
  float e=sqrt(flat2+over*over)-thick;
  float gone=a.y-a.x;over=y-a.y-a.z*.45;
  e=blend(e,sqrt(flat2+over*over)-a.z*(.34+.24*smoothstep(0.,.25,gone)),.15);  // the drop it threw
  d=blend(d,e,.16);
 }
 float line=sqrt(y*y+p.z*p.z)-mix(o.c[1].join,o.c[side].join,f);
 return blend(d,line,.18);
}
float3 normal(float3 p,thread const Pour &o,float e){
 float2 k=float2(1,-1);
 return normalize(k.xyy*shape(p+k.xyy*e,o)+k.yyx*shape(p+k.yyx*e,o)+k.yxy*shape(p+k.yxy*e,o)+k.xxx*shape(p+k.xxx*e,o));
}
// A large soft lamp seen in direction r: wide colour, a brighter heart, a hot core.
float3 lamp(float3 r,float3 n,float wide,float3 tone,float3 heart,float3 core){
 float a=exp((dot(r,n)-1.)*wide),b=a*a;b*=b;
 return tone*a+heart*b+core*b*b*b;
}
// p: where on the metal. The lamps stand close by, so every column sees them from its own side.
float3 studio(float3 r,float3 p,float fine,float rim,V s){
 float3 q=normalize(r*3.+float3(p.x,p.y*.5,0.));q.xz=turn(q.xz,.24*sin(s.clock*.13));q.xy=turn(q.xy,.14*sin(s.clock*.09));
 float3 c=mix(s.D,s.A,.5)*.012;
 // From the left, a wall of light; from the right, a cooler and narrower one.
 c+=lamp(q,normalize(float3(-.90,.30,-.12)),5.,s.A*1.05,mix(s.A,s.B,.75)*1.0,s.ice*1.3);
 c+=lamp(q,normalize(float3(.80,-.12,-.46)),17.,mix(s.D,s.A,.12)*1.35,mix(s.D,s.B,.45)*.9,s.ice*.6);
 // Behind the metal, low and wide: these draw the bright rims.
 c+=rim*lamp(q,normalize(float3(.62,.10,.78)),12.,s.B*1.1,s.B*.9,s.ice*1.2);
 c+=rim*lamp(q,normalize(float3(-.50,-.10,.86)),16.,s.A*.9,s.B*.9,s.ice*.9);
 // Above and below.
 c+=lamp(q,normalize(float3(.10,.96,-.05)),7.,mix(s.A,s.B,.35)*.8,s.B*.9,s.ice*1.4);
 c+=lamp(q,normalize(float3(.05,-.97,.10)),8.,mix(s.D,s.A,.15)*1.0,mix(s.D,s.A,.4)*.6,s.B*.6);
 // One tube for the long crisp line.
 float2 u=float2(dot(q,normalize(float3(.92,0.,.36))),q.y);
 if(q.z<0.)c+=mix(s.B,s.ice,.6)*fine*1.25*bell(u.x/.045)*smoothstep(.95,.2,abs(u.y));
 return c;
}
// w: 1 where the picture is smooth, so one look is enough.
float4 look(float2 uv,V s,float yaw){
 float3 ro=float3(-4.2*sin(yaw)+.1,.10,-4.2*cos(yaw)),rd=normalize(float3(uv.x,-uv.y-.10,4.05));
 rd.xz=turn(rd.xz,-yaw);
 Pour o;o.flow=s.clock*1.3;
 float mid=round((ro.x-rd.x*ro.z/rd.z)/GAP);o.mid=mid*GAP;
 for(int i=0;i<3;i++)o.c[i]=column(int(mid)+i-1,s);
 float z=(-.24-ro.z)/rd.z,end=(.24-ro.z)/rd.z,near=1e3,d=0;
 float3 p=ro;
 for(int i=0;i<44;i++){
  float3 q=ro+rd*z;d=shape(q,o);
  if(d<near){near=d;p=q;}
  if(d<.0004)break;
  z+=d*.94;if(z>end)break;
 }
 float in=smoothstep(s.px*.9,0.,near);
 float3 back=mix(s.D,s.A,.4)*.03*exp(-max(near,0.)*5.);
 if(in<=0.)return float4(back,near>s.px*3.);
 float3 n=normal(p,o,.003),r=reflect(rd,n);
 float face=-dot(n,rd);
 // What the metal sees: the other columns first, then the lights.
 float w=.02,open=1.;float3 q=p;
 for(int i=0;i<20;i++){q=p+n*.004+r*w;d=shape(q,o);open=min(open,d/(w*.10+.002));if(d<.0015)break;w+=max(d,.004);if(w>1.2||abs(q.z)>.3)break;}
 open=saturate(open);
 float3 c=studio(r,p,smoothstep(.25,.7,face),1.,s)*open;
 if(open<1.)c+=(1.-open)*.7*studio(reflect(r,normal(q,o,.008)),q,0.,.25,s);
 c*=smoothstep(.02,.22,face);
 return float4(mix(back,c,in),near<.0015&&face>.42&&open>=1.);
}
float3 paint(V s){
 float yaw=.30+.14*sin(s.clock*.07);
 float2 a=float2(.125,.375)*s.px;
 float4 c=look(s.uv+a,s,yaw);
 return c.w>0.?c.rgb:.5*(c.rgb+look(s.uv-a,s,yaw).rgb);
}
#include "Drawing.h"
