#include "Music.h"
// Fur: long glossy hair seen from very close. The bass parts it, the voice turns it, hats shiver the tips.
constant float LONG=.25,BROAD=.105,REACH=3.5;   // step between tufts along and across the hair, and tuft length in steps

// Where the hair runs: x along it, y across it.
float2 comb(float2 q,V s,float voice){
 float c=s.clock;
 float2 w=turn(q,-.45);
 for(int i=0;i<2;i++){
  float k=float(i);
  float2 at=float2((i==0?-.80:.90)*s.wide/1.78+.40*sin(c*.047+k*2.),(i==0?.30:-.35)+.30*cos(c*.041+k*4.)),d=w-at;
  float a=(i==0?.90:.72)*(1.+.22*sin(c*.09+k*3.))+(i==0?.42:-.34)*voice;
  w=at+turn(d,a*exp(-dot(d,d)*.68));
 }
 w+=.20*float2(swirl(w*.9+float2(.05*c,3.)),swirl(w*.9+float2(20.,-.05*c)));
 w.y+=.035*swirl(w*2.4+float2(-.06*c,9.));
 return w;
}
// Light on one hair. T: which way it points. Two highlights, as on real hair: a pale one off its
// surface, and a wide coloured one that has been through it.
struct Lamps {float3 L1,H1,H2;};
float3 gloss(float3 T,Lamps l,V s,float3 tone,float jitter){
 float a=dot(T,l.H1)+jitter,b=dot(T,l.H2),d=dot(T,l.L1);
 float hot=pow(saturate(1.-(a+.08)*(a+.08)),120.),warm=pow(saturate(1.-(a-.14)*(a-.14)),17.),rim=pow(saturate(1.-b*b),26.);
 return tone*saturate(1.-d*d)*.13+tone*warm*.80+mix(tone,s.ice,.65)*hot*.80+mix(s.D,tone,.4)*rim*.26;
}
// The voice and the melody over the last two seconds, so they turn the hair slowly and never shake it.
float sung(V s){
 float v=0,n=0;
 for(int i=0;i<9;i++){float t=(float(i)+.5)/9.,k=sin(t*M_PI_F);k*=k;v+=k*(band(s,.36,t*2.2)+band(s,.52,t*2.2));n+=2.*k;}
 return v/n;
}
float3 paint(V s){
 float2 q=s.uv;float c=s.clock,voice=sung(s);
 // Every kick pushes the hair apart; the parting runs outwards.
 float part=0,lift=0,ridge=0;float2 shove=0;
 for(int k=0;k<8;k++){
  float4 x=s.m->kicks[k];if(x.x>2.4)continue;
  float2 d=q-float2((x.z*2.-1.)*s.wide*.8,(x.w*2.-1.)*.75);d+=.10*sin(d.yx*float2(3.1,2.3)+x.z*6.);
  float r=length(d)+1e-4,front=1.45*x.x+.05,v=(r-front)/.21;
  float e=(.35+.65*x.y)*smoothstep(0.,.035,x.x)*exp(-x.x*1.05)*smoothstep(2.3,1.5,x.x)*smoothstep(0.,.12,r);
  part+=e*bell((v+.55)/.75);ridge+=e*bell((v-.50)/.60);lift+=e*v*bell(v)*(v<0.?.62:1.);shove+=d/r*e*v*bell(v);
 }
 q-=shove*.15;
 float e=.004;
 float2 w=comb(q,s,voice),wx=(comb(q+float2(e,0),s,voice)-w)/e,wy=(comb(q+float2(0,e),s,voice)-w)/e;
 float2 dir=normalize(float2(-wy.y,wx.y)+1e-5);           // on screen, along the hair
 if(dot(dir,float2(wx.x,wy.x))<0.)dir=-dir;
 float thick=length(float2(wx.y,wy.y));                   // across units per uv unit
 float along=length(float2(wx.x,wy.x));
 float2 side=float2(-dir.y,dir.x);
 // The body under the fur: broad soft rolls.
 float roll=swirl(q*.95+float2(.045*c,-.03*c)+7.)+.35*swirl(q*2.1+float2(-.05*c,.04*c)+30.);
 float lie=1.05*roll+1.5*lift+.10*s.bass+.30*s.kick;
 float region=smoothstep(-.32,.38,swirl(q*.75+float2(-.03*c,.04*c)+11.)+.25*swirl(q*1.9+51.));
 float2 g=float2(w.x/LONG,w.y/BROAD);
 Lamps l;l.L1=normalize(float3(-.45,-.65,.62));
 l.H1=normalize(l.L1+float3(0,0,1));l.H2=normalize(normalize(float3(.60,.35,.55))+float3(0,0,1));
 float3 col=0;float left=1.,under=1.;
 // A few loose hairs lie across the rest.
 for(int i=2;i>=0;i--)for(int j=-2;j<=2;j++){
  const float NEAR=.034;
  float2 id=float2(floor(w.x/LONG/1.3)-float(i),floor(w.y/NEAR)+float(j));
  float r1=hash2(id+77.),r2=fract(r1*57.31),r3=fract(r1*913.7);
  if(r3<.58)continue;
  float t=(w.x/LONG/1.3-id.x-r2)/2.;
  if(t<=0.||t>=1.)continue;
  float mid=id.y+.5+(r1-.5)*3.6*(t*t-.15)+.10*s.hat*sin(s.t*17.+r1*50.)*t*t;
  float f=abs(w.y/NEAR-mid)*NEAR/thick/s.px;              // pixels from its middle
  float a=smoothstep(1.35,.25,f)*smoothstep(0.,.3,t)*smoothstep(1.,.65,t);
  if(a<=.01)continue;
  float up=.75-1.5*t+lie+(r2-.5)*.7;
  float3 tone=mix(s.A,s.B,saturate(region+.25));
  col+=left*a*.55*gloss(normalize(float3(dir*cos(up)+side*(r1-.5)*.35,sin(up))),l,s,tone,0.)*(.25+.75*t);
  left*=1.-a*.55;
 }
 // Then the tufts, from the tips that lie on top down to the roots below.
 for(int i=4;i>=0&&left>.02;i--){
  for(int j=-1;j<=1&&left>.02;j++){
   float2 id=float2(floor(g.x)-float(i),floor(g.y)+float(j));
   float r1=hash2(id+.5),r2=fract(r1*57.31),r3=fract(r1*913.7),r4=fract(r1*3571.3);
   float span=REACH*(.72+.28*r3),t=(g.x-id.x-r2)/span;            // 0 at the root, 1 at the tip
   if(t<=0.||t>=1.)continue;
   float shiver=(.04*sin(c*.9+r1*40.)+.05*s.hat*sin(s.t*19.+r1*50.))*t*t;
   float mid=id.y+.5+(r4-.5)*.55+(r1-.5)*.95*t*t+shiver;
   float wide=1.18*pow(1.-t,.50)*(.60+.40*smoothstep(0.,.25,t))+.02;
   float h=(g.y-mid)/wide;
   float shade=1.-.60*smoothstep(1.55,.75,abs(h))*smoothstep(1.,.8,t)*smoothstep(.15,.45,t);
   if(abs(h)>=1.){under*=shade;continue;}
   float count=22.,n=h*count*.5+.55*sin(t*3.+r3*20.),hair=floor(n),f=n-hair-.5;
   // This hair and the one beside it, each covering its exact share of the pixel.
   float k1=hash2(float2(hair,r1*91.)),k2=fract(k1*71.3),k3=fract(k1*517.9);
   float n1=hash2(float2(hair+(f>0.?1.:-1.),r1*91.)),n2=fract(n1*71.3);
   float bend=(r1-.5)*1.9*t-h*(.59/sqrt(1.-t));             // hairs close in on each other towards the tip
   float px=s.px/wide*count*.5*length(float2(thick/BROAD,along/LONG/span*bend)),fine=1.-smoothstep(.28,.56,px);   // one pixel, in hairs; too fine to draw?
   float lock=line(h*3.2+.5*sin(t*4.+r2*9.),r1*50.);lock=mix(lock,line(h*8.5+.4*sin(t*3.+r3*9.),r2*70.),.55*smoothstep(1.1,.5,px));       // hairs that stick together
   float2 end=.66+.34*float2(k1,n1),taper=smoothstep(end,end-.40,float2(t));
   float2 share=saturate((.5*taper-float2(abs(f),1.-abs(f)))/max(px*1.75,.12)+.5);
   float body=mix(smoothstep(.80,.40,t)*(.35+.62*lock),min(1.,share.x+share.y),fine);
   k2=(k2*share.x+n2*share.y+.0005)/(share.x+share.y+.001);k3=mix(.5,k3,saturate(1.-px*2.));
   float alpha=body*smoothstep(1.,.78,abs(h))*smoothstep(0.,.08,t);
   if(alpha>.003){
    // A hair climbs out of the skin, then bows over to its tip.
    float up=1.00-1.75*t+lie+(k2-.5)*.26*fine+(lock-.5)*.22+(r3-.5)*.28;
    float3 T=normalize(float3(dir*cos(up)+side*(h*.34+(k3-.5)*.10*fine),sin(up)));
    float dark=smoothstep(.02,.75,t);dark*=dark;           // roots in shadow
    float round_=mix(.80,.45+.55*sqrt(saturate(1.-f*f*3.2)),fine*smoothstep(.34,.10,px));
    // Deep at the root, the lead colour along its length, light towards the tip.
    float3 tone=mix(s.A,s.B,saturate(region*1.1-.10+.30*(r1-.5)+.45*(smoothstep(.55,1.,t)-.35)));
    tone=mix(mix(s.D,s.A,.35),tone,smoothstep(.10,.55,t));
    col+=left*alpha*gloss(T,l,s,tone,0.)*(.04+.96*dark)*round_*mix(.45+1.1*lock,(.62+.76*k2)*(.75+.5*lock),fine)*under;
    left*=1.-alpha*.97;
   }
   under*=shade;
  }
 }
 col*=(1.-.42*saturate(part))*(1.+1.4*ridge);         // dark roots where it parts, light on the crest ahead
 return col*1.9;
}
#include "Drawing.h"
