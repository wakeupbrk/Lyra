#include "Music.h"
// Flight: gliding through an endless passage of folded, wet silk. The sound is written into the walls:
// each moment appears in the depth and is carried past us.
constant int STEPS=26;
constant float FAR=8.;         // how far ahead a new sound appears
constant float RUSH=4.4;       // how fast the written sound comes towards us, units a second
float2 path(float z){return float2(1.9*sin(z*.27)+.75*sin(z*.46+1.3),.62*sin(z*.52+2.)+.34*sin(z*.33+.4));}
float crease(float x){return sin(x+.62*sin(x+.5));}
struct Way {float cam;float4 beat[8];int beats;float bass;};
// Bass, voice and hats some moments ago. The fine version reads a smooth curve through the recording,
// so no single frame of it shows as a ridge in the highlights.
float3 at3(V s,float row){
 float2 k=float2(1./48.,1./512.);
 #define ROW(x) s.past.sample(smoothly,float2(x,row)*k,level(0)).r
 return float3(ROW(4.8),ROW(20.5),ROW(40.));
}
float3 heard(V s,float ago,bool fine){
 float t=ago*60.+s.m->hit.w;
 if(!fine)return at3(s,t+.5);
 float3 h=0;
 for(int j=-1;j<=1;j++){
  float u=max(t+float(j)*3.2,0.),i=floor(u),f=u-i,g=1.-f;
  float a=g*g*g/6.,d=f*f*f/6.,b=(4.-6.*f*f+3.*f*f*f)/6.,c=1.-a-b-d;
  h+=(j==0?.5:.25)*((a+b)*at3(s,i-.5+b/(a+b))+(c+d)*at3(s,i+1.5+d/(c+d)));
 }
 return h;
}
// Wall: how far p is from it, seen from inside. fold: how deep in a fold.
float wall(float3 p,thread const Way &o,V s,bool fine,thread float &fold){
 float z=p.z,near=z-o.cam;
 float4 way=sin(z*float4(.27,.46,.52,.33)+float4(0.,1.3,2.,.4));
 float2 q=turn(p.xy-float2(1.9*way.x+.75*way.y,.62*way.z+.34*way.w),.38*way.x-.28*way.w)*float2(.44,1.02);
 float l=length(q),a=atan2(q.y,q.x),up=q.y/l;
 float c1,c2,s1=sincos(a+z*.21,c1),s2=sincos(2.*a-z*.33+1.,c2),s3=sin(2.*a+z*.47);
 float big=.18*sin(2.*a+z*.37)+.10*sin(3.*a-z*.29+1.);
 // Heavy cloth: long folds that wander across the passage, never straight along it or square to it.
 // Each rises on one side only and dies out on the other, so nothing ever closes into a ring.
 float v=z*1.55+1.9*s1+1.1*s2,w=z*2.7-2.2*c1+1.7*c2;
 fold=.19*crease(v)*(.5+.5*s3)+.075*crease(w)*(.5-.5*s3);
 if(fine)fold+=smoothstep(6.5,2.5,near)*(.014*sin(w*2.+3.*a+1.5*sin(v))+.006*sin(v*5.+2.*sin(w)));
 // The written sound: the bass swells the floor, the voice the flanks, the hats ripple the roof.
 float3 h=heard(s,max(FAR-near+.55*s1+.30*s2,0.)/RUSH,fine);
 fold-=smoothstep(FAR+.5,FAR-2.5,near)*(.15*h.x*(.5+.5*up)+.13*h.y*(1.-up*up)+.09*h.z*(.5-.5*up));
 // Kicks push the walls out as they come through.
 float push=0,front=near+.45*s1+.25*s2;
 for(int i=0;i<o.beats;i++){float u=(front-o.beat[i].x)/o.beat[i].z;u=1./(1.+u*u);push+=o.beat[i].y*u*u;}
 return 1.+big+fold+.16*push+.04*o.bass-l;
}
float3 lamp(float3 r,float3 n,float wide,float3 tone,float3 heart,float3 core){
 float a=exp((dot(r,n)-1.)*wide),b=a*a;b*=b;
 return tone*a+heart*b+core*(.45*b*b*b+pow(b,14.));
}
float3 paint(V s){
 Way o;o.cam=s.clock*1.1;o.beats=0;o.bass=s.bass;
 for(int i=0;i<8;i++){
  float4 k=s.m->kicks[i];if(k.x>1.6)continue;
  o.beat[o.beats++]=float4(4.6-6.*k.x,k.y*smoothstep(0.,.04,k.x)*smoothstep(1.6,.8,k.x),.60+.5*k.x,0);
 }
 float2 c0=path(o.cam),c1=path(o.cam+2.4);
 float3 ro=float3(c0,o.cam),w=normalize(float3(c1-c0,2.4));
 float2 uv=turn(s.uv,-.36*w.x+.10*sin(s.clock*.11));
 float3 u=normalize(cross(float3(0,1,0),w)),v=cross(w,u),rd=normalize(u*uv.x-v*uv.y+w*1.65);
 // Walk until just behind the wall, then close in on it from both sides.
 float z=.10,d=0,fold=0,was=0,open=1.;float3 p;
 for(int i=0;i<STEPS;i++){
  d=wall(ro+rd*z,o,s,false,fold);
  if(d<0.||z>13.)break;
  was=z;open=d;z+=d*.80+.015+.010*z;
 }
 if(d<0.)for(int i=0;i<4;i++){
  float m=mix(was,z,clamp(open/(open-d),.08,.92)),e=wall(ro+rd*m,o,s,false,fold);
  if(e<0.){z=m;d=e;}else{was=m;open=e;}
 }
 z=mix(was,z,d<0.?open/(open-d):1.);p=ro+rd*z;
 float near=p.z-o.cam,f2;
 float2 e=float2(.008+.002*z,0);
 float d0=wall(p,o,s,true,fold);
 float3 n=normalize(float3(wall(p+e.xyy,o,s,true,f2),wall(p+e.yxy,o,s,true,f2),wall(p+e.yyx,o,s,true,f2))-d0);
 float3 r=reflect(rd,n);float glint=smoothstep(.03,.25,-dot(n,rd)),rim=.30+.70*smoothstep(.02,.40,-dot(n,rd));
 float2 m=turn(p.xy-path(p.z),.38*sin(p.z*.27)-.28*sin(p.z*.33+.4))*float2(.44,1.02);float a=atan2(m.y,m.x);
 // Deep colour in the body of the cloth, the lighter one where it shines.
 float side=smoothstep(-.4,.4,sin(a+p.z*.33)+.6*sin(2.*a-p.z*.21));
 float3 body=mix(s.D,s.A,side),shine=mix(s.A,s.B,side);
 float deep=.10+.90*smoothstep(.16,-.22,fold);
 // Light comes from ahead, from above on the left, and a little from below.
 float3 c=body*.03*deep;
 c+=lamp(r,normalize(w+.3*u+.45*v),5.,body*.50,shine*.75,s.ice*1.1*glint)*deep*rim;
 c+=lamp(r,normalize(.1*w-.8*u+.9*v),6.,body*.60,shine*.65,s.ice*1.2*glint)*deep;
 c+=lamp(r,normalize(.2*w+.9*u-.7*v),8.,s.D*.60,mix(s.D,s.B,.4)*.5,s.B*.7)*deep;
 // And softly from behind us, so a wall that turns across the way shows its folds instead of a dark opening.
 float facing=saturate(dot(n,normalize(-w+.45*v-.35*u)));facing*=facing;
 c+=(body*.42*facing+shine*.34*pow(facing,7.))*deep*smoothstep(.9,2.8,near);
 float push=0,front=near+.45*sin(a+p.z*.21)+.25*sin(2.*a-p.z*.33+1.);
 for(int i=0;i<o.beats;i++)push+=o.beat[i].y*bell((front-o.beat[i].x)/(o.beat[i].z*.9));
 c+=c*push*1.3+shine*push*.07*deep;
 // Far ahead everything melts into a deep glow that is strongest where the passage leads.
 float3 on=normalize(float3(path(o.cam+8.)-c0,8.));
 float ahead=dot(rd,on)-1.,glow=.72*exp(ahead*9.)+.55*exp(ahead*48.),haze=1.-exp(-pow(max(near-.8,0.)*.180,1.9));
 float3 end=mix(s.D*.13,mix(s.A,s.B,.12)*(.40+.18*s.bass),glow);
 // Folds still shimmer through the haze for a while, then only the glow is left.
 return c*smoothstep(-.02,.14,-dot(n,rd))*(1.-haze*mix(.74,1.,smoothstep(4.5,7.5,near)))+end*haze;
}
#include "Drawing.h"
