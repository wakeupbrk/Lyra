// Draws what the file above describes: the picture, its particles, its liquid, and how it goes on the screen.
struct Screen {float4 position [[position]];float2 uv;};
vertex Screen screenVertex(uint i [[vertex_id]]){float2 q=float2(i&1,i>>1);return {float4(q.x*2-1,1-q.y*2,0,1),q};}
fragment float4 paintFragment(Screen v [[stage_in]],constant Music *m [[buffer(0)]],texture2d<float> past [[texture(0)]],texture2d<float> dye [[texture(1)]]){
 float3 c=paint(scene(v.uv,m,past,dye));
 return float4(select(max(c,0.),float3(0),isnan(c)),1);
}
#ifdef DOTS
struct Mote {float4 position [[position]];float2 q;float3 color [[flat]];float hard [[flat]];};
vertex Mote dotVertex(uint i [[vertex_id]],uint n [[instance_id]],constant Music *m [[buffer(0)]],texture2d<float> past [[texture(0)]],texture2d<float> dye [[texture(1)]]){
 V s=scene(float2(.5),m,past,dye);
 Dot d=mote(n,s);
 float2 q=float2(i&1,i>>1)*2.-1.;
 // Never thinner than a pixel; a smaller one gets dimmer instead, so nothing flickers.
 float2 size=max(d.size,s.px*.75);float dim=(d.size.x*d.size.y)/(size.x*size.y);
 float2 at=d.at+turn(q*size*1.6,d.angle);
 Mote o;o.position=float4(at.x/s.wide,-at.y,0,1);o.q=q*1.6;o.color=d.color*dim;o.hard=d.hard;
 if(!(dim>0.)||all(d.color<=0.))o.position=float4(5,5,0,1);
 return o;
}
fragment float4 dotFragment(Mote v [[stage_in]]){
 float r=length(v.q),a=mix(exp(-r*r*2.6)-.0013,smoothstep(1.08,.90,r),v.hard);
 return float4(v.color*max(a,0.),1);
}
#endif
#ifdef FLUID
// Real liquid: speed is carried along, kept from compressing, and carries the dye with it.
struct Out1 {float4 c [[color(0)]];};
float4 wide4(texture2d<float> x,float2 uv){  // sharper than bilinear, so threads of dye stay fine
 float2 n=float2(x.get_width(),x.get_height()),at=uv*n,c=floor(at-.5)+.5,f=at-c;
 float2 w0=f*(-.5+f*(1.-.5*f)),w1=1.+f*f*(-2.5+1.5*f),w2=f*(.5+f*(2.-1.5*f)),w3=f*f*(-.5+.5*f);
 float2 w12=w1+w2,p0=(c-1.)/n,p3=(c+2.)/n,p12=(c+w2/w12)/n;
 float4 o=x.sample(smoothly,float2(p12.x,p0.y))*w12.x*w0.y+x.sample(smoothly,float2(p0.x,p12.y))*w0.x*w12.y+x.sample(smoothly,p12)*w12.x*w12.y
  +x.sample(smoothly,float2(p3.x,p12.y))*w3.x*w12.y+x.sample(smoothly,float2(p12.x,p3.y))*w12.x*w3.y;
 float k=w12.x*w0.y+w0.x*w12.y+w12.x*w12.y+w3.x*w12.y+w12.x*w3.y;
 return max(o/k,0.);
}
float2 velAt(texture2d<float> v,float2 uv){return v.sample(smoothly,uv).xy;}
fragment float4 moveFragment(Screen v [[stage_in]],constant Music *m [[buffer(0)]],texture2d<float> vel [[texture(2)]],texture2d<float> past [[texture(0)]],texture2d<float> dye [[texture(1)]]){
 V s=scene(v.uv,m,past,dye);float2 k=float2(.5/s.wide,.5)/60.;
 float2 a=velAt(vel,v.uv),b=velAt(vel,v.uv-a*k*.5);
 float2 u=velAt(vel,v.uv-b*k);
 // Keep small eddies alive.
 float2 e=1./float2(vel.get_width(),vel.get_height());
 #define CURL(o) (velAt(vel,o+float2(e.x,0)).y-velAt(vel,o-float2(e.x,0)).y-velAt(vel,o+float2(0,e.y)).x+velAt(vel,o-float2(0,e.y)).x)
 float c=CURL(v.uv);float2 g=float2(abs(CURL((v.uv+float2(e.x,0))))-abs(CURL((v.uv-float2(e.x,0)))),abs(CURL((v.uv+float2(0,e.y))))-abs(CURL((v.uv-float2(0,e.y)))));
 g/=length(g)+1e-4;u+=float2(g.y,-g.x)*c*EDDY;
 u+=push(s)/60.;
 float2 edge=smoothstep(0.,.03,v.uv)*smoothstep(1.,.97,v.uv);
 return float4(u*CALM*edge.x*edge.y,0,1);
}
fragment float4 spreadFragment(Screen v [[stage_in]],texture2d<float> vel [[texture(2)]]){
 float2 e=1./float2(vel.get_width(),vel.get_height());
 return float4(.5*(velAt(vel,v.uv+float2(e.x,0)).x-velAt(vel,v.uv-float2(e.x,0)).x+velAt(vel,v.uv+float2(0,e.y)).y-velAt(vel,v.uv-float2(0,e.y)).y),0,0,1);
}
fragment float4 pressFragment(Screen v [[stage_in]],texture2d<float> prs [[texture(2)]],texture2d<float> div [[texture(3)]]){
 uint2 i=uint2(v.position.xy),n=uint2(prs.get_width()-1,prs.get_height()-1);
 float a=prs.read(uint2(max(i.x,1u)-1,i.y)).r+prs.read(uint2(min(i.x+1,n.x),i.y)).r+prs.read(uint2(i.x,max(i.y,1u)-1)).r+prs.read(uint2(i.x,min(i.y+1,n.y))).r;
 return float4((a-div.read(i).r)*.25,0,0,1);
}
fragment float4 freeFragment(Screen v [[stage_in]],texture2d<float> vel [[texture(2)]],texture2d<float> prs [[texture(3)]]){
 float2 e=1./float2(vel.get_width(),vel.get_height());
 float2 g=.5*float2(prs.sample(smoothly,v.uv+float2(e.x,0)).r-prs.sample(smoothly,v.uv-float2(e.x,0)).r,prs.sample(smoothly,v.uv+float2(0,e.y)).r-prs.sample(smoothly,v.uv-float2(0,e.y)).r);
 return float4(velAt(vel,v.uv)-g,0,1);
}
fragment float4 dyeFragment(Screen v [[stage_in]],constant Music *m [[buffer(0)]],texture2d<float> vel [[texture(2)]],texture2d<float> past [[texture(0)]],texture2d<float> dye [[texture(1)]]){
 V s=scene(v.uv,m,past,dye);float2 k=float2(.5/s.wide,.5)/60.;
 float2 b=velAt(vel,v.uv-velAt(vel,v.uv)*k*.5);
 return wide4(dye,v.uv-b*k)*FADE+max(inject(s),0.)/60.;
}
#endif
// dial: vibrancy, brightness, how visible, grain. The same finish as every background: color, brightness, and a
// shoulder that keeps the hue.
fragment float4 showFragment(Screen v [[stage_in]],texture2d<float> field [[texture(0)]],constant Music *m [[buffer(0)]],constant float4 &dial [[buffer(1)]]){
 float3 c=field.sample(smoothly,v.uv).rgb;
 c=max(mix(float3(dot(c,float3(.22,.68,.1))),c,dial.x),0.)*dial.y;
 c/=.94+.42*max(max(c.r,c.g),c.b);
 c=.006+m->glow[0].rgb*.05+c;
 float g=hash2(v.position.xy+fract(m->time.x)*91.)-.5;
 c*=1.+g*dial.w*.9;
 c+=g*dial.w*.05*smoothstep(0.,.35,max(max(c.r,c.g),c.b));
 return float4(max(c+g/255.,0.),dial.z);
}
