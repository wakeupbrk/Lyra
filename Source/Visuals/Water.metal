#include "Music.h"
// Black water: a still pool at night, seen low, reflecting tall strips of coloured light.
// Drops are real wave packets: long waves run ahead, short ones follow, so each drop opens into several rings.
// xy: slope of the water, z: slope variance too fine for the pixel (it softens the reflection instead)
void drop(float2 q,float2 at,float t,float a,float k0,float G,float life,float foot,thread float3 &o){
 if(t>2.6||a<=0.)return;
 float2 d=q-at;float r=max(length(d),1e-3),k=G*t*t/(4.*r*r);
 float l=log2(k/k0),e=l*l*(l<0.?.66:1.45),w=3.6/k0,h=r/w;
 if(e>7.&&h*h+t*7.>7.)return;
 e=exp(-e);
 float fade=smoothstep(0.,.05,t)*exp(-t/life)*(1.-smoothstep(1.6,2.6,t))/sqrt(1.+3.*r);
 float x=k*foot,seen=1./(1.+.5*x*x+.12*x*x*x*x),m=a*e*fade;
 // The hole the drop leaves, closing and springing back.
 float c=a*2.3*h*exp(-h*h-t*7.)*cos(t*17.)*smoothstep(0.,.03,t);
 o.xy+=d/r*(m*cos(k*r)*seen+c);o.z+=.5*m*m*(1.-seen*seen);
}
// Fine rain. Each ring was born at one moment and keeps the loudness the hats had right then.
void drizzle(V s,float2 q,float n,float k,float foot,thread float3 &o){
 float2 g=turn(q,.5+k)*n+k*7.3,id=floor(g),f=g-id-.5;
 float P=.85,x=s.t/P+hash2(id+k),c=floor(x),t=(x-c)*P;
 float h1=hash2(id+c*1.37+k+3.),h2=fract(h1*77.7);
 float a=band(s,.90,t);a*=a*step(.42,fract(h1*311.));
 float2 d=(f-(float2(h1,h2)-.5)*.42)/n;float r=max(length(d),1e-3);
 float R=.13*t/P*2.2/n,kk=62.*n/2.2,u=(r-R)*kk;
 float e=exp(-u*u*.055)*smoothstep(0.,.08,t)*pow(1.-t/P,1.5)*smoothstep(.285/n,.20/n,r),seen=exp(-kk*kk*foot*foot*.35);
 o.xy+=turn(d/r,-(.5+k))*a*.20*e*cos(u)*seen;
}
float3 lamp(V s,float x,float y,float at,float wide,float low,float high,float soften,float3 tone,float lit){
 float u=abs(x-at),w=.10+.42*wide+soften;
 float body=smoothstep(wide+w,max(wide-w,-.02),u);
 float core=smoothstep(wide*.55+w*.6,0.,u);
 float v=smoothstep(low-.25-soften,low+.45+soften,y)*smoothstep(high*1.25+soften,high*.55-soften,y);
 return (tone*body*body*.85+mix(tone,s.ice,.6)*core*core*mix(1.05,.45,saturate(wide*1.6)))*v*lit*(wide*2./(wide*2.+soften));
}
// The body colour without the grey that mixing leaves in it.
float3 rich(float3 c){float m=max(max(c.r,c.g),max(c.b,.01));return pow(c/m,float3(1.5))*m;}
float3 night(V s,float3 r,float2 q,float soften,float lean){
 float L=12.-q.y,x=q.x+r.x/max(r.z,.05)*L,y=r.y/max(r.z,.05)*L;
 float so=soften*L*1.6,t=s.clock;
 float3 c=0,M=mix(s.A,s.B,.5),E=rich(s.D);
 float b0=band(s,.08),b1=band(s,.30),b2=band(s,.46),b3=band(s,.62),b4=band(s,.80);
 c+=lamp(s,x,y,-11.2+.3*sin(t*.05),.80,2.6,12.,so,E,.6+.5*b0);
 c+=lamp(s,x,y,-8.9+.3*sin(t*.043+1.),.20,1.2,16.,so,s.B,.5+.7*b3);
 c+=lamp(s,x,y,-7.3+.3*sin(t*.06+2.),.42,.0,4.4,so,s.A,.65+.5*b1);
 c+=lamp(s,x,y,-4.1+.4*sin(t*.037+3.),1.25,2.0,14.,so,E,.55+.5*b0);
 c+=lamp(s,x,y,-1.9+.3*sin(t*.041+3.),.19,3.4,11.,so,s.B,.6+.7*b2);
 c+=lamp(s,x,y,1.7+.3*sin(t*.05+4.),1.0,.6,15.,so,s.A,.65+.5*b0);
 c+=lamp(s,x,y,3.4+.3*sin(t*.045+5.),.15,1.6,4.2,so,M,.6+.7*b4);
 c+=lamp(s,x,y,6.0+.3*sin(t*.055+6.),.55,3.0,11.,so,E,.6+.5*b1);
 c+=lamp(s,x,y,7.3+.3*sin(t*.04+7.),.22,.9,14.,so,s.B,.55+.6*b3);
 c+=lamp(s,x,y,10.4+.3*sin(t*.047+8.),.75,2.2,9.,so,s.A,.6+.5*b1);
 if(s.wide>1.95){
  c+=lamp(s,x,y,-14.3+.3*sin(t*.052),.5,1.4,13.,so,s.A,.6+.5*b1);
  c+=lamp(s,x,y,13.4+.3*sin(t*.044+2.),.2,1.8,12.,so,s.B,.5+.7*b2);
  c+=lamp(s,x,y,15.6+.3*sin(t*.05+5.),.7,2.4,10.,so,E,.6+.5*b0);
 }
 // A faint sky, so a slope reads even where no lamp is reflected.
 float h=y/L,w=x/L;
 c+=mix(s.D,s.A,.4)*.07*exp(-h*h*5.);
 // A long light behind us, high up. Still water never shows it; the front of a wave does, as a thin hot line.
 float up=smoothstep(.115,.165,lean)*smoothstep(.27,.18,lean)*smoothstep(.95,1.7,q.y);
 c+=(mix(s.B,s.ice,.6)*bell((w-.30)/.55)+mix(s.A,s.B,.4)*bell((w+.45)/.45))*up*1.5/(1.+soften*8.);
 return c;
}
float3 water(V s,float2 uv,float foot0){
 // A camera that looks straight ahead with its lens shifted down: the reflections stay upright.
 const float f=.56,mid=.70;
 float3 d=normalize(float3(uv.x*f,-(mid+uv.y*f),1.));
 float far=1./-d.y;float2 q=d.xz*far;
 float foot=foot0*f*(1.+q.y*q.y)*.45;
 float t=s.clock;
 float3 o=0;
 // Long swells and a little chop. Louder music lifts them.
 float up=.65+.45*s.bass+.60*s.kick;
 for(int i=0;i<5;i++){
  float k=float(i),kk=1.1*pow(1.68,k),a=.9+k*2.1;float2 n=float2(cos(a),sin(a));
  float ph=dot(q,n)*kk+t*sqrt(kk)*.95+k*2.;
  o.xy+=n*cos(ph+.6*sin(dot(q,n.yx)*kk*.6-t*.3+k))*(.022-.0026*k)*up*exp(-kk*kk*foot*foot*.4)/(1.+.035*q.y*q.y);
 }
 float2 w=q*1.5+float2(t*.20,-t*.15);float n0=swirl(w);
 o.xy+=float2(swirl(w+float2(.05,0))-n0,swirl(w+float2(0,.05))-n0)*.36*exp(-foot*foot*60.)/(1.+.05*q.y*q.y);
 for(int i=0;i<8;i++){
  float4 k=s.m->kicks[i];
  float z=mix(1.05,2.5,k.w);
  drop(q,float2((k.z*2.-1.)*.62*z,z),k.x,.62*k.y,26.,170.,.95,foot,o);
  k=s.m->snares[i];z=mix(.95,3.8,k.z);
  drop(q,float2((k.w*2.-1.)*.85*z,z),k.x,.26*k.y,50.,170.,.55,foot,o);
 }
 drizzle(s,q,2.2,1.,foot,o);drizzle(s,q,3.1,2.4,foot,o);
 float3 N=normalize(float3(-o.x,1.,-o.y)),r=reflect(d,N);r.y=abs(r.y);
 float c=saturate(dot(-d,N)),F=.33+.67*pow(1.-c,2.);
 return night(s,r,q,.010+sqrt(o.z)*1.2,o.y)*F*1.75;
}
float3 paint(V s){
 float3 c=0;
 for(int i=0;i<2;i++)c+=water(s,s.uv+s.px*(i==0?float2(.2,.25):float2(-.2,-.25)),s.px);
 return c*.5;
}
#include "Drawing.h"
