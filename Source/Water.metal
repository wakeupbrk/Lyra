// A thin sheet of water over the backdrop. The words push it down where they land and let go of it
// where they leave; the waves are left to physics. At rest it is flat and changes nothing.
struct Pond {
 float4 push;  // how hard a word pushes in one step, how fast waves run (squared, in cells a step), what is left after a step, 1 to start from calm
 float4 touch; // the pointer: from, to, in 0...1
 float4 hand;  // how hard it pushes, how wide (in heights), aspect
};
constexpr sampler shore(filter::linear,address::clamp_to_edge);
kernel void waterPress(texture2d<float> cast_ [[texture(0)]],texture2d<float> wide [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],constant Pond &p [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 float2 uv=(float2(g)+.5)/float2(out.get_width(),out.get_height());
 float c=p.hand.w>0.?saturate(cast_.sample(shore,uv).a)*.26+saturate(wide.sample(shore,uv).a)*.74:0.;
 out.write(c/(1.+1.5*c),g); // a word as large as the screen is not that much heavier
}
kernel void waterStep(texture2d<float,access::read> in [[texture(0)]],texture2d<float,access::read> now [[texture(1)]],texture2d<float,access::read> was [[texture(2)]],texture2d<float,access::write> out [[texture(3)]],constant Pond &p [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 if(p.push.w>0.){out.write(float4(0.),g);return;}
 int2 n=int2(out.get_width(),out.get_height())-1,c=int2(g);
 // Beyond the edge the sheet goes on as its own mirror image, so waves come back from there.
 #define AT(i,j) in.read(uint2(clamp(c+int2(i,j),int2(0),n))).xy
 float2 m=AT(0,0);
 float2 lap=(4.*(AT(1,0)+AT(-1,0)+AT(0,1)+AT(0,-1))+AT(1,1)+AT(-1,1)+AT(1,-1)+AT(-1,-1)-20.*m)/6.;
 #undef AT
 float v=(m.y+lap.x*p.push.y-m.x*.0016+lap.y*.06)*p.push.z;
 v-=(now.read(g).x-was.read(g).x)*p.push.x;
 if(p.hand.x>0.){
  float2 k=float2(p.hand.z,1.),uv=(float2(g)+.5)/float2(n+1)*k,a=p.touch.xy*k,b=p.touch.zw*k,ab=b-a;
  float2 d=uv-a-ab*saturate(dot(uv-a,ab)/max(dot(ab,ab),1e-8));
  v-=p.hand.x*exp(-dot(d,d)/(p.hand.y*p.hand.y));
 }
 out.write(float4(clamp(m.x+v,-2.,2.),clamp(v,-1.,1.),0.,0.),g);
}
// Slope and curve of the surface, ready for the picture.
kernel void waterSlope(texture2d<float,access::read> in [[texture(0)]],texture2d<float,access::write> out [[texture(1)]],uint2 g [[thread_position_in_grid]]){
 int2 n=int2(out.get_width(),out.get_height())-1,c=int2(g);
 #define H(i,j) in.read(uint2(clamp(c+int2(i,j),int2(0),n))).x
 float l=H(-1,0),r=H(1,0),t=H(0,-1),b=H(0,1),m=H(0,0);
 out.write(float4((r-l)*.5,(b-t)*.5,l+r+t+b-4.*m,m),g);
 #undef H
}
// What a slope does to the light: shared by the picture itself and by its image in solid letters.
static float3 rippled(float3 c,float4 wave,float3 tint){
 float slope=dot(wave.xy,float2(-.5,-.87))*34.,focus=clamp(-wave.z*60.,-.45,1.6);
 float shine=pow(saturate(slope*.85-.10),2.);
 c*=1.+clamp(slope*.8,-.45,.9)+focus;
 c+=tint*(shine*.42+.05*max(focus,0.));
 return c/(1.+.45*max(max(max(c.r,c.g),c.b)-.72,0.));
}
// Rounder than straight lines between the cells.
static float4 smoothly(texture2d<float> s,float2 uv){
 float2 n=float2(s.get_width(),s.get_height()),p=uv*n-.5,i=floor(p),f=p-i;
 float2 w0=(1.-f)*(1.-f)*(1.-f)/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.,w2=1.-w0-w1-w3;
 float2 g0=w0+w1,g1=w2+w3,a=(i-.5+w1/g0)/n,b=(i+1.5+w3/g1)/n;
 return g0.y*(g0.x*s.sample(shore,a)+g1.x*s.sample(shore,float2(b.x,a.y)))+g1.y*(g0.x*s.sample(shore,float2(a.x,b.y))+g1.x*s.sample(shore,b));
}
static float4 waveAt(texture2d<float> water,float2 uv,float much){
 float4 w=smoothly(water,uv)*much;
 w.xyz/=1.+length(w.xy)*14.;  // a splash as large as the screen must not tear the picture
 return w;
}
// The picture with its waves, for solid letters to mirror and to let through.
kernel void waterScene(texture2d<float> field [[texture(0)]],texture2d<float> water [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],constant float4 *k [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 float2 uv=(float2(g)+.5)/float2(out.get_width(),out.get_height());
 float4 w=waveAt(water,uv,k[0].x);
 out.write(float4(rippled(field.sample(shore,uv-w.xy*float2(1./k[0].y,1.)*1.1).rgb,w,k[1].rgb),1.),g);
}
