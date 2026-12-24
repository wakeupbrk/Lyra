#include <metal_stdlib>
using namespace metal;
float2 turn(float2 p,float a){float c=cos(a),s=sin(a);return float2(c*p.x-s*p.y,s*p.x+c*p.y);}
// Smooth, properly random low-frequency noise. No lattice pattern.
float hash2(float2 p){float3 q=fract(float3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float soft(float2 p){
 float2 i=floor(p),f=fract(p);f=f*f*f*(f*(f*6.-15.)+10.);
 return mix(mix(hash2(i),hash2(i+float2(1,0)),f.x),mix(hash2(i+float2(0,1)),hash2(i+1),f.x),f.y);
}
float drift(float2 p){return soft(p)*.72+soft(p*2.03+17.)*.28;}
// The same along a line, for ridges, grooves and rays. k picks an independent curve.
float line(float x,float k){
 float i=floor(x),f=x-i;f=f*f*f*(f*(f*6.-15.)+10.);
 return mix(hash2(float2(i,k)),hash2(float2(i+1.,k)),f);
}
// Gradient noise: rounder shapes than soft(), for pictures that show its outlines.
float2 lean(float2 p){
 float3 q=fract(p.xyx*float3(.1031,.1030,.0973));q+=dot(q,q.yzx+33.33);
 return fract((q.xx+q.yz)*q.zy)*2.5-1.25;
}
float swirl(float2 p){
 float2 i=floor(p),f=fract(p),w=f*f*f*(f*(f*6.-15.)+10.);
 return mix(mix(dot(lean(i),f),dot(lean(i+float2(1,0)),f-float2(1,0)),w.x),
  mix(dot(lean(i+float2(0,1)),f-float2(0,1)),dot(lean(i+1),f-1.),w.x),w.y);
}
float3 pigment(float3 c,float power){
 float m=max(max(c.r,c.g),c.b);
 return pow(clamp(c/max(m,.008),0.,1.),float3(power))*smoothstep(0.,.28,m);
}
float bell(float x){return exp(-x*x);}

// ---- Backdrops ----
// Every picture gets the same scene: where we are, the cover's inks and the shared options.
struct Scene {
 float2 p;       // -1...1 on both axes, y down
 float2 uv;      // square units, half the height is 1
 float2 q;       // uv after the angle and scale options
 float t,soft,hole,zoom,beat,wide,mix;
 float3 A,B,D,ice; // lead, light, body and a pale glint
};
// Darkness where the words are. The option bends it: 0 removes it, 1 doubles its depth.
float around(Scene s,float from,float to,float keep){
 return pow(mix(keep,1.,smoothstep(from,to,length(s.p*float2(.86,1.06)))),2.*s.hole);
}
// Pigment in water: folded flow with fine threads where it has been stretched thin.
float3 ink(Scene s){
 float2 q=s.q*.95;
 float t=s.t;
 float2 a=float2(swirl(q*1.1+float2(.07*t,.03*t)),swirl(q*1.1+float2(-.04*t,.06*t)+31.));
 float2 b=float2(swirl(q*1.5+a*2.6+float2(-.03*t,.05*t)+7.),swirl(q*1.5+a*2.6+53.));
 float f=swirl(q*1.3+b*3.4+a+11.);
 float rim=length(s.p*float2(.95,1.06))+dot(b,float2(.55,.45))+f*.45;
 float edge=.92-.24*s.soft+(s.hole-.5)*.5-.10*s.beat;
 float front=smoothstep(edge,edge+.05+.30*s.soft,rim),deep=saturate((rim-edge)*1.25);
 float vein=exp(-abs(f)*mix(26.,9.,s.soft)),fold=saturate(.5+1.3*b.x-.6*f);
 float3 c=mix(s.A,s.B,smoothstep(.45,.85,saturate(.5+1.5*a.y+.6*b.y)));
 c*=front*(.10+.85*fold*fold)*(.45+.75*deep);
 c+=mix(s.B,s.ice,.4)*vein*front*(.05+.22*deep);
 return c;
}
// Halftone only works out how much of each ink there is; the dots are cut at full resolution.
float3 plates(Scene s){
 float2 q=s.q;
 float2 flow=float2(drift(q*.7+float2(.12*s.t,0)),drift(q*.7+float2(0,-.10*s.t)+40.))-.5;
 float rim=length(s.p*float2(.92,1.)+flow*.7);
 float edge=.62-.20*s.soft+(s.hole-.5)*.46-.10*s.beat;
 float a=drift(q*.8+flow+float2(-.09*s.t,.07*s.t)+60.),b=drift(q*.8-flow+float2(.08*s.t,.10*s.t)+90.);
 float open=smoothstep(edge,edge+.85,rim);
 return float3(open*smoothstep(.18,.72,a),open*smoothstep(.36,.80,b),0);
}
float fbm(float2 p,int n){float a=.55,v=0;for(int i=0;i<n;i++){v+=a*swirl(p);p=turn(p,.9)*2.03+19.1;a*=.5;}return v;}
// Silk: one heavy cloth over the whole screen.
float crease(float x){return sin(x+.62*sin(x+.5));} float cloth(float2 q,float t){
 float2 w=q+.30*float2(sin(q.y*1.5+t*.23),sin(q.x*1.3-t*.19))+.11*float2(sin(q.y*3.3-t*.31+1.),sin(q.x*3.0+t*.27));
 float v=w.x*1.2+w.y*1.9,l=w.x*1.5-w.y*.6;
 return .46*crease(v*1.55+1.0*sin(l*.9+t*.2))+.22*crease(v*3.3+1.5*sin(l*1.3-t*.17)+t*.2)+.085*crease(v*7.3+2.3*sin(l*1.9+1.)+t*.25)+.03*sin(v*15.+3.*sin(l*2.7)-t*.3);
}
float3 silk(Scene s){
 float2 q=s.q;
 float e=.006,h=cloth(q,s.t);
 float2 g=(float2(cloth(q+float2(e,0),s.t),cloth(q+float2(0,e),s.t))-h)/e;
 float3 n=normalize(float3(-g*.55,1.));
 float broad=mix(12.,4.5,s.soft);
 float3 l1=normalize(float3(-.42,-.66,.62)),l2=normalize(float3(.40,.72,.50));
 float a=pow(saturate(dot(n,l1)),broad),b=pow(saturate(dot(n,l2)),broad);
 float shine=pow(saturate(dot(n,l1)),broad*7.);
 float deep=.12+.88*smoothstep(-.75,.60,h);
 float side=smoothstep(-.4,.5,swirl(q*.6+float2(s.t*.03,2.)));
 float3 c=mix(s.D,s.A,.4)*.05*deep;
 c+=mix(s.A,mix(s.A,s.B,.75),side)*a*.80*deep+mix(s.A,s.D,.6)*b*.34*deep+mix(s.B,s.ice,.6)*shine*.50*deep;
 return c*around(s,.10,1.15,.34);
}
// Prism: a moving pool of colour seen through reeded glass.
// Three ribbons of light on black, cut into slices by wide, slightly wavy glass.
float3 ribbons(float2 q,Scene s,float shift){
 float t=s.t;float3 c=0;
 for(int i=0;i<3;i++){
 float k=float(i),x=q.x+shift;
 float y=(k-1.)*.62+.42*sin(x*(1.15+.2*k)+t*(.21-.04*k)+k*2.2)+.16*sin(x*2.4-t*.17+k*4.);
 float wide=(.25+.15*sin(x*.9+k*1.9+t*.13))*(.8+.7*s.soft),d=(q.y-y)/wide;
 // Hot along one side, fading slowly on the other, like light on a rolled sheet.
 float body=d<0.?exp(-d*d*5.):exp(-d*1.35),core=bell((d-.02)/.22);
 float3 tone=i==0?s.A:i==1?mix(s.A,s.B,.70):mix(s.D,s.A,.35);
 float live=.45+.55*smoothstep(-.7,.6,sin(x*.8+k*2.7-t*.19));
 c+=(tone*body*.62+mix(tone,s.ice,.55)*core*.42)*live;
 }
 return c;
}
float3 prism(Scene s){
 float2 q=turn(s.q,.06);
 float ribs=4.6,x=q.x+.035*sin(q.y*1.7+s.t*.12),n=x*ribs,cell=floor(n),f=n-cell-.5,at=(cell+.5)/ribs;
 // A cylinder lens: gentle in the middle, steep at the rims.
 float lens=-(f*.55+f*f*f*3.2)*(1.05-.35*s.soft);
 float2 v=float2(at+lens,q.y+.10*f);
 float3 c=float3(ribbons(v,s,0.).r,ribbons(v,s,.022*sign(f)*f*f*4.).g,ribbons(v,s,.044*sign(f)*f*f*4.).b);
 float side=2.*abs(f);
 c*=1.-.45*side*side*side;
 float lum=dot(c,float3(.4));
 c+=mix(s.B,s.ice,.5)*lum*bell((f+.40)/.030)*.75+c*bell((f-.33)/.07)*.35;
 return c*around(s,.15,1.12,.36);
}
// Contours: the same lines, in relief, with light running along them.
float land(float2 q,float t){
 float2 b=float2(swirl(q*.55+float2(t*.04,4.)),swirl(q*.55+float2(9.,-t*.04)));
 return .5+.62*swirl(q*.72+b*.8+float2(t*.05,-t*.035))+.13*swirl(q*1.6-b*.6+float2(-t*.04,t*.05)+80.);
}
float3 contours(Scene s){
 float2 q=s.q;float e=.01;
 float h=land(q,s.t);
 float2 g=(float2(land(q+float2(e,0),s.t),land(q+float2(0,e),s.t))-h)/e;
 float n=h*30.,w=max(length(float2(dfdx(n),dfdy(n))),1e-4),d=abs(fract(n)-.5);
 float3 N=normalize(float3(-g*1.5,1.));
 float lit=pow(saturate(dot(N,normalize(float3(-.6,-.55,.55)))),2.2),back=pow(saturate(dot(N,normalize(float3(.7,.5,.5)))),3.);
 // A shallow lens: one band of the picture is in focus and wanders, the rest melts.
 float focus=q.y*.55+q.x*.42+.55*swirl(q*.45+float2(s.t*.03,6.))+.35*sin(s.t*.09);
 float far=smoothstep(.10,.95,abs(focus)),size=1./(540.*max(fwidth(s.uv.y),1e-5)),blur=1.1+(13.+10.*s.soft)*far*far*size;
 // Blurred lines worked out exactly: each spreads its light, and neighbours add up.
 float a0=(.5-d)/w,a1=(.5+d)/w,a2=(1.5-d)/w;
 float cut=(bell(a0/blur)+bell(a1/blur)+bell(a2/blur))*pow(1.1/blur,.62);
 cut=mix(cut,1.77*w*pow(blur,.38),smoothstep(.55,1.1,w*blur));
 // On a flat top a whole ring would light up at once, so rings are born dark.
 float born=smoothstep(.004,.022,w*size);cut*=born;
 float halo=exp(-a0/(9.*size))*.10*born;
 float run=pow(.5+.5*sin(h*13.-s.t*.55+q.x*.7),5.);
 float3 tone=mix(s.A,s.B,smoothstep(.35,.75,h));
 float3 c=tone*(min(cut,1.4)*(.16+1.25*lit+.40*back+.95*run)+halo*(.2+lit+run));
 c+=tone*(.10*lit*lit+.05*back+.09*run)+s.ice*cut*run*lit*.8*(1.-far);
 return c*around(s,.20,1.10,.26);
}
// Lava: real volumes, melting in and out of each other.
float blend(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*h*k/6.;}
float wax(float3 p,thread const float4 *b){
 float d=1e3;
 for(int i=0;i<9;i++){float3 e=p-b[i].xyz;d=blend(d,length(e*float3(1.,.86,1.))-b[i].w,.42);}
 return d;
}
float3 lava(Scene s){
 float4 b[9];
 for(int i=0;i<9;i++){
 float k=float(i),a=hash2(float2(k,3.)),z=hash2(float2(k,8.)),side=i%2==0?-1.:1.;
 float go=s.t*(.10+.07*a)+k*2.4;
 b[i]=float4(side*(.42+1.25*a)*s.wide/1.78+.16*sin(go*1.3+k),1.25*sin(go),.35*sin(k*4.+go*.7),(.20+.24*z)*s.zoom);
 }
 b[7]=float4(-.9*s.wide/1.78+.3*sin(s.t*.09),1.30,.1,.62);b[8]=float4(1.0*s.wide/1.78+.25*cos(s.t*.08),-1.28,.1,.55);
 float3 ro=float3(s.uv,-2.),p=ro;float d=0,z=0,near=1e3;
 for(int i=0;i<34;i++){
 p=ro+float3(0,0,z);d=wax(p,b)+.012*sin(p.x*7.+s.t*.6)*sin(p.y*6.-s.t*.5);
 near=min(near,d);
 if(d<.003||z>3.6) break;
 z+=d*.92;
 }
 float up=.5+.5*s.p.y;
 float3 bg=mix(s.D,s.A,.7)*(.02+.16*up*up)+s.A*exp(-max(near,0.)*5.)*.20*(.3+up);
 float in=smoothstep(.012,.002,near);
 if(in<=0.) return bg*around(s,.2,1.1,.35);
 float2 e=float2(.012,0);
 float3 n=normalize(float3(wax(p+e.xyy,b)-wax(p-e.xyy,b),wax(p+e.yxy,b)-wax(p-e.yxy,b),wax(p+e.yyx,b)-wax(p-e.yyx,b)));
 float face=saturate(-n.z),f=pow(1.-face,3.);
 float low=.5+.5*n.y;
 float inner=wax(p+float3(0,0,.42)+n*-.05,b);  // how much wax lies behind this point
 float thin=smoothstep(-.42,.05,inner);
 float3 c=mix(s.D,s.A,.75)*(.06+.20*low);
 c+=s.A*pow(low,2.2)*.75+s.B*pow(low,6.)*.60*(.4+.6*up);
 c+=mix(s.A,s.B,.5)*thin*f*.75;
 float3 r=reflect(float3(0,0,1),n);
 float box=smoothstep(.12,.0,abs(r.x+.45)-.20)*smoothstep(.15,.0,abs(r.y+.62)-.18);
 float strip=smoothstep(.06,.0,abs(r.x-.72)-.05)*smoothstep(.2,.0,abs(r.y+.05)-.42);
 c+=s.ice*(box*.62+strip*.30)*(.35+.65*f+.3)+s.B*f*.18;
 return mix(bg,c,in)*around(s,.2,1.1,.42);
}
// Rain: fogged glass, beads that bend the city upside down, runners that wipe a clear track.
constant float3 farLamps[5]={{.07,.70,.55},{.24,.93,.05},{.80,.86,.35},{.95,.38,.10},{.62,.98,0.}};
float3 city(float2 q,Scene s,float blur){
 float3 c=mix(s.D,s.A,.6)*(.03+.12*bell((q.y-.75)/.75));
 // Most of the city is only a wash of colour now.
 c+=s.A*.34*bell(length((q-float2(-1.35+.12*sin(s.t*.07),.55))*float2(1.,1.25))/.80);
 c+=mix(s.B,s.A,.35)*.30*bell(length((q-float2(1.30+.10*cos(s.t*.06),.25))*float2(1.,1.1))/.75);
 c+=mix(s.D,s.A,.35)*.30*bell(length((q-float2(.15+.15*sin(s.t*.05+2.),1.05))*float2(.8,1.3))/.70);
 for(int i=0;i<5;i++){
 float k=float(i),a=farLamps[i].x,b=farLamps[i].y,z=farLamps[i].z;
 float2 at=float2((a*2.-1.)*1.95+.05*sin(s.t*.12+k),mix(-.62,1.0,b)+.03*sin(s.t*.1+k*2.));
 float r=mix(.10,.26,z)*blur,d=length(q-at);
 if(d>r*1.1) continue;
 float disc=smoothstep(r*1.03,r*mix(.90,.60,s.soft),d)*(.60+.40*smoothstep(r*.45,r*.93,d));
 float tw=.72+.28*sin(s.t*(.3+.4*a)+k*2.6);
 float3 tone=i%4==0?s.B:i%4==1?s.A:i%4==2?mix(s.D,s.A,.35):mix(s.A,s.B,.5);
 c+=tone*disc*tw*mix(.72,.40,z);
 }
 return c;
}
// One sheet of resting beads: xy bends the view, z covers.
float3 beads(float2 q,float n,float k,float t,float most){
 float2 g=turn(q,k*.7+.4)*n+k*9.7,id=floor(g);float3 o=0;
 float2 f=g-id-.5;
 float a=hash2(id+k+3.),b=fract(a*57.31),z=fract(a*913.7);
 float life=fract(t*(.012+.02*z)+b);
 float r=(.10+.30*z*z)*smoothstep(0.,.25,life)*smoothstep(1.,.92,life)*step(1.-most,fract(a*311.9));
 float2 d=turn(f-(float2(a,b)-.5)*(.9-2.*r),-(k*.7+.4));
 float m=length(d*float2(1.,.90))*(1.+.13*sin(atan2(d.y,d.x)*3.+a*40.));
 if(r>.01&&m<r) o=float3(d/r,smoothstep(r,r*.86,m));
 return o;
}
float3 rain(Scene s){
 float2 q=s.q;float t=s.t;
 float3 o=beads(q,84.,1.,t,.78);
 float3 m=beads(q,54.,2.,t,.70);if(m.z>0.)o=mix(o,m,m.z);
 m=beads(q,30.,3.,t,.32);if(m.z>0.)o=mix(o,m,m.z);
 float clear=0;
 for(int i=0;i<2;i++){
 float k=float(i),n=i==0?6.5:10.5,x=q.x*n+k*.37,col=floor(x),h=hash2(float2(col,k+2.));
 float run=t*(.045+.06*h)+h*11.,step1=floor(run),p=fract(run);
 float h2=hash2(float2(col,step1+k*7.));
 if(h2<.30) continue;
 // Sticks, then slides.
 float y=-1.35+2.8*(p+.034*sin(p*25.+h*9.)*(1.-p)*smoothstep(0.,.1,p));
 float path=(h2-.5)*.45+.10*sin(q.y*5.+h*30.)+.04*sin(q.y*17.+h*50.);
 float dx=(x-col-.5-path)/n,dy=q.y-y,r=(i==0?.0145:.0105)*(.75+.5*h2);
 float2 d=float2(dx,dy>0.?dy:dy*.62);
 float l=length(d);
 float track=smoothstep(r*.95,r*.55,abs(dx))*smoothstep(0.,-.015,dy)*smoothstep(-1.5,-.1,dy)*smoothstep(1.,.72,p);
 clear=max(clear,track);o.z*=1.-track;
 // Little beads left in the track.
 float by=q.y*46.,bc=floor(by);float2 bd=float2(dx+(hash2(float2(bc,col))-.5)*r*.7,(fract(by)-.5)/46.);
 float br=r*smoothstep(1.,.80,p)*(.12+.30*hash2(float2(bc,col+9.)))*step(.45,hash2(float2(bc,col+4.)));
 float bl=length(bd);
 br*=smoothstep(-.05,-.12,dy)*smoothstep(-1.2,-.8,dy);
 if(br>.0005&&bl<br) o=float3(bd/br,smoothstep(br,br*.8,bl));
 if(l<r) o=mix(o,float3(d/r,1.),smoothstep(r,r*.88,l));
 }
 float3 back=city(s.uv,s,1.25);
 float mist=.5+.5*swirl(q*1.3+float2(t*.03,0));
 // Fog flattens the lights a little; a wiped track shows them clean.
 float3 c=mix(back*.62+mix(s.D,s.A,.7)*(.035+.05*mist),back*1.35,clear);
 if(o.z>0.){
 float2 v=o.xy;float m2=dot(v,v),m=sqrt(m2);
 float here=.10+dot(back,float3(.45));
 float3 in=city(s.uv*.70-v*float2(.70,.60)*(.45+.55*m2)+float2(0,.10),s,.75)*1.35+back*.35;
 in*=1.-.85*smoothstep(.45,1.,m)*smoothstep(.45,-.5,v.y);
 // The light gathers in a soft crescent low inside the drop.
 float moon=smoothstep(.55,.95,length(v-float2(0,-.28)))*smoothstep(1.02,.80,m)*smoothstep(-.1,.7,v.y);
 in+=mix(s.B,s.ice,.35)*moon*here*1.5;
 in+=s.ice*bell(length(v-float2(-.30,-.46))/.13)*(.12+1.1*here);
 c=mix(c,in,o.z);
 }
 return c*around(s,.15,1.10,.34);
}
// The cover's own three colours, each with its own part of the sky.
float3 trio(float3 a,float3 b,float3 d,float h){
 float x=fract(h)*3.,f=fract(x);f=smoothstep(.2,.8,f);
 return x<1.?mix(a,b,f):x<2.?mix(b,d,f):mix(d,a,f);
}
float3 stars(Scene s){
 float3 c=0;float2 q=turn(s.q,s.t*.006);
 float2 p=q*.75+float2(s.t*.018,-s.t*.010);
 float2 a=float2(fbm(p*1.1,4),fbm(p*1.1+31.,4));
 float2 b=float2(fbm(p*1.5+a*1.5+7.,4),fbm(p*1.5+a*1.5+53.,4));
 float gas=saturate(.42+1.25*fbm(p*1.2+b*1.5,5)),vein=pow(saturate(1.-abs(fbm(p*2.2+b*2.0+11.,5))*3.2),3.);
 // Every part of the sky gets its own neighbouring hues, drifting slowly.
 float hue=q.x*.21+q.y*.13+.55*a.x+.42*b.y+s.t*.006;
 float3 A=s.A,B=s.B,D=s.D;
 s.A=trio(A,B,D,hue*1.3);s.B=mix(trio(A,B,D,hue*1.3+.12),float3(1),.12);s.D=trio(A,B,D,hue*1.3-.12);s.ice=mix(s.B,float3(1),.45);
 float dark=smoothstep(.10,.62,.5+1.1*b.y+.35*a.x);
 float band=.18+.95*bell((q.y*.8+q.x*.34+.35*a.y)/.62);
 float3 cloud=mix(s.D*.7,s.A,smoothstep(.25,.62,gas));
 cloud=mix(cloud,s.B,smoothstep(.55,.95,gas+.3*b.x));
 c+=cloud*gas*gas*dark*band*1.75+mix(s.B,s.ice,.4)*vein*gas*band*dark*.38;
 c*=around(s,.10,1.05,.34);
 for(int i=0;i<6;i++){
 float k=float(i),z=fract(k/6.+s.t*.011),n=mix(13.,1.6,z);
 float2 g=q*n+k*31.7,id=floor(g),f=g-id-.5;
 float r1=hash2(id+k),r2=fract(r1*57.31),r3=fract(r1*913.7);
 float2 d=(f-(float2(r1,r2)-.5)*.7)/n;
 if(dot(d,d)*n*n>.0289||fract(r1*311.9)<.35) continue;
 float size=(.0011+.0030*pow(r3,6.))*(.7+1.3*z);
 float fade=smoothstep(0.,.25,z)*smoothstep(1.,.82,z),tw=.75+.25*sin(s.t*(.6+r1)+r2*40.);
 float m=dot(d,d)/(size*size),edge=smoothstep(.17/n,.02/n,length(d));
 float star=exp(-m)+.16*r3*r3/(1.+m*.16)*edge;
 float big=step(.90,r3);
 star+=big*edge*.42*(exp(-abs(d.x)/(size*.45))*exp(-abs(d.y)/(size*8.))+exp(-abs(d.y)/(size*.45))*exp(-abs(d.x)/(size*8.)));
 c+=mix(float3(1.,.97,.93),trio(A,B,D,r2*3.),.15+.60*r1)*star*(.25+1.3*r3*r3)*tw*fade;
 }
 return c;
}
// Pink, red, amber, emerald, blue and violet around a circle. Chosen by hand, so none turns to mud.
constant float3 hues[6]={{1.,.16,.55},{1.,.14,.10},{1.,.52,.12},{.05,.88,.48},{.08,.46,1.},{.52,.18,1.}};
float3 wheel(float h){
 float x=fract(h)*6.;int i=int(x);float f=x-float(i);
 return mix(hues[i%6],hues[(i+1)%6],f*f*(3.-2.*f));
}
float3 galaxy(Scene s){
 float3 c=0;float2 q=turn(s.q,s.t*.006);
 float2 p=q*.75+float2(s.t*.018,-s.t*.010);
 float2 a=float2(fbm(p*1.1,4),fbm(p*1.1+31.,4));
 float2 b=float2(fbm(p*1.5+a*1.5+7.,4),fbm(p*1.5+a*1.5+53.,4));
 float gas=saturate(.42+1.25*fbm(p*1.2+b*1.5,5)),vein=pow(saturate(1.-abs(fbm(p*2.2+b*2.0+11.,5))*3.2),3.);
 // Every part of the sky gets its own neighbouring hues, drifting slowly.
 float hue=q.x*.21+q.y*.13+.55*a.x+.42*b.y+s.t*.006;
 float3 lead=s.A;s.A=mix(lead,wheel(hue),s.mix);s.B=mix(mix(lead,wheel(hue+.10),s.mix),float3(1),.14);s.D=mix(lead,wheel(hue-.10),s.mix);s.ice=mix(s.B,float3(1),.45);
 float dark=smoothstep(.10,.62,.5+1.1*b.y+.35*a.x);
 float band=.18+.95*bell((q.y*.8+q.x*.34+.35*a.y)/.62);
 float3 cloud=mix(s.D*.7,s.A,smoothstep(.25,.62,gas));
 cloud=mix(cloud,s.B,smoothstep(.55,.95,gas+.3*b.x));
 c+=cloud*gas*gas*dark*band*1.75+mix(s.B,s.ice,.4)*vein*gas*band*dark*.38;
 c*=around(s,.10,1.05,.34);
 for(int i=0;i<6;i++){
 float k=float(i),z=fract(k/6.+s.t*.011),n=mix(13.,1.6,z);
 float2 g=q*n+k*31.7,id=floor(g),f=g-id-.5;
 float r1=hash2(id+k),r2=fract(r1*57.31),r3=fract(r1*913.7);
 float2 d=(f-(float2(r1,r2)-.5)*.7)/n;
 if(dot(d,d)*n*n>.0289||fract(r1*311.9)<.35) continue;
 float size=(.0011+.0030*pow(r3,6.))*(.7+1.3*z);
 float fade=smoothstep(0.,.25,z)*smoothstep(1.,.82,z),tw=.75+.25*sin(s.t*(.6+r1)+r2*40.);
 float m=dot(d,d)/(size*size),edge=smoothstep(.17/n,.02/n,length(d));
 float star=exp(-m)+.16*r3*r3/(1.+m*.16)*edge;
 float big=step(.90,r3);
 star+=big*edge*.42*(exp(-abs(d.x)/(size*.45))*exp(-abs(d.y)/(size*8.))+exp(-abs(d.y)/(size*.45))*exp(-abs(d.x)/(size*8.)));
 c+=mix(float3(1.,.97,.93),mix(lead,wheel(r2*3.),s.mix),.15+.60*r1)*star*(.25+1.3*r3*r3)*tw*fade;
 }
 return c;
}
// Folds: big curled sheets of colour sliding over each other.
float3 folds(Scene s){
 float2 q=turn(s.q,1.12);
 float3 c=mix(s.D,s.A,.4)*.05;
 for(int i=0;i<8;i++){
 float k=float(i),x=q.x*(1.-.03*k);
 float top=-1.95+.50*k+.30*sin(x*1.05+s.t*.17+k*.75)+.13*sin(x*2.1-s.t*.21+k*1.7)+.10*sin(s.t*.13+k*2.);
 float h=q.y-top;
 c*=1.-.80*exp(-max(-h,0.)*(6.5-3.*s.soft))*step(h,0.);
 float across=.5+.5*sin(x*.9+k*1.3+s.t*.11);
 float3 tone=mix(mix(s.D,s.A,.45+.55*across),s.B,.65*smoothstep(.45,1.,across)*(i%2==0?1.:.45));
 float3 sheet=tone*(.035+.80*exp(-max(h,0.)*3.3)*(.30+.70*across))+mix(tone,s.ice,.5)*exp(-max(h,0.)*42.)*.38*across;
 c=mix(c,sheet,smoothstep(-.003,.003,h));
 }
 return c*around(s,.15,1.10,.34);
}
// Chrome: liquid metal under studio lights.
float melt(float2 q,float t){
 float2 a=float2(swirl(q*.8+float2(.06*t,.04*t)),swirl(q*.8+float2(-.05*t,.05*t)+31.));
 return swirl(q*.85+a*1.5+float2(.03*t,-.05*t)+3.)+.32*swirl(q*1.7+a*2.2+17.);
}
float3 chrome(Scene s){
 float2 q=s.q*.86;float e=.005,h=melt(q,s.t);
 float2 g=(float2(melt(q+float2(e,0),s.t),melt(q+float2(0,e),s.t))-h)/e;
 float3 n=normalize(float3(-g*.95,1.));
 // Smooth studio lights, so every bend of the metal runs from black through colour to a hot edge.
 float x=n.y*4.6+n.x*2.3+s.p.y*.35,y=n.x*4.4-n.y*1.7+s.p.x*.35;
 float a=.5+.5*cos(x-2.5),b=.5+.5*cos(y+2.4);
 float tight=mix(2.2,1.2,s.soft);
 float3 c=mix(s.D,s.A,.6)*.03+s.A*pow(a,4.*tight)*.62+mix(s.A,s.B,.75)*pow(a,11.*tight)*.62+s.ice*pow(a,46.*tight)*.62;
 c+=mix(s.D,s.A,.35)*pow(b,6.*tight)*.40+s.B*pow(b,30.*tight)*.45;
 c*=.55+.45*smoothstep(-.5,.4,h);
 return c*around(s,.12,1.12,.34);
}
// Oil: thin film on black water.
float3 oil(Scene s){
 float2 q=s.q*.85;float t=s.t;
 float2 a=float2(swirl(q*.9+float2(.05*t,.03*t)),swirl(q*.9+float2(-.04*t,.05*t)+31.));
 float2 b=float2(swirl(q*1.3+a*2.2+float2(-.03*t,.04*t)+7.),swirl(q*1.3+a*2.2+53.));
 float h=swirl(q*.9+b*2.1+a)+.10*swirl(q*4.+b*5.);
 float ph=h*3.6+a.x*1.0+t*.02;
 float3 w=.5+.5*cos(2.*M_PI_F*(ph+float3(0.,.33,.67)));w=pow(w,float3(4.5));
 float3 film=(s.A*w.x+s.B*w.y+mix(s.D,s.ice,.18)*w.z*.75);
 float lit=smoothstep(-.35,.55,b.x+.45*a.y+.15);
 float glint=pow(saturate(1.-abs(h-.12)*4.),6.);
 return (film*(.03+.97*lit*lit)*.92+s.ice*glint*.16)*around(s,.15,1.10,.32);
}
// Strands: thousands of fine threads combed by a current.
float3 strands(Scene s){
 float2 q=turn(s.q,-.32);float t=s.t;
 float2 a=float2(swirl(q*.55+float2(.05*t,.02*t)),swirl(q*.55+float2(-.04*t,.04*t)+31.));
 float v=q.y+.75*a.y+.22*sin(q.x*1.2+a.x*3.+t*.12),along=q.x+.5*a.x;
 float w=length(float2(dfdx(v),dfdy(v)));
 float tuft=line(v*7.+.4*swirl(float2(along*.8,v*2.)),1.);
 float fine=line(v*58.+.8*tuft,2.),hair=line(v*150.,3.);
 fine=mix(fine,.5,smoothstep(.25,.6,w*58.));hair=mix(hair,.5,smoothstep(.25,.6,w*150.));
 float fibre=.20+.55*fine*fine+.55*hair*hair*fine;
 float slope=cos(v*5.2+1.7*a.x+t*.10);
 float sheen=pow(saturate(.5+.5*sin(along*2.1+tuft*1.5+slope*.9-t*.22)),5.);
 float body=.10+.90*smoothstep(-.5,.9,slope);
 float3 tone=mix(s.A,s.B,smoothstep(.30,.75,.5+.9*a.x+.25*(tuft-.5)));
 float3 c=tone*fibre*body*(.16+1.15*sheen)*1.25+s.ice*hair*hair*fine*sheen*sheen*body*.75;
 return c*around(s,.15,1.10,.34);
}
float3 light(float2 st,float t,constant float4 *u){
 int mode=int(u[6].z);
 if(mode==17) return 0;
 Scene s;
 s.p=st*2.-1.;
 s.wide=min(2.3,u[6].w);
 s.uv=float2(s.p.x*s.wide,s.p.y);
 s.zoom=u[8].y;
 s.q=turn(s.uv,u[8].z)/s.zoom;
 s.t=t;s.soft=saturate(u[4].w);s.hole=u[8].x;s.beat=u[8].w;s.mix=u[9].x;
 s.A=pigment(u[2].rgb,1.55);
 s.B=mix(s.A,pigment(u[3].rgb,1.48),u[9].x);
 s.D=mix(s.A,mix(pigment(u[1].rgb,1.48),s.A,.23),u[9].x);
 s.ice=mix(s.B,float3(1),.34);
 if(mode==7) return plates(s);
 float3 c=0;
 switch(mode){
 case 1:c=silk(s);break;
 case 3:c=prism(s);break;
 case 6:c=ink(s);break;
 case 10:c=contours(s);break;
 case 12:c=folds(s);break;
 case 13:c=lava(s);break;
 case 14:c=rain(s);break;
 case 15:c=stars(s);break;
 case 18:c=chrome(s);break;
 case 19:c=oil(s);break;
 case 20:c=strands(s);break;
 case 21:c=galaxy(s);break;
 }
 c=max(mix(float3(dot(c,float3(.22,.68,.1))),c,u[4].y),0.);
 c*=u[4].z*(1.+.12*u[5].x+.70*s.beat);
 // Hue-preserving shoulder, so bright areas stay coloured instead of clipping.
 c/=.94+.42*max(max(c.r,c.g),c.b);
 // Grey and cream covers stop well short of white, where the words live.
 c*=1.-.32*smoothstep(.25,.70,min(min(c.r,c.g),c.b));
 return .006+u[0].rgb*.05+c;
}
struct Screen {float4 position [[position]];float2 uv;};
vertex Screen screenVertex(uint i [[vertex_id]]) {
 float2 q=float2(i&1,i>>1);
 return {float4(q.x*2-1,1-q.y*2,0,1),q};
}
struct Paper {float4 color [[color(0)]];};
// Low-resolution light field. Near the end of a lap it dissolves into the start of the next.
fragment float4 lightFragment(Screen v [[stage_in]],constant float4 *u [[buffer(0)]]){
 float3 c=0;
 int laps=u[9].z>0.?2:1;
 for(int i=0;i<laps;i++) c+=light(v.uv,u[4].x-u[9].w*float(i),u)*(i>0?u[9].z:1.-u[9].z);
 return float4(c+(hash2(v.position.xy)-.5)/1023.,1);
}
// One printing plate: a rotated grid whose dots grow until they meet and leave round holes.
float plate(float2 xy,float cell,float a,float ink){
 float2 g=turn(xy,a)*(2.*M_PI_F/cell);
 float w=2.2/cell;
 return smoothstep(-w,w,ink*1.16-.10-(.5-.25*(cos(g.x)+cos(g.y))));
}
// Light field at native resolution. The halftone is only cut here, where the dots stay round.
float3 develop(texture2d<float> field,float2 uv,float2 at,float across,constant float4 *u){
 constexpr sampler s(filter::linear,address::clamp_to_edge);
 float3 c=field.sample(s,uv).rgb;
 if(int(u[6].z)==7){
 float cell=max(u[8].y/across/88.,7.);
 float2 ink=c.rg;
 float3 A=pigment(u[2].rgb,1.55),B=mix(A*.5,pigment(u[3].rgb,1.48),u[9].x);
 float2 xy=at-.5/across;
 float a=plate(xy,cell,u[8].z+.26,ink.r),b=plate(xy,cell,u[8].z+1.05,ink.g);
 c=A*a*.80*(1.-.55*b)+B*b*.62;
 c=max(mix(float3(dot(c,float3(.22,.68,.1))),c,u[4].y),0.)*u[4].z*(1.+.60*u[8].w);
 c=.006+u[0].rgb*.05+c/(.94+.42*max(max(c.r,c.g),c.b));
 }
 return c;
}
// Plus coarse film grain that lives in the lit areas. While one backdrop gives way to another,
// field and u hold the new one, gone and w the old one, and u[6].y runs from 0 to 1.
fragment Paper backdropFragment(Screen v [[stage_in]],texture2d<float> field [[texture(0)]],texture2d<float> gone [[texture(1)]],constant float4 *u [[buffer(0)]],constant float4 *w [[buffer(1)]]){
 float across=length(float2(dfdx(v.uv.x),dfdy(v.uv.x)));
 float3 c=develop(field,v.uv,v.position.xy,across,u);
 if(u[6].y>0.){
 // The new light seeps in like ink, in places first, instead of fading flat.
 float2 p=float2((v.uv.x-.5)*u[6].w,v.uv.y-.5);
 // Folded sines instead of noise: this runs for every pixel of the screen.
 float2 b=p+.21*sin(p.yx*float2(5.3,4.1)+float2(1.7,.4));
 float n=sin(b.x*4.3+1.1)*sin(b.y*5.1+2.3)+.45*sin(b.x*9.7-b.y*7.9);
 float early=.5*smoothstep(-1.1,1.1,n);
 c=mix(develop(gone,v.uv,v.position.xy,across,w),c,smoothstep(early,early+.5,u[6].y));
 }
 float2 cell=floor(v.position.xy/max(1.,u[7].z));
 float seed=floor(u[7].w);
 float g=hash2(cell+seed*float2(17.3,9.1))-.5,g2=hash2(cell*1.7+seed*float2(3.1,23.7)+91.)-.5;
 float level=max(max(c.r,c.g),c.b);
 c*=1.+(g+g2)*u[7].y*.78;
 c+=(g+.5*g2)*u[7].y*.05*smoothstep(0.,.35,level);
 c-=max(min(min(c.r,c.g),c.b)-.95,0.);  // no grain may flash pure white
 c+=(hash2(v.position.xy)-.5)/255.;
 return {float4(max(c,0.),1)};
}

// ---- Letters ----
struct Glyph {
 float4 uv;      // atlas rectangle
 float4 rect;    // em rectangle inside the word
 float4 move;    // dx dy rotation scale, per letter
 float4 word;    // centre x y, em size x y
 float4 turn;    // rx ry rz shear
 float4 warp;    // globe, arc, wave, phase
 float4 ink;     // rgb alpha
 float4 fx;      // weight, softness, outline, kind (0 letter, 1 card)
 float4 more;    // depth, pivot radius, clip low, clip high
 float4 misc;    // layer, globe tilt, taper, seed
 float4 cam;     // pan x y, zoom, roll
};
struct Ink {float4 position [[position]];float2 uv;float2 em;float4 color;float4 fx;float2 clip;float2 card [[flat]];float layer [[flat]];};
constant int GX=8,GY=6;
vertex Ink glyphVertex(uint i [[vertex_id]],uint n [[instance_id]],constant Glyph *glyphs [[buffer(0)]],constant float4 *view [[buffer(1)]]){
 Glyph g=glyphs[n];
 // Two triangles per cell. The grid lets letters bend.
 uint cell=i/6,corner=i%6;
 float2 o=float2(corner==1||corner==3||corner==4,corner==2||corner==4||corner==5);
 float2 q=(float2(cell%GX,cell/GX)+o)/float2(GX,GY);
 float2 p=mix(g.rect.xy,g.rect.zw,q),mid=(g.rect.xy+g.rect.zw)*.5;
 float2 em=p;
 p=turn((p-mid)*g.move.w,g.move.z)+mid+g.move.xy;
 p.x+=g.turn.w*p.y;
 p*=g.word.zw;
 p.y*=1.+g.misc.z*p.x*p.x;
 p.y+=g.warp.y*p.x*p.x+g.warp.z*sin(p.x*4.+g.warp.w);
 float3 P=float3(p,g.more.x+g.more.y);
 float c=cos(g.turn.z),s=sin(g.turn.z);
 P.xy=float2(c*P.x-s*P.y,s*P.x+c*P.y);
 c=cos(g.turn.x);s=sin(g.turn.x);
 P.yz=float2(c*P.y+s*P.z,-s*P.y+c*P.z);
 c=cos(g.turn.y);s=sin(g.turn.y);
 P.xz=float2(c*P.x+s*P.z,-s*P.x+c*P.z);
 P.z-=g.more.y;
 if(g.warp.x>0.){
  // Wrap the word around a sphere seen from slightly above.
  float k=g.warp.x,lon=(P.x+g.word.x)*k,lat=clamp((P.y+g.word.y)*k,-1.5,1.5);
  float3 S=float3(sin(lon)*cos(lat),sin(lat),cos(lon)*cos(lat))/k*(1.+P.z*k);
  c=cos(g.misc.y);s=sin(g.misc.y);
  P=float3(S.x,c*S.y-s*S.z,s*S.y+c*S.z);
  P.y+=s/k;P.z-=c/k;
 }else P.xy+=g.word.xy;
 float w=max(.04,1.-P.z*.42);
 P.xy=turn(P.xy,g.cam.w)*g.cam.z+g.cam.xy*w;
 float2 at=P.xy*view[0].z+view[0].xy*w;
 Ink v;
 v.position=float4(at.x/view[0].w,at.y,0,w);
 v.uv=mix(g.uv.xy,g.uv.zw,q);
 v.em=em;v.color=g.ink;v.fx=g.fx;v.clip=g.more.zw;v.layer=g.misc.x;
 v.card=(g.rect.zw-g.rect.xy)*.5;
 return v;
}
struct Plates {half4 back [[color(1)]];half4 front [[color(2)]];};
fragment Plates glyphFragment(Ink v [[stage_in]],texture2d<float> atlas [[texture(0)]]){
 constexpr sampler s(filter::linear,mip_filter::linear,address::clamp_to_edge);
 float a;
 if(v.fx.w>.5){
  float2 q=abs(v.em)-v.card+.05;
  float d=.05-length(max(q,0.))-min(max(q.x,q.y),0.)-.012;
  a=saturate(d/max(fwidth(d),1e-5)+.5);
 }else{
  float d=(atlas.sample(s,v.uv).r-.5)*.25;
  float edge=d+v.fx.x;
  if(v.fx.z>0.)edge=v.fx.z-abs(edge);
  float aa=max(fwidth(d),1e-5);
  a=v.fx.y>.0005 ? smoothstep(-v.fx.y,v.fx.y,edge):saturate(edge/aa+.5);
 }
 float cut=max(fwidth(v.em.y),1e-5);
 a*=saturate((v.em.y-v.clip.x)/cut+.5)*saturate((v.clip.y-v.em.y)/cut+.5);
 half4 c=half4(float4(v.color.rgb,1)*a*v.color.a);
 Plates o;
 o.back=v.layer<.5 ? c:half4(0);
 o.front=v.layer<.5 ? half4(0):c;
 return o;
}
#if TILES
// The two ink plates live only in tile memory. Normalise overlaps and lay them on the paper.
fragment Paper mergeFragment(Screen v [[stage_in]],half4 back [[color(1)]],half4 front [[color(2)]],constant float4 *view [[buffer(1)]]){
 float4 b=float4(back)/max(1.,float(back.a)),f=float4(front)/max(1.,float(front.a));
 return {(f+b*(1.-f.a))*view[1].x};
}
#else
// Intel graphics can't read back what they are drawing, so the plates are ordinary textures there.
fragment Paper mergeFragment(Screen v [[stage_in]],texture2d<float> backs [[texture(0)]],texture2d<float> fronts [[texture(1)]],constant float4 *view [[buffer(1)]]){
 uint2 at=uint2(v.position.xy);
 float4 b=backs.read(at),f=fronts.read(at);
 b/=max(1.,b.a);f/=max(1.,f.a);
 return {(f+b*(1.-f.a))*view[1].x};
}
#endif
// The small label of a song without words: its shade, its lines of text, and four little bars.
struct Tag {float4 rect;float4 look;float4 bars;}; // rect in 0...1 of the picture, y down; look: how visible, what (0 shade, 1 text, 2 bars), size in pixels
struct Tagged {float4 position [[position]];float2 at;};
vertex Tagged labelVertex(uint i [[vertex_id]],constant Tag &g [[buffer(0)]]){
 float2 q=float2(i&1,i>>1),p=g.rect.xy+q*g.rect.zw;
 return {float4(p.x*2.-1.,1.-p.y*2.,0,1),q};
}
fragment float4 labelFragment(Tagged v [[stage_in]],texture2d<float> words [[texture(0)]],constant Tag &g [[buffer(0)]]){
 constexpr sampler s(filter::linear,address::clamp_to_zero);
 if(g.look.y>1.5){
  float n=v.at.x*4.,i=clamp(floor(n),0.,3.),h=g.bars[int(i)];
  float2 px=g.look.zw/float2(4.,1.);
  float2 d=abs(float2(n-i-.5,1.-v.at.y-h*.5))*px-float2(.27,h*.5)*px+.27*px.x;
  float e=length(max(d,0.))+min(max(d.x,d.y),0.)-.27*px.x;
  return float4(.96,.95,.92,1)*saturate(.5-e)*g.look.x;
 }
 if(g.look.y>.5)return words.sample(s,v.at)*g.look.x;
 float2 q=(v.at-.5)*3.3;
 return float4(0,0,0,saturate(.62*g.look.x*max(exp(-dot(q,q)*2.2)-.0025,0.)+(hash2(v.position.xy)-.5)/255.));
}
