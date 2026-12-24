// What every visualizer gets: helpers, the music, and the cover's colors. See Visuals.swift.
#include <metal_stdlib>
using namespace metal;
// ==== The same helpers as in Stage.metal ====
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

float fbm(float2 p,int n){float a=.55,v=0;for(int i=0;i<n;i++){v+=a*swirl(p);p=turn(p,.9)*2.03+19.1;a*=.5;}return v;}
float blend(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*h*k/6.;}
float3 trio(float3 a,float3 b,float3 d,float h){
 float x=fract(h)*3.,f=fract(x);f=smoothstep(.2,.8,f);
 return x<1.?mix(a,b,f):x<2.?mix(b,d,f):mix(d,a,f);
}

// ==== What a visualiser gets ====
struct Music {
 float4 time;      // seconds, music clock, width/height, one pixel in uv units
 float4 env;       // bass, mid, treble, level: 0...1, already smooth
 float4 hit;       // kick, snare, hat: swell up in about 40 ms, fade over a third of a second. w: where the newest row of the past is, in rows, 0 or a little below
 float4 count;     // kicks so far, snares so far
 float4 glow[4];   // the cover's palette: deep, body, lead, light
 float4 kicks[8];  // newest first: age in seconds (99 when unused), strength 0...1, two random numbers 0...1
 float4 snares[8];
 float4 bands[12]; // 48 bands, low to high
 float4 peaks[12]; // the same, falling slowly like the caps of an equaliser
};
struct V {
 float2 p;         // -1...1 on both axes, y down
 float2 uv;        // square units, y down, half the height is 1, half the width is s.wide
 float t,clock;    // real seconds; and the music clock, which runs faster when the song does (about 0.2 to 1.9 per second)
 float wide,px;    // px: size of one pixel in uv units, for clean edges
 float bass,mid,treble,level,kick,snare,hat;
 float3 A,B,D,ice,deep; // lead, light, body, a pale glint, and the almost black ground
 constant Music *m;
 texture2d<float> past;  // 48 bands across, 512 frames (60 a second) down; row 0 is now
 texture2d<float> dye;   // only with #define FLUID
};
constexpr sampler smoothly(filter::linear,address::clamp_to_edge);
// Loudness at pitch x (0 low ... 1 high), smooth in x.
float four(constant float4 *a,int i){i=clamp(i,0,47);return a[i/4][i%4];}
float curve(constant float4 *a,float x){
 float k=clamp(x,0.,1.)*47.;int i=int(k);float f=k-float(i);
 float p=four(a,i-1),q=four(a,i),r=four(a,i+1),w=four(a,i+2);
 return max(0.,q+.5*f*(r-p+f*(2.*p-5.*q+4.*r-w+f*(3.*(q-r)+w-p))));
}
float band(V s,float x){return curve(s.m->bands,x);}
float peak(V s,float x){return curve(s.m->peaks,x);}
// The same, some seconds ago (up to 8.5).
float band(V s,float x,float ago){return s.past.sample(smoothly,float2((saturate(x)*47.+.5)/48.,(ago*60.+s.m->hit.w+.5)/512.),level(0)).r;}
// A soft ring that leaves a point with every kick. r: distance from it. Starts and ends without a step.
float ripple(V s,float r,float speed,float width,float life){
 float v=0;
 for(int i=0;i<8;i++){float4 k=s.m->kicks[i];if(k.x>life*4.)continue;
  v+=k.y*smoothstep(0.,.04,k.x)*exp(-k.x/life)*bell((r-speed*k.x)/width);}
 return v;
}
// Rectangular studio light seen in direction r. n: where it hangs, size: half its width and height, soft: its edge.
float panel(float3 r,float3 n,float2 size,float soft){
 float d=dot(r,n);if(d<=.02)return 0;
 float3 x=normalize(cross(float3(0,1,.001),n)),y=cross(n,x);
 float2 q=abs(float2(dot(r,x),dot(r,y))/d)-size;
 return smoothstep(soft,-soft,max(q.x,q.y))*smoothstep(.02,.15,d);
}
float2 frac2(float2 p){return p-floor(p);}
V scene(float2 st,constant Music *m,texture2d<float> past,texture2d<float> dye){
 V s;s.m=m;s.past=past;s.dye=dye;
 s.p=st*2.-1.;s.wide=m->time.z;s.px=m->time.w;s.uv=float2(s.p.x*s.wide,s.p.y);
 s.t=m->time.x;s.clock=m->time.y;
 s.bass=m->env.x;s.mid=m->env.y;s.treble=m->env.z;s.level=m->env.w;
 s.kick=m->hit.x;s.snare=m->hit.y;s.hat=m->hit.z;
 s.A=pigment(m->glow[2].rgb,1.55);
 s.B=pigment(m->glow[3].rgb,1.48);
 s.D=mix(pigment(m->glow[1].rgb,1.48),s.A,.23);
 s.ice=mix(s.B,float3(1),.34);s.deep=m->glow[0].rgb;
 return s;
}
// One particle, with #define DOTS <how many>. Drawn as a soft streak of light added to the picture.
struct Dot {float2 at;float2 size;float angle;float3 color;float hard;}; // at: uv units; size: half length and half width; hard: 0 soft glow ... 1 crisp disc
