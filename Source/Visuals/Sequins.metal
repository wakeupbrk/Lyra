#include "Music.h"
// Sequins: a heavy cloth of small reversible discs. Every kick sends a wave that turns them over.
constant float CELL=.047;            // distance between two sequins, uv units
constant float ROW=.76,RAD=.66;      // row height and disc radius, in cells
constant float LAST=1.20;            // seconds until the wave has reached the far corners

// The cloth: long soft folds that lean and wander.
float drape(float2 q,float c){
 float2 w=q+.16*float2(sin(q.y*1.35+c*.11+.6),sin(q.x*1.2-c*.09))+.05*float2(sin(q.y*3.1-c*.13+1.),sin(q.x*2.7+c*.12));
 float x=w.x*1.05+w.y*.42,l=w.y-w.x*.35;
 float v=.150*sin(x*3.1+1.15*sin(l*.95+c*.10)+c*.06);
 v+=.055*sin(x*6.6+1.7*sin(l*1.25-c*.12+1.)-c*.08+.7*sin(x*2.1));
 v+=.012*sin(x*13.7+2.1*sin(l*1.9+c*.10+2.)+1.3*sin(x*3.7+l));
 return v+.105*swirl(q*float2(1.35,1.05)+float2(.05*c,-.03*c)+5.)+.030*swirl(q*3.1+float2(-.05*c,.04*c)+v*2.);
}
float2 onCloth(float2 q){return q*1.10+float2(3.1,7.7);}
// The waves are not perfect circles: the cloth is heavier in some places.
float2 bent(float2 f){return f+.10*sin(f.yx*float2(3.1,2.7)+float2(1.,4.))+.045*sin(f.yx*float2(7.3,6.1)+float2(2.,0.));}
float reach(float r){return LAST*(1.-exp(-r/1.65));}   // when the wave gets there
// How far one kick has turned a disc: 0...1. Flicked over quickly, then it settles.
float passed(float age,float r,float late){
 float x=(age-reach(r)-.22*late*late)/.34;
 if(x<=0.)return 0;if(x>=1.)return 1;
 float y=1.-x;return 1.-y*y*y*(1.+3.*x*(1.-.55*x));
}
float3 studio(float3 r,float3 metal,float3 coat,float sharp){
 // A big soft light above, a tall strip at the side, one low in front, two behind the cloth that only
 // a disc on its way over can see, small lamps, and a dim room.
 float key=panel(r,normalize(float3(-.30,-.62,.70)),float2(.55,.26),.46);
 float strip=panel(r,normalize(float3(.80,-.18,.60)),float2(.13,.90),.16);
 float low=panel(r,normalize(float3(-.10,.72,.62)),float2(1.1,.16),.20);
 float turned=smoothstep(.60,1.,dot(r,normalize(float3(-.25,-.85,-.35))))+smoothstep(.60,1.,dot(r,normalize(float3(.2,.88,-.30))));
 float dome=pow(saturate(.5+.5*dot(r,normalize(float3(-.30,-.70,.55)))),4.);
 float lamp=smoothstep(.978,.996,dot(r,normalize(float3(-.06,-.52,.80))))+smoothstep(.984,.998,dot(r,normalize(float3(.46,-.16,.86))))+.8*smoothstep(.98,.997,dot(r,normalize(float3(-.58,.10,.78))));
 return metal*(.016+.26*dome+.70*key+.60*strip+.50*low+.85*turned)+coat*(key*key*.06+strip*.10+turned*.10+lamp*sharp);
}
float3 paint(V s){
 float2 q=s.uv;float c=s.clock,e=.004;
 float h=drape(q,c);
 float2 g=(float2(drape(q+float2(e,0),c),drape(q+float2(0,e),c))-h)/e;
 // Where on the cloth this pixel is: slopes hold more cloth, so the discs crowd there.
 float2 f=onCloth(q)+.22*h*g;
 float2 fx=dfdx(f)/s.px,fy=dfdy(f)/s.px;
 float2 orig[8];int n=0;float age[8];
 for(int k=0;k<8;k++){float4 x=s.m->kicks[k];if(x.x>4.)continue;age[n]=x.x;orig[n++]=bent(onCloth(float2((x.z*2.-1.)*s.wide*.85,(x.w*2.-1.)*.8)));}
 // The wave lifts the cloth as it runs under it.
 float2 fb=bent(f);
 for(int k=0;k<8;k++){
  float4 x=s.m->kicks[k];if(x.x>1.7)continue;
  float2 d=fb-bent(onCloth(float2((x.z*2.-1.)*s.wide*.85,(x.w*2.-1.)*.8)));float r=length(d)+1e-4,z=(x.x-reach(r)-.10)/.16;
  g-=d/r*z*bell(z)*(.15+.25*x.y)*smoothstep(0.,.15,r);
 }
 float2 a=f/CELL;
 float row0=floor(a.y/ROW),left=1.,under=1.,deep=smoothstep(-.21,.10,h);
 float3 T=normalize(float3(-g*.80,1.)),X=normalize(float3(1,0,-T.x/T.z)),Y=cross(T,X);
 // The other side: the cover's light colour, or its body colour where those two would look the same.
 float same=smoothstep(.42,.28,length(s.A-s.B)),grey=smoothstep(.35,.10,length(s.A-s.D));
 float3 back=mix(s.B*.86,s.D*(.85-.50*grey),same),col=0;
 // Upper rows lie over lower ones, like scales, so go from the top down.
 for(int j=-1;j<=1&&left>.01;j++){
  float row=row0+float(j),off=.5*fmod(abs(row),2.),i0=floor(a.x-off);
  for(int i=0;i<=1&&left>.01;i++){
   float2 id=float2(i0+float(i),row);
   float r1=hash2(id+3.7),r2=fract(r1*57.31),r3=fract(r1*913.7),r4=fract(r1*3571.3),r5=fract(r1*211.3);
   float2 at=float2(id.x+off,(row+.5)*ROW)+(float2(r2,r3)-.5)*.10,d=a-at,mid=bent(at*CELL);
   float turns=s.m->count.x;
   for(int k=0;k<n;k++)turns-=1.-passed(age[k],length(mid-orig[k]),r1);
   // A resting lift, a rattle with the bass, and a shiver of a few of them with the hats.
   float th=.24+.16*(r2-.5)+.20*s.kick*(r5-.2)+.45*s.hat*step(.86,r4)*(r5-.5)+M_PI_F*fmod(turns,2.);
   float2 lie=float2(r4,r5)*.42-.21+.42*float2(swirl(id*.17+.5),swirl(id*.17+40.5));   // neighbours lie alike, in patches
   float ax=(r3-.5)*.44;                               // each is sewn on a little crooked
   float cs=cos(th),sn=sin(th),cc=abs(cs)<.05?(cs<0.?-.05:.05):cs;
   float2 l=turn(d,-ax),v=float2(l.x,l.y/cc);
   float m=length(v);
   float2 gm=turn(float2(v.x,v.y/cc)/max(m,1e-3),ax);
   float w=length(float2(dot(gm,fx),dot(gm,fy)))*s.px/CELL;   // one pixel, measured on the disc
   float cover=saturate((RAD-m)/max(w,1e-4)+.5);
   if(cover>0.){
    float face=cs<0.?-1.:1.;
    float2 u=v/RAD;float rr=m/RAD,wr=w/RAD,rim=smoothstep(-1.,1.,(rr-1.+max(.09,1.3*wr))/max(.05,.8*wr));u/=max(1.,rr);
    float3 metal=face>0.?s.A:back,coat=mix(metal,mix(s.ice,float3(1),.6),.62),k=0;
    float glint=(r5>.62?1.5:.22)+1.6*s.hat*step(.78,r4);   // hats make scattered ones flash
    // Slightly dished, with a rolled edge. The two are lit apart, so the edge stays a clean line.
    for(int part=0;part<2;part++){
     float share=part==0?1.-rim:rim*saturate(1.5-wr*4.5);
     if(share<=.004)continue;
     float3 N=float3(0,-sn,cs)*face;
     N.xy+=(part==0?-.30:.62)*float2(u.x,u.y*cs*face)+lie;
     N.xy=turn(N.xy,ax);N=normalize(N);
     N=X*N.x+Y*N.y+T*N.z;N.z=max(N.z,.03);N=normalize(N);
     float fres=pow(1.-saturate(N.z),4.);
     k+=share*studio(reflect(float3(0,0,-1),N),metal,coat,part==0?glint:0.)*(1.+fres)*(part==0?1.:.7);
    }
    col+=left*cover*under*k;
   }
   left*=1.-cover;
   // What lies below is darker next to this edge.
   under*=1.-.75*smoothstep(.26,0.,length(v-float2(.03,.09))-RAD);
  }
 }
 // The net they are sewn on.
 float2 net=abs(fract(turn(a,.785)*4.)-.5);
 col+=left*under*mix(s.D,s.A,.4)*(.03+.10*smoothstep(.30,.45,max(net.x,net.y)))*saturate(1.2-length(g)*.8);
 return col*(.08+.92*deep)*1.16;
}
#include "Drawing.h"
