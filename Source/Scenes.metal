// Backdrops that came with Vega, a few for every vibe. Part of Stage.metal, which includes this file.

// ---- Water ----
// Drizzle: rain falling on black water that carries the lights of the night.
float3 drizzle(Scene s){
 float t=s.t*1.25;
 float away=1./(1.+.30*s.q.y);
 float2 p=float2(s.q.x*away,-away*5.0)*1.25;
 float foot=fwidth(s.uv.y)/s.zoom*2.*away;
 float2 g=.11*float2(swirl(p*float2(.7,.9)+float2(t*.09,3.)),swirl(p*float2(.7,.9)+float2(8.,-t*.12)))+.030*float2(swirl(p*2.3+t*.16),swirl(p*2.3-t*.15+20.));
 float spark=0;
 for(int l=0;l<3;l++){
  float n=l==0?.42:l==1?.80:1.5;float2 u=p*n+float(l)*17.3,id=floor(u);
  for(int j=0;j<9;j++){
   float2 c=id+float2(j%3-1,j/3-1);
   float a=hash2(c+float(l)*5.),run=t*(l==0?.15:l==1?.22:.34)*(.8+.4*a)+a*17.,lap=floor(run),f=run-lap;
   float h=hash2(c*1.31+lap*3.7),h2=fract(h*91.7);
   if(h2<.30) continue;
   float2 d=u-c-.5-(float2(h,h2)-.5)*.8;float r=length(d);
   if(r>1.1) continue;
   // The finest ripples run ahead, longer ones follow, and the middle grows calm again.
   float R=r/n,x=(r-f*1.15)/n,k=l==0?34.:l==1?42.:54.;
   float env=x>0.?exp(-x*x*700.):exp(x*(l==0?3.4:5.))*smoothstep(0.,.12,R);
   float wave=cos(k*x*(1.+.35*x))*env*pow(1.-f,1.7)*smoothstep(0.,.05,f)*smoothstep(1.1,.75,r)*(1.-smoothstep(.5,1.4,k*foot))/(1.+1.2*R);
   g+=d/max(r,.02)*wave*(l==0?.34:l==1?.30:.24)*(.6+.8*h)*(1.+.8*s.beat);
   spark+=smoothstep(.05,.0,R)*smoothstep(.10,.0,f)*h;
  }
 }
 // What the mirror shows: soft lamps, far out of focus. A slope tears them into loops.
 float2 a=s.uv+g*float2(1.7,3.4);
 float3 c=mix(s.D,s.A,.5)*.020;
 float2 d=turn(a-float2(-1.05+.08*sin(s.t*.07),.42),.35)/float2(.62,.50)*(1.25-.5*s.soft);float m=dot(d,d);
 c+=s.A*exp(-m*1.0)*.58+mix(s.A,s.ice,.5)*exp(-m*8.)*.55;
 d=turn(a-float2(1.15+.07*sin(s.t*.06+2.),-.38),.25)/float2(.55,.42)*(1.25-.5*s.soft);m=dot(d,d);
 c+=s.B*exp(-m*1.0)*.46+mix(s.B,s.ice,.45)*exp(-m*8.)*.42;
 d=turn(a-float2(.45,1.02),-.1)/float2(.80,.22);m=dot(d,d);
 c+=mix(s.D,s.A,.35)*exp(-m)*.45;
 d=(a-float2(-.55,-.98))/float2(.70,.20);m=dot(d,d);
 c+=mix(s.D,s.A,.5)*exp(-m)*.32;
 float lean1=saturate(g.y*3.);
 c+=mix(s.A,s.ice,.35)*lean1*lean1*.10+s.ice*spark*.22;
 return c*around(s,.10,1.12,.36);
}
// Dew: clear liquid without weight. Drops drift, touch and melt together, and turn the light behind them upside down.
float drops(float3 p,thread const float4 *b){
 float d=1e3;for(int i=0;i<8;i++) d=blend(d,length(p-b[i].xyz)-b[i].w,.30);return d;
}
float3 behind(float2 v,Scene s){return ribbons(v*.8,s,0.);}
float3 dew(Scene s){
 float t=s.t;float4 b[10];
 for(int i=0;i<10;i++){
  float k=float(i),a=hash2(float2(k,13.)),z=hash2(float2(k,18.)),side=i%2==0?-1.:1.,big=i<4?1.:i<7?.55:.28;
  float2 at=float2(side*(.80+.75*a)*s.wide/1.78,sin(t*(.10+.05*z)+k*2.4)*1.05);
  at+=float2(.20*sin(t*(.21+.1*z)+k*2.),.12*sin(t*(.27+.08*a)+k*3.7));
  b[i]=float4(at,.16*sin(k*4.+t*.2),(.34+.12*fract(a*57.3))*big*s.zoom*(1.+.04*sin(t*1.1+k*2.)+.10*s.beat));
 }
 float3 bg=behind(s.uv,s);bg=bg*.42;
 float3 p=float3(s.uv,-1.6);float z=0,d=0,near=1e3;
 for(int i=0;i<26;i++){p.z=-1.6+z;d=drops(p,b)+.007*sin(p.x*7.+t*1.3)*sin(p.y*6.-t*1.1);near=min(near,d);if(d<.003||z>2.6)break;z+=d;}
 float px=fwidth(s.uv.y),in=smoothstep(px*1.6+.002,.002,near);
 bg*=1.-.45*exp(-max(near,0.)*7.);
 if(in<=0.) return bg*around(s,.15,1.12,.40);
 float2 e=float2(.008,0);
 float3 n=normalize(float3(drops(p+e.xyy,b)-drops(p-e.xyy,b),drops(p+e.yxy,b)-drops(p-e.yxy,b),drops(p+e.yyx,b)-drops(p-e.yyx,b)));
 n.xy+=.05*float2(cos(p.x*7.+t*1.3)*sin(p.y*6.-t*1.1),sin(p.x*7.+t*1.3)*cos(p.y*6.-t*1.1));n=normalize(n);
 float face=saturate(-n.z),f=pow(1.-face,3.);
 // A drop is a lens: it shows what lies behind it, small, bright and upside down, each color a little differently.
 float3 c;float2 v=n.xy*(.75+1.0*(1.-face));
 c.r=behind(p.xy-v*1.00,s).r;c.g=behind(p.xy-v*1.05,s).g;c.b=behind(p.xy-v*1.11,s).b;
 float low=smoothstep(-.5,.9,n.y);
 c=c*1.35*(1.-.80*pow(1.-face,5.))+mix(s.D,s.A,.6)*(.03+.20*low*low);
 float3 r=reflect(float3(0,0,1),n);
 // A tall window up on the left, its faint twin inside the drop below.
 float2 h=turn(n.xy-float2(-.46,-.50),-.78);h.y+=h.x*h.x*.8;
 float win=smoothstep(.02,-.02,abs(h.x)-.27)*smoothstep(.02,-.02,abs(h.y)-.085)*smoothstep(.0,.012,abs(h.x+.02)-.006);
 float2 h2=turn(n.xy-float2(.52,.58),-.78);h2.y-=h2.x*h2.x*.9;
 float twin=smoothstep(.05,-.04,abs(h2.x)-.24)*smoothstep(.04,-.02,abs(h2.y)-.03);
 c+=mix(s.ice,float3(1),.35)*(win*.70+twin*.30)+mix(s.A,s.B,.5+.5*n.x)*f*(.30+.5*low);
 return mix(bg,c,in)*around(s,.15,1.12,.45);
}
// ---- A real current ----
// Color in shadow gets deeper, not greyer.
float3 deepen(float3 c,float l){return pow(max(c,1e-4),float3(1.+.9*(1.-saturate(l))))*l;}
// Follow every point back along a stirred stream that never squeezes anything. M is how the
// surroundings of the point were stretched on the way, so lines and slopes stay exact.
constant float4 eddy[6]={{1.05,.35,.31,0},{-.45,1.25,-.27,1.7},{1.45,1.10,.43,4.1},{1.30,-1.75,-.38,2.6},{2.70,.60,.61,.9},{.60,-.50,.19,3.3}};
struct Trace {float2 p;float2x2 M;};
Trace stirred(float2 q,float t,int n,float h,float pace){
 Trace o;o.p=q;o.M=float2x2(1);
 for(int i=0;i<n;i++){
  float2 v=0;float2x2 G=float2x2(0);
  for(int j=0;j<6;j++){
   float2 k=eddy[j].xy;float m=dot(k,k),a=j==5?.9:1.25/(.35+m*.62);
   float x=dot(o.p,k)+t*eddy[j].z*pace+eddy[j].w;
   float2 d=float2(-k.y,k.x)*a;v+=d*cos(x);
   float2 e=-d*sin(x);G[0]+=e*k.x;G[1]+=e*k.y;
  }
  o.M=o.M-h*(G*o.M);o.p-=h*v;t-=h*3.;
 }
 return o;
}
// Gloss: thick enamel, poured in ropes that the stream folds together.
float3 gloss(Scene s){
 float2 q=s.q*.92;float t=s.t;
 Trace o=stirred(q,t,12,.122,.6);
 float2 p=o.p;float px=fwidth(s.uv.y)/s.zoom;
 float e=.01,x=p.x*.55+p.y*1.2+.8*swirl(p*.6);
 float2 gp=float2(.55,1.2)+.8*(float2(swirl((p+float2(e,0))*.6),swirl((p+float2(0,e))*.6))-swirl(p*.6))/e;
 float2 gs=gp*o.M;float len=max(length(gs),1e-3);
 float v=x*2.2,id=floor(v),f=v-id,d=min(f,1.-f)/(2.2*len),W=.5/(2.2*len),R=min(.16*(1.+.7*s.beat),W);
 float bend=saturate(1.-d/R);bend=bend*bend*(1.5-.5*bend);
 float2 dir=gs/len*(f<.5?-1.:1.);
 float2 roll=.28*float2(swirl(q*1.3+float2(t*.06,2.)),swirl(q*1.3+float2(9.,-t*.05)));
 float3 n=normalize(float3(dir*bend*1.15+roll,1.));
 float h=hash2(float2(id,77.));
 float3 pick=h<.40?s.A:h<.66?s.B:h<.86?mix(s.D,s.A,.25):mix(s.D,s.A,.3)*.10;
 float3 r=reflect(float3(s.p*float2(.25,.16),-1.),n);r=normalize(r);
 float d1=saturate(dot(n,normalize(float3(-.45,-.62,.62))));
 float ao=smoothstep(0.,.55,d/R)*.75+.25*smoothstep(0.,.02,d/R);
 float3 c=deepen(pick,(.06+1.05*d1*d1)*ao);
 float fres=.10+.9*pow(1.-saturate(n.z),2.);
 float2 u=float2(r.x*.86+r.y*.5,r.y*.86-r.x*.5);
 float blur=.005+.030*s.soft,win=smoothstep(blur,-blur,abs(u.y+.62)-.13)*smoothstep(blur,-blur,abs(u.x)-.42)*smoothstep(1.2,4.5,W/px);
 c+=mix(s.ice,float3(1),.3)*win*.65*ao+s.B*bell((u.x-.75)/.10)*.35*ao*smoothstep(.8,.3,abs(u.y));
 c+=mix(s.A,s.ice,.4)*fres*.14*ao;
 return c*around(s,.12,1.15,.40);
}
// Onyx: the same pour in black lacquer. All its color is the room around it.
float3 onyx(Scene s){
 float2 q=turn(s.q,-.5)*.78+7.;float t=s.t*.72;
 Trace o=stirred(q,t,11,.122,.6);
 float2 p=o.p;float px=fwidth(s.uv.y)/s.zoom;
 float e=.01,x=p.x*.45+p.y*1.0+.8*swirl(p*.6);
 float2 gp=float2(.45,1.0)+.8*(float2(swirl((p+float2(e,0))*.6),swirl((p+float2(0,e))*.6))-swirl(p*.6))/e;
 float2 gs=gp*o.M;float len=max(length(gs),1e-3);const float n0=1.7;
 float v=x*n0,id=floor(v),f=v-id,d=min(f,1.-f)/(n0*len),W=.5/(n0*len),R=min(.34*(1.+.5*s.beat),W);
 float bend=saturate(1.-d/R);
 float2 dir=gs/len*(f<.5?-1.:1.);
 float2 roll=.34*float2(swirl(q*1.1+float2(t*.06,2.)),swirl(q*1.1+float2(9.,-t*.05)));
 float3 n=normalize(float3(dir*bend*1.5+roll,1.));
 float3 r=normalize(reflect(float3(s.p*float2(.25,.16),-1.),n));
 float a=atan2(r.y,r.x),up=r.z;
 float flank=smoothstep(.98,.55,up)*smoothstep(-.75,.1,up);
 float wide=.70+.58*s.soft;float3 c=mix(s.D,s.A,.5)*.012;
 c+=s.A*bell((sin(a*.5+1.25))/(.34*wide))*flank*.62;
 c+=s.B*bell((sin(a*.5-.35))/(.26*wide))*flank*.50;
 float rim=bell((up-.42)/(.10*wide));
 c+=mix(s.A,s.ice,.6)*rim*bell(sin(a*.5+1.25)/.30)*.95+mix(s.B,s.ice,.45)*rim*bell(sin(a*.5-.35)/.22)*.75;
 c*=smoothstep(0.,.35,d/R)*smoothstep(.2,1.4,W/px*.25);
 return c*around(s,.10,1.12,.40);
}
// ---- Magnetism ----
// ---- Threads and light ----
// Veil: ribbons woven from fine thread, turning over in slow air. Every ribbon is a bowed strip that
// twists along its length, worked out exactly, so its folds are as sharp as the screen allows.
float2 sheetAt(float y,float a,float b){ // solves a*u - b*u*u = y, for both sides of a fold
 float d=a*a-4.*b*y,r=sqrt(max(d,0.));
 float k=a>=0.?a+r:a-r;
 return float2(2.*y/(abs(k)<1e-5?1e-5:k),k/(abs(b)<1e-4?(b<0.?-2e-4:2e-4):2.*b));
}
float3 veil(Scene s){
 float2 q=turn(s.q,-.34);float t=s.t;
 float3 c=mix(s.D,s.A,.5)*.012;
 float px=.75*max(fwidth(s.uv.y)/s.zoom,1e-4);
 for(int i=0;i<5;i++){
  float k=float(i),x=q.x*(1.10-.06*k)+k*2.3;
  float mid=(k-2.)*.46+.32*sin(x*.80+t*(.15+.02*k)+k*1.9)+.13*sin(x*1.8-t*.19+k*4.);
  float wide=(.60+.22*sin(x*.6-t*.13+k*2.7))*(1.+.10*s.beat);
  float th=k*1.7+x*.80+t*.17+.80*sin(x*1.0+t*.18+k)+.28*sin(x*2.3-t*.22+k*3.);
  float cs=cos(th),sn=sin(th),bow=.80+.25*sin(x*.8+k);
  float2 u0=sheetAt((q.y-px-mid)/wide,cs,bow*sn),u1=sheetAt((q.y+px-mid)/wide,cs,bow*sn);
  float2 m=.5*(clamp(u0,-1.,1.)+clamp(u1,-1.,1.)),z=m*sn+bow*m*m*cs;
  float3 tone0=i%3==0?s.A:i%3==1?s.B:mix(s.D,s.A,.3);
  for(int j=0;j<2;j++){
   int f=(z.x>z.y)==(j==0)?1:0;  // the far side first
   float u=m[f],much=abs(clamp(u1[f],-1.,1.)-clamp(u0[f],-1.,1.))/(2.*px)*wide;
   if(much<=0.) continue;
   float in=saturate(much*3.);
   // Which way the cloth faces here decides whether it catches the lamp or stays dark.
   float face=th+atan(2.*bow*u)+.10*sin(u*9.+x*2.);
   float lit=pow(.5+.5*cos(2.*face-1.1+.5*sin(x*.7+k)),mix(5.,2.6,s.soft)),back=pow(.5+.5*cos(2.*face+1.5+x*.3),7.);
   float yarn=.24+.42*line(u*30.+k*9.+.4*sin(x*.9),k)+.62*mix(line(u*105.+k*5.,k+4.),.5,smoothstep(.35,1.2,much*px*70.));
   float edge=1.-exp(-(1.-abs(u))*26.);
   float grow=min(much,7.);
   c*=1.-in*(.42+.30*saturate(much*.35))*edge;
   c+=tone0*(.012+.60*lit*lit+.19*back)*yarn*(.35+.65*grow*.55)+mix(tone0,s.ice,.55)*pow(lit,3.)*yarn*yarn*grow*.10;
  }
 }
 return c*around(s,.12,1.12,.34);
}
// Plasma: light as a liquid. A volume of thin sheets, stirred on every scale, added up along the eye.
float3 plasma(Scene s){
 float t=s.t*.72;float3 c=0;
 float3 rd=normalize(float3(turn(s.q,.30),1.35));
 float z=.9;
 for(int i=0;i<44;i++){
  float3 p=rd*z,o=p;p.x-=t*.7;p.z+=t*.15;
  for(float d=1.6;d<11.;d*=1.45) p+=(.82-.035*d+.10*s.beat)*sin(p.yzx*d+float3(t*.6,t*.4,-t*.5)+d*3.)/d;
  float f=.0065+.007*s.soft+.16*abs(abs(p.y+.12*o.x)-.55);
  float w=.5+.5*sin(p.x*.8+p.z*.6+1.);
  float3 tone=mix(mix(s.D,s.A,.5+.5*w),s.B,smoothstep(.55,.95,w));
  c+=tone*(.0010/f)*exp(-(z-.9)*.55);
  z+=f;if(z>4.5) break;
 }
 // More contrast, in the same hue.
 float top=max(max(c.r,c.g),c.b);c*=.04+.56*top/(1.+.12*top);
 return c*around(s,.10,1.20,.17);
}
