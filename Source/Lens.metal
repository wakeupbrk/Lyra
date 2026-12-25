// Water drops on the lens, see Lens.swift. Each shows the picture behind it upside down and wide, as real ones do.
struct Bead {
 float4 place; // middle and radii, in 0...1 of the picture, y down
 float4 look;  // seed, how much of it is there, how far it is drawn out by running, asp
};
struct Wetness {float4 position [[position]];float2 q;float4 place [[flat]];float4 look [[flat]];};
vertex Wetness beadVertex(uint i [[vertex_id]],uint n [[instance_id]],constant Bead *beads [[buffer(0)]]){
 Bead b=beads[n];float2 q=(float2(i&1,i>>1)*2.-1.)*1.45;
 float2 p=b.place.xy+q*b.place.zw;
 return {float4(p.x*2.-1.,1.-p.y*2.,0.,1.),q,b.place,b.look};
}
fragment float4 beadFragment(Wetness v [[stage_in]],texture2d<float> scene [[texture(0)]]){
 constexpr sampler m(filter::linear,mip_filter::linear,address::mirrored_repeat);
 float2 q=v.q;float s=v.look.x*6.2832,a=atan2(q.y,q.x);
 // Surface tension draws no circles: a little uneven, and narrower above when it runs.
 float edge=1.+.045*sin(2.*a+s)+.030*sin(3.*a+s*2.3)+.010*sin(5.*a+s*4.1);
 q.x*=1.+v.look.z*.55*saturate(-q.y);
 float d=length(q)/edge,w=max(fwidth(d),1e-4)*1.2;
 float in_=smoothstep(1.+w,1.-w,d);
 // The shade it throws on the picture just below it.
 float shade=.34*smoothstep(1.32,.92,length(q-float2(.05,.13))/edge);
 float2 wide=q*(1.5+2.6*d*d);
 float2 uv=v.place.xy-wide*v.place.zw*1.55;
 float px=length(float2(scene.get_width(),scene.get_height())*v.place.zw)*.012;
 float3 c=scene.sample(m,uv,level(clamp(log2(max(px,1.)),0.,4.))).rgb;
 // Thin at the rim, where light leaves it sideways: dark above, bright below.
 float rim=smoothstep(.62,1.,d);
 c*=1.12-.86*rim*saturate(.62-.6*q.y);
 c+=(c*1.4+.07)*rim*saturate(q.y*1.15-.1)*(1.-smoothstep(.93,1.,d)*.6);
 float2 h=q-float2(-.34,-.44);
 c+=.85*smoothstep(.17,.05,length(h*float2(1.,1.5)))+.22*smoothstep(.10,.02,length(q-float2(.38,.46)));
 c/=1.+.35*max(max(max(c.r,c.g),c.b)-.8,0.);
 float4 o=float4(0.,0.,0.,shade);
 o=mix(o,float4(c,1.),in_);
 return o*v.look.y;
}
fragment float4 lensFragment(Screen v [[stage_in]],texture2d<float> scene [[texture(0)]]){
 constexpr sampler s(filter::linear,address::clamp_to_edge);
 return scene.sample(s,v.uv,level(0.));
}
