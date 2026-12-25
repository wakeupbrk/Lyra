// ---- Bodies ----
// Letters as things you could pick up. Their outlines are poured into one field; inside it a skin is
// blown up exactly like a balloon (the height squared solves Laplace u = -4 times the pressure), and
// light is traced over the result. Everything the choreography does to flat letters it does to these.
// Units: the frame is two high, its middle is zero.
struct Mass {float4 ink [[color(0)]];float2 press [[color(1)]];};
fragment Mass massFragment(Ink v [[stage_in]],texture2d<float> atlas [[texture(0)]],constant float4 *view [[buffer(1)]]){
 float k=view[1].y,z=v.size/max(.05,1.-v.depth*.42),d,a=saturate(v.color.a*view[1].w);
 if(v.fx.w>1.5) d=v.card.x*.42-length(v.em);
 else if(v.fx.w>.5){float2 q=abs(v.em)-v.card+.05;d=.05-length(max(q,0.))-min(max(q.x,q.y),0.);}
 else{
  d=outline(atlas,v)+v.fx.x;
  if(v.life.y>0.) d-=v.life.y*(.15+.10*swirl(v.em*6.+v.life.z));
  if(v.fx.z>0.) d=max(v.fx.z,.016)-abs(d);
 }
 // One piece of a letter that breaks: as long as it lies in its place, all of them together are the letter.
 float mine=1.;
 if(v.piece.w>0.){
  int2 id=int2(v.piece.xy);float2 c=seat(id,v.piece.w);float edge=1e3;
  for(int y=-2;y<=2;y++)for(int x=-2;x<=2;x++) if(x!=0||y!=0){
   float2 o=seat(id+int2(x,y),v.piece.w);edge=min(edge,dot(v.em-(c+o)*.5,normalize(c-o)));
  }
  // A closed crack needs a sharp border, an open one a soft edge like that of any letter.
  mine=mix(saturate(edge/max(fwidth(edge),1e-5)+.5),1.,max(v.round,1.-smoothstep(.0,.05,v.piece.z)));
  float deep=(atlas.sample(inkwell,v.uv+(c-v.em)*v.grain).r-.5)*.25;
  // Splinters too thin to be drawn well are left out.
  d=mix(min(d,edge+v.piece.z)-.012*(1.-v.piece.z/.12),clamp(deep+.035,0.,.115)-length(v.em-c),v.round);
 }
 // What fades gets thinner until there is nothing left of it.
 d-=pow(1.-a,1.8)*.13+min(v.fx.y,.08)*.35;
 float low=exp(-.125*z*k),cut=max(fwidth(v.em.y),1e-5);
 float p=max(0.,(exp(min(d*z,.09)*k)-low)/(1.-low))/view[1].w*smoothstep(0.,.12,a);
 p*=mine;
 if(v.fx.w<.5) p*=saturate((v.em.y-v.clip.x)/cut+.5)*saturate((v.clip.y-v.em.y)/cut+.5);
 Mass m;m.ink=float4(v.color.rgb*p,p);m.press=float2(v.pump*mix(.35,1.,a)*p,p);
 return m;
}
struct Bulk {
 float4 size;   // aspect, eye distance, half the depth of the block, pixels in one unit
 float4 turn;   // cos sin of the turn to the side, cos sin of the nod
 float4 mass;   // k of the field, steps, opacity, wobble
 float4 heart;  // what everything turns around, how open clear bodies are
};
constexpr sampler pond(filter::linear,address::clamp_to_edge);
kernel void bodySeed(texture2d<float> mass [[texture(0)]],texture2d<float> press [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],constant float4 &k [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 if(g.x>=out.get_width()||g.y>=out.get_height()) return;
 float2 uv=(float2(g)+.5)/float2(out.get_width(),out.get_height());
 float p=mass.sample(pond,uv).a;
 float d=log(max(p,1e-4))/k.x,cell=2./float(out.get_height());
 float2 q=press.sample(pond,uv).xy;
 // how much of the cell is inside, how hard it is blown, and how far outside it lies
 out.write(float4(saturate(d/cell+.5),q.y>1e-4?q.x/q.y:0.,d,0),g);
}
kernel void bodyShrink(texture2d<float> in [[texture(0)]],texture2d<float,access::write> out [[texture(1)]],uint2 g [[thread_position_in_grid]]){
 if(g.x>=out.get_width()||g.y>=out.get_height()) return;
 float2 px=1./float2(in.get_width(),in.get_height()),uv=(float2(g)*2.+1.)*px;
 out.write(in.sample(pond,uv),g);
}
kernel void bodyLift(texture2d<float> coarse [[texture(0)]],texture2d<float> seed [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],uint2 g [[thread_position_in_grid]]){
 if(g.x>=out.get_width()||g.y>=out.get_height()) return;
 float2 uv=(float2(g)+.5)/float2(out.get_width(),out.get_height());
 out.write(coarse.sample(pond,uv)*smoothstep(0.,.5,seed.read(g).x),g);
}
kernel void bodyRelax(texture2d<float> in [[texture(0)]],texture2d<float> seed [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],uint2 g [[thread_position_in_grid]]){
 uint w=out.get_width(),h=out.get_height();
 if(g.x>=w||g.y>=h) return;
 float2 s=seed.read(g).xy;
 if(s.x<=0.){out.write(float4(0),g);return;}
 float cell=2./float(h);
 float u=in.read(uint2(max(g.x,1u)-1,g.y)).x+in.read(uint2(min(g.x+1,w-1),g.y)).x+in.read(uint2(g.x,max(g.y,1u)-1)).x+in.read(uint2(g.x,min(g.y+1,h-1))).x;
 out.write(float4(s.x*(u*.25+cell*cell*s.y)),g);
}
// Outside, the skin goes on below zero, so there is an edge to measure from.
kernel void bodySkin(texture2d<float> in [[texture(0)]],texture2d<float> seed [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],uint2 g [[thread_position_in_grid]]){
 if(g.x>=out.get_width()||g.y>=out.get_height()) return;
 // Taken over a few cells, or a leaning edge has steps, and a wall seen from the side shows them as ribs.
 int2 top=int2(out.get_width(),out.get_height())-1;float sum=0;
 for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){
  uint2 q=uint2(clamp(int2(g)+int2(x,y),int2(0),top));
  float u=in.read(q).x;
  u/=1.+u/.030;  // a very wide stroke does not become a ball
  sum+=(u+.10*min(seed.read(q).z,0.))*float((2-abs(x))*(2-abs(y)));
 }
 out.write(float4(sum/16.),g);
}
// Which way the skin slopes, from all the cells around: d/dx, d/dy, height squared.
kernel void bodySlope(texture2d<float> skin [[texture(0)]],texture2d<float,access::write> out [[texture(1)]],uint2 g [[thread_position_in_grid]]){
 int w=out.get_width(),h=out.get_height();
 if(int(g.x)>=w||int(g.y)>=h) return;
 const float k[3]={1.,.66,.20};
 float3 s=0;float all=0,down=0;
 for(int y=-2;y<=2;y++) for(int x=-2;x<=2;x++){
  float m=k[abs(x)]*k[abs(y)],u=skin.read(uint2(clamp(int(g.x)+x,0,w-1),clamp(int(g.y)+y,0,h-1))).x;
  s+=float3(float(x),-float(y),1.)*u*m;all+=m;down+=m*float(x*x);
 }
 out.write(float4(s.xy/down*float(h)*.5,s.z/all,0),g);
}
// The picture behind, small: out of focus it makes a better mirror than sharp.
kernel void bodySoft(texture2d<float> behind [[texture(0)]],texture2d<float> gone [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],constant float4 &k [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 float2 n=float2(out.get_width(),out.get_height()),uv=(float2(g)+.5)/n;
 if(any(float2(g)>=n)) return;
 float3 c=0;
 for(int y=0;y<3;y++) for(int x=0;x<3;x++){
  float2 q=uv+(float2(x,y)-1.)/n*.66;float3 a=behind.sample(pond,q).rgb;
  c+=k.y<1.?mix(gone.sample(pond,q).rgb,a,smoothstep(.15,.85,k.y)):a;
 }
 out.write(float4(c/9.,1),g);
}
kernel void bodyPeak(texture2d<float> skin [[texture(0)]],texture2d<float,access::write> out [[texture(1)]],uint2 g [[thread_position_in_grid]]){
 if(g.x>=out.get_width()||g.y>=out.get_height()) return;
 uint2 n=uint2(skin.get_width(),skin.get_height()),a=g*n/uint2(out.get_width(),out.get_height()),b=min((g+1)*n/uint2(out.get_width(),out.get_height())+1,n);
 float m=-1;
 for(uint y=a.y;y<b.y;y++) for(uint x=a.x;x<b.x;x++) m=max(m,skin.read(uint2(x,y)).x);
 out.write(float4(m),g);
}
struct Cell {float4 position [[position]];float2 uv;float top [[flat]];};
vertex Cell bodyVertex(uint i [[vertex_id]],uint n [[instance_id]],texture2d<float> peak [[texture(0)]],constant Bulk &b [[buffer(0)]]){
 int w=peak.get_width(),h=peak.get_height(),x=int(n)%w,y=int(n)/w,far=3;
 float m=-1;
 for(int j=-far;j<=far;j++) for(int k=-far;k<=far;k++) m=max(m,peak.read(uint2(clamp(x+k,0,w-1),clamp(y+j,0,h-1))).x);
 Cell c;float2 o=float2(i==1||i==3||i==4,i==2||i==4||i==5);
 c.uv=(float2(x,y)+o)/float2(w,h);
 c.position=m>0.?float4(c.uv.x*2.-1.,1.-c.uv.y*2.,0,1):float4(2,2,0,1);
 c.top=sqrt(max(m,0.))*1.02+b.size.z+.002;
 return c;
}
static float2 seat(float2 p,float asp){return float2(p.x/asp*.5+.5,.5-p.y*.5);}
static float3 spin(float3 p,float4 t){ // from the room into the space of the letters
 p.xz=float2(t.x*p.x-t.y*p.z,t.y*p.x+t.x*p.z);
 p.yz=float2(t.z*p.y-t.w*p.z,t.w*p.y+t.z*p.z);
 return p;
}
static float3 back(float3 p,float4 t){
 p.yz=float2(t.z*p.y+t.w*p.z,-t.w*p.y+t.z*p.z);
 p.xz=float2(t.x*p.x+t.y*p.z,-t.y*p.x+t.x*p.z);
 return p;
}
static float3 bspline(texture2d<float> s,float2 uv){ // rounder than straight lines between the cells
 float2 n=float2(s.get_width(),s.get_height()),p=uv*n-.5,f=fract(p),i=p-f;
 float2 w0=(1.-f)*(1.-f)*(1.-f)/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.,w2=1.-w0-w1-w3;
 float2 g0=w0+w1,g1=w2+w3,a=(i-.5+w1/g0)/n,b=(i+1.5+w3/g1)/n;
 return g0.y*(g0.x*s.sample(pond,a).xyz+g1.x*s.sample(pond,float2(b.x,a.y)).xyz)+g1.y*(g0.x*s.sample(pond,float2(a.x,b.y)).xyz+g1.x*s.sample(pond,b).xyz);
}
static float3 slope(texture2d<float> tilt,float2 p,float asp){return bspline(tilt,seat(p,asp));} // d/dx, d/dy, value
static float gapTo(float3 p,texture2d<float> skin,constant Bulk &b){
 float z=max(abs(p.z)-b.size.z,0.);
 return z*z-skin.sample(pond,seat(p.xy,b.size.x)).x;
}
// Where a ray goes through the skin, between a point outside and one inside.
static float skinAt(float3 ro,float3 rd,float a,float c,texture2d<float> skin,constant Bulk &b){
 float ga=gapTo(ro+rd*a,skin,b),gc=gapTo(ro+rd*c,skin,b);
 for(int i=0;i<5;i++){float m=(a+c)*.5,g=gapTo(ro+rd*m,skin,b);if(g<0.){c=m;gc=g;}else{a=m;ga=g;}}
 return ga-gc>1e-9?a+(c-a)*saturate(ga/(ga-gc)):c;
}
// The room the letters hang in: a wide window above, a tall lamp to the right, the picture all around.
static float slab(float2 p,float2 c,float2 r,float soft_){float2 q=abs(p-c)-r;return smoothstep(soft_,-soft_,max(q.x,q.y));}
static float3 room(float3 r,float2 at,texture2d<float> soft_,constant Finish &f,float blur_){
 float3 deep=pigment(f.tone[2].rgb,1.4),warm=pigment(f.tone[1].rgb,1.2);
 float3 c;
 if(f.room.y>.5){
  // What lies behind the letters, folded around them.
  float2 uv=.5+float2(r.x*.46,-r.y*.46)+(at-.5)*.35;
  constexpr sampler m(filter::linear,address::mirrored_repeat);
  c=soft_.sample(m,uv).rgb*1.55;
  c=mix(c,deep*.30,.18);
 }else{
  // Over a desktop: a dusk of their own, with a lit horizon, so that no side is lost in the dark.
  c=mix(deep*.42,warm*.62,smoothstep(-.8,.9,r.y));
  c+=mix(deep,warm,.5+.5*sin(atan2(r.x,r.z)*2.+1.))*.55*exp(-pow((r.y+.32)/.20,2.));
 }
 c+=mix(warm,float3(1),.35)*.42*smoothstep(-.35,1.,r.y)*smoothstep(-.35,1.,r.y);
 // a big soft light where the camera stands, falling off downwards
 c+=mix(warm,float3(1),.55)*.40*smoothstep(.35,1.,r.z+.35*r.y)*smoothstep(-.75,.35,r.y);
 float s=.05+.30*blur_;
 // lamps, seen as shapes in every curve
 if(r.y>-.2){
  float2 q=r.xz/max(r.y+.35,.12);
  float w=slab(q,float2(-.35,.35),float2(.62,.34),s*1.4)*smoothstep(.12,.30,r.y);
  float bars=1.-.85*slab(float2(q.x,0),float2(-.35,0),float2(.018,1),.02);
  c+=float3(1.,.985,.96)*w*bars*2.9;
 }
 c+=mix(warm,float3(1),.55)*slab(float2(atan2(r.x,r.z),r.y),float2(1.18,.05),float2(.13,.62),s*.7)*1.9;
 c+=mix(deep,float3(1),.25)*slab(float2(atan2(r.x,r.z),r.y),float2(-1.62,-.10),float2(.16,.70),s)*1.1;
 c*=mix(f.room.y>.5?.42:.70,1.,smoothstep(-.95,.1,r.y));
 return c;
}
fragment Paper bodyFragment(Cell v [[stage_in]],texture2d<float> skin [[texture(0)]],texture2d<float> behind [[texture(1)]],texture2d<float> gone [[texture(2)]],texture2d<float> mass [[texture(3)]],texture2d<float> tilt [[texture(4)]],texture2d<float> soft_ [[texture(5)]],constant Bulk &b [[buffer(0)]],constant Finish &f [[buffer(2)]]){
 float asp=b.size.x;
 float3 eye=float3(0,0,b.size.y),aim=float3((v.uv.x*2.-1.)*asp,1.-v.uv.y*2.,0);
 float3 heart=float3(b.heart.xy,0);
 float3 ro=spin(eye-heart,b.turn)+heart,rd=normalize(spin(aim-eye,b.turn));
 // Only the slice that holds letters is worth looking at.
 float inZ=rd.z;if(abs(inZ)<.05) inZ=inZ<0.?-.05:.05;
 float t0=(sign(-inZ)*v.top-ro.z)/inZ,t1=(-sign(-inZ)*v.top-ro.z)/inZ;
 int steps=int(b.mass.y);
 float dt=(t1-t0)/float(steps),t=t0,last=1.,best=1e3,bestT=t0;bool hit=false;
 for(int i=0;i<=steps;i++){
  float g=gapTo(ro+rd*t,skin,b);
  if(g<best){best=g;bestT=t;}
  if(g<0.){hit=true;break;}
  last=g;t+=dt;
 }
 float cover_=1.;
 if(hit){
  t=skinAt(ro,rd,max(t-dt,t0),t,skin,b);
 }else{
  // It may have slipped between two steps: look closer where it came nearest.
  float w=dt*.5;
  for(int i=0;i<5;i++){
   float l=gapTo(ro+rd*(bestT-w),skin,b),r=gapTo(ro+rd*(bestT+w),skin,b);
   if(l<best){best=l;bestT-=w;}else if(r<best){best=r;bestT+=w;}
   w*=.5;
  }
  if(best<0.){hit=true;t=skinAt(ro,rd,bestT-dt,bestT,skin,b);}
 }
 if(!hit){
  // Near misses soften the edge.
  t=bestT;
  float3 s=slope(tilt,(ro+rd*t).xy,asp);
  float z=max(abs((ro+rd*t).z)-b.size.z,0.);
  cover_=saturate(1.-best/max(length(float3(s.xy,2.*z)),1e-3)*b.size.w);
  if(cover_<.01) discard_fragment();
 }
 float3 p=ro+rd*t;
 float3 s=slope(tilt,p.xy,asp);
 float cap=max(abs(p.z)-b.size.z,0.)*sign(p.z);
 float3 n=float3(-s.xy,2.*cap);
 n=length(n)>1e-5?normalize(n):float3(0,0,1);
 if(dot(n,rd)>0.) n=normalize(n-rd*dot(n,rd)*1.02);
 float4 m=mass.sample(pond,seat(p.xy,asp));
 float3 ink=m.rgb/max(m.a,1e-4);
 float time=f.kind.w,high=sqrt(max(s.z,0.));
 int kind=int(f.kind.x);
 float2 edge=length(s.xy)>1e-4?normalize(s.xy):float2(0,1);
 if(kind==8){
  // Foil: tight in the middle, gathered in little folds along the seam.
  float near=exp(-abs(cap)/max(high,.012)*2.3)*smoothstep(.0,.03,high+.02);
  float2 along=float2(-edge.y,edge.x);float w=0;
  float2 bent=p.xy+.02*float2(swirl(p.xy*11.),swirl(p.yx*11.+5.));
  for(int i=0;i<4;i++){float2 q=(bent+edge*(float(i)-1.5)*.022)*21.;w+=swirl(q+along*.16)-swirl(q-along*.16);}
  near*=.35+1.1*smoothstep(-.35,.5,swirl(p.xy*5.+7.));
  float wide=swirl(p.xy*7.+3.)-.5*swirl(p.yx*10.);
  n=normalize(n+float3(along*(w*.62*near+wide*.045),0));
 }else if(kind==9){
  float2 q=p.xy*4.2;
  n=normalize(n+.085*b.mass.w*float3(swirl(q+float2(time*.55,time*.2)),swirl(q.yx+float2(-time*.4,time*.5)+9.),0));
 }
 float3 N=back(n,b.turn),R=back(rd,b.turn);
 float2 at=float2(v.uv);
 float3 r=reflect(R,N),ro2=reflect(rd,n);
 float face=saturate(-dot(R,N)),fres=pow(1.-face,5.);
 // Neighbours: how much of the room they hide, and what of them shows in the skin.
 float shut=0;float3 other=0;float seen=0;
 {
  float3 q=p+n*.014;float len=.055;
  // A ray that goes straight back to the camera meets nobody.
  if(abs(ro2.z)<.86) for(int i=0;i<7;i++){
   float at1=len*(float(i)+.7);
   if(gapTo(q+ro2*at1,skin,b)<0.){
    float a=max(at1-len,0.),c1=at1;
    for(int j=0;j<4;j++){float m1=(a+c1)*.5;if(gapTo(q+ro2*m1,skin,b)<0.)c1=m1;else a=m1;}
    float4 o=mass.sample(pond,seat((q+ro2*c1).xy,asp));
    other=o.rgb/max(o.a,1e-4);seen=smoothstep(.0,.03,c1)*(1.-smoothstep(.20,.38,c1));
    // What the neighbour shows is its own view of the room.
    float3 h=q+ro2*c1,s3=slope(tilt,h.xy,asp),n3=normalize(float3(-s3.xy,2.*max(abs(h.z)-b.size.z,0.)*sign(h.z))+1e-5);
    other=room(back(reflect(ro2,n3),b.turn),at,soft_,f,.25)*mix(float3(1),other,kind==9?.24:.85)+other*(kind==9?.02:.16);
    break;
   }
  }
  for(int i=1;i<=4;i++){
   float h=.028*float(i*i)*.6;float3 w=p+n*h;
   shut+=saturate((sqrt(max(skin.sample(pond,seat(w.xy,asp)).x,0.))+b.size.z-abs(w.z))/h)*.30;
  }
  shut=saturate(shut);
 }
 float3 c;float let=0.;  // how much of whatever is under the video shows through
 float3 lampA=normalize(float3(-.45,.70,.62)),lampB=normalize(float3(.85,.10,.45));
 if(kind==8){
  float3 e=room(r,at,soft_,f,.10);
  float3 metal=mix(ink,float3(1),.10);
  // Foil shows its own colour, and the room mostly as light and dark: patches of red on yellow look like rust.
  // The shadows of yellow foil are amber, not olive.
  float gold=saturate((min(ink.r,ink.g)-ink.b)*3.6);
  float grey=dot(e,float3(.3,.55,.15)),lit=smoothstep(.05,.55,grey);
  e=mix(e,float3(grey)*mix(1.,1.55,gold),mix(.15,.92,gold));
  metal*=mix(float3(1),mix(float3(1.10,.70,.45),float3(1.10,1.04,.95),lit),gold);
  float3 own=ink*mix(float3(1),float3(1.05,.80,.55),gold);
  // Pale foil is a mirror first: whiter lights and more of them, or it looks like dusty plastic.
  float pale=smoothstep(.45,.80,min(min(ink.r,ink.g),ink.b)/max(max(max(ink.r,ink.g),ink.b),1e-3))*(1.-gold);
  // Without a background the room is a bright studio, and what silver needs there is darkness to stand out on white.
  bool air=f.room.y<=.5;
  if(air){float full=max(max(e.r,e.g),e.b);e=mix(e,float3(full),.70*pale);grey=mix(grey,full,.70*pale);}
  e*=mix(1.,air?mix(.30,1.0,smoothstep(.25,1.05,grey)):mix(1.15,2.5,smoothstep(.03,.34,grey)),pale);
  c=e*metal*1.25+own*(.12+.30*saturate(N.y*.5+.5)+.10*gold+(air?-.16:.14)*pale*saturate(N.y+.2));
  c=mix(c,other*(.25+.65*metal),seen*.85);
  c+=mix(ink,float3(1),.85)*(pow(saturate(dot(r,lampA)),120.)*2.2+fres*.55*e);
  c*=1.-.62*shut;
 }else if(kind==9){
  float3 e=room(r,at,soft_,f,0.);
  // A mirror in a blue room is still silver: it keeps part of its own colour, with whiter lights and deeper darks.
  // Yellow is the one colour a metal has by itself, so that one becomes gold.
  float gold=saturate((min(ink.r,ink.g)-ink.b)*3.6);
  float3 metal=mix(mix(float3(.93,.95,.98),ink,.20),float3(1.,.74,.30),gold*.85);
  float grey=dot(e,float3(.3,.55,.15));
  e=mix(e,float3(grey),mix(.50,.80,gold));
  e*=mix(.80,1.42,smoothstep(.08,.70,grey));
  c=e*metal*mix(1.80,f.room.y>.5?2.05:1.45,gold)+metal*(.08+.26*pow(1.-face,1.5)+.10*saturate(N.y));
  c=mix(c,other*metal*.85,seen*.9);
  c+=float3(1)*pow(saturate(dot(r,lampA)),300.)*4.;
  c*=1.-.55*shut;
 }else{
  // Clear through: bend in, cross the body, bend out, and look at the picture from there.
  bool jelly=kind==10;
  float ior=jelly?1.33:1.48;float3 sum;float thick=0;
  {
   float3 d=refract(rd,n,1./ior),q0=p-n*.004;
   float go=max(high+b.size.z,.02)*.42;
   for(int i=0;i<7;i++){thick+=go;if(gapTo(q0+d*thick,skin,b)>0.){
    float a=thick-go,c1=thick;for(int j=0;j<4;j++){float m1=(a+c1)*.5;if(gapTo(q0+d*m1,skin,b)>0.)c1=m1;else a=m1;}
    thick=(a+c1)*.5;break;}}
   float3 q=q0+d*thick;
   float3 s2=slope(tilt,q.xy,asp);float cz=max(abs(q.z)-b.size.z,0.)*sign(q.z);
   float3 n2=float3(-s2.xy,2.*cz);n2=length(n2)>1e-5?normalize(n2):float3(0,0,-1);
   float3 o=refract(d,-n2,ior);bool whole=dot(o,o)<.01;
   if(whole) o=reflect(d,-n2);
   float3 O=back(o,b.turn),Q=back(q-heart,b.turn)+heart;
   bool open=b.heart.z>0.;
   if(open&&(whole||O.z>-.15)){sum=room(O,at,soft_,f,.4)*.30+ink*.42;let=.45;}
   else if(whole||O.z>-.15) sum=room(O,at,soft_,f,.4)*.75;
   else if(open){sum=room(O,at,soft_,f,.6)*.10;let=1.;}
   else{
    float2 bent=O.xy/-O.z*.55,part=(jelly?.02:.075)*bent;
    if(f.room.y>.5) sum=float3(mirror(behind,gone,seat(Q.xy+bent-part,asp),f).r,mirror(behind,gone,seat(Q.xy+bent,asp),f).g,mirror(behind,gone,seat(Q.xy+bent+part,asp),f).b)*1.35;
    else sum=ink*.34;
    sum+=room(O,at,soft_,f,.6)*.10;
   }
  }
  float3 stain=jelly?pow(max(ink,float3(.02)),float3(thick*6.5+.18)):mix(float3(1),pow(max(mix(ink,float3(1),.25),.02),float3(1)),saturate(.12+thick*1.6));
  c=sum*stain;
  let*=dot(stain,float3(.333))*(jelly?1.0:.80)*b.heart.z*(1.-(jelly?.35:.62)*pow(saturate(1.-saturate(dot(-R,N))),1.3));
  // The lamp behind them shines through: brightest where they are thin and along the lower inside edge.
  float low=saturate(.5-.5*N.y),lens=pow(saturate(1.-face),1.2);
  // Ice is a little milky, and its edges are white: so it can be read in front of a picture of its own colour.
  if(!jelly){
   float grey=dot(c,float3(.3,.55,.15));
   c=mix(c,float3(grey),.22)*.95+mix(ink,float3(1),.66)*(.20+.16*saturate(N.y*.5+.5)+1.25*pow(lens,1.5)+.22*low*low);
  }
  // Jelly holds the light: it glows from inside, most where it is thick and along its lower edge.
  if(jelly) c=c*.95+pow(max(ink,0.),float3(1.15))*(.46+1.15*low*low+.22*saturate(N.y))*(1.-exp(-thick*9.))+mix(ink,float3(1),.42)*pow(lens,1.3)*.80;
  float3 e=room(r,at,soft_,f,0.);
  float F=(jelly?.030:.055)+.95*fres;
  c=mix(c,e*1.15,saturate(F*(1.-.6*seen)));let*=1.-saturate(F);
  c+=e*.10+float3(1)*pow(saturate(dot(r,lampA)),jelly?160.:420.)*(jelly?1.7:3.5)+float3(1)*pow(saturate(dot(r,lampB)),200.)*.6;
  if(b.heart.z>0.) c+=ink*(jelly?.20:.14)*(1.-saturate(let));  // nothing bright stands behind it here, so it glows a little itself
  c*=1.-.30*shut;let*=1.-.30*shut;
 }
 c=max(c,0.);
 float peak=max(max(c.r,c.g),c.b);
 c/=1.+.30*max(peak-.75,0.);  // highlights roll off instead of clipping
 // Light stronger than its own cover would be cut off by an editor.
 return {float4(c,max(1.-saturate(let),saturate(max(max(c.r,c.g),c.b))))*cover_*b.mass.z};
}
