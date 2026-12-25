import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
import sys
SR=48000; BPM=140.0; b=60/BPM; L=int((104*b+0.0)*SR)
rng=np.random.default_rng(7)
bus={k:np.zeros((L+SR*6,2)) for k in ['drum','bass','music','fx','wet']}
def n(t): return int(round(t*SR))
def add(name,at,x,g=1.0,pan=0.0,wet=0.0):
    i=n(at*b)
    if i<0: x=x[-i:]; i=0
    if x.ndim==1: x=np.stack([x*np.cos((pan+1)*np.pi/4)*1.414,x*np.sin((pan+1)*np.pi/4)*1.414],1)
    e=min(len(x),len(bus[name])-i)
    if e<=0: return
    bus[name][i:i+e]+=x[:e]*g
    if wet: bus['wet'][i:i+e]+=x[:e]*g*wet
def T(d): return np.arange(n(d))/SR
def filt(x,kind,f,o=2):
    f=np.clip(np.array(f,float),20,SR/2*0.98); return sosfilt(butter(o,f/(SR/2),kind,output='sos'),x,axis=0)
def noise(d): return rng.standard_normal(n(d))
def note(m): return 440*2**((m-69)/12)
def fade(x,a=0.003,r=0.01):
    x=x.copy(); k=max(1,n(a)); q=max(1,n(r)); s=(slice(None),)+(None,)*(x.ndim-1)
    x[:k]*=np.linspace(0,1,k)[s]; x[-q:]*=np.linspace(1,0,q)[s]; return x
def sweep(d,f0,f1,k=1.0):   # phase of a glide
    t=T(d)/d; f=f0*(f1/f0)**(t**k); return 2*np.pi*np.cumsum(f)/SR
def movebp(x,f0,f1,q=1.6,steps=48,k=1.0):  # moving band by crossfaded blocks
    m=len(x); out=np.zeros(m); hop=m/steps; w=int(hop*2)+2; win=np.hanning(w)
    for i in range(steps+1):
        c=int(i*hop); a=max(0,c-w//2); e=min(m,c+w//2)
        if e<=a: continue
        f=f0*(f1/f0)**((i/steps)**k); seg=x[max(0,a-600):e]
        y=filt(seg,'bandpass',[f/q,min(f*q,SR*0.48)])[a-max(0,a-600):]
        ww=win[a-(c-w//2):a-(c-w//2)+len(y)]; out[a:a+len(ww)]+=y[:len(ww)]*ww
    return out
# --- voices
def kick(p=1.0):
    d=0.42; t=T(d); f=46+150*np.exp(-t*38); x=np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t*7.5)
    c=filt(noise(0.012),'highpass',2500)*np.exp(-T(0.012)*400); x[:len(c)]+=c*0.35
    return fade(np.tanh(x*2.1*p)*0.9,0.0005,0.03)
def clap():
    x=np.zeros(n(0.32)); 
    for d in (0,0.011,0.023): 
        k=n(d); y=noise(0.3)*np.exp(-T(0.3)*(24 if d>0.02 else 90)); x[k:k+len(y)]+=y[:len(x)-k]
    x=filt(filt(x,'highpass',900),'lowpass',9500); s=np.sin(2*np.pi*190*T(0.32))*np.exp(-T(0.32)*28)
    return fade(np.tanh((x*0.55+s*0.5)*1.4)*0.75)
def hat(d=0.045,o=False):
    k=0.24 if o else d; return fade(filt(noise(k),'highpass',7800,4)*np.exp(-T(k)*(16 if o else 70))*0.5,0.0005)
def b808(m,d,to=None,drive=2.6):
    t=T(d); f=np.full(len(t),note(m)); 
    if to is not None: g=np.clip((t-d*0.45)/(d*0.4),0,1); f=note(m)*(note(to)/note(m))**(g*g*(3-2*g))
    f=f*(1+1.6*np.exp(-t*55)); x=np.sin(2*np.pi*np.cumsum(f)/SR)
    return fade(np.tanh(x*drive*np.exp(-t*0.9))*0.75,0.002,0.05)
def saws(m,d,v=7,det=0.13,cut=6000,env=None):
    t=T(d); out=np.zeros((len(t),2))
    for i in range(v):
        o=(i/(v-1)*2-1) if v>1 else 0; f=note(m+o*det); ph=(rng.random()+f*t)%1; s=2*ph-1
        # soften the edge
        dt=f/SR; a=ph<dt; z=ph>1-dt; s[a]-=(2*(ph[a]/dt)-(ph[a]/dt)**2-1); s[z]-=((ph[z]-1)/dt)**2+2*((ph[z]-1)/dt)+1
        p=o*0.8; out[:,0]+=s*np.cos((p+1)*np.pi/4); out[:,1]+=s*np.sin((p+1)*np.pi/4)
    out/=np.sqrt(v)*1.3
    if env is None: return filt(out,'lowpass',cut)
    lo=filt(out,'lowpass',env[0]); hi=filt(out,'lowpass',env[1]); e=np.exp(-t*env[2])[:,None]; return lo*(1-e)+hi*e
def stab(ms,d,cut=(700,9000,9),g=1.0):
    x=sum(saws(m,d,7,0.14,env=cut) for m in ms)/np.sqrt(len(ms)); return fade(x*np.exp(-T(d)*(2.2/d*0.6))[:,None]*g,0.002,0.03)
def pad(ms,d,cut=1400): 
    x=sum(saws(m,d,7,0.10,cut=cut) for m in ms)/np.sqrt(len(ms)); a=n(min(0.35,d*0.3)); return fade(x,min(0.35,d*0.3),min(0.5,d*0.35))
def pluck(m,d=0.35,br=1.0):
    t=T(d); f=note(m); x=np.sin(2*np.pi*f*t+2.2*br*np.exp(-t*16)*np.sin(2*np.pi*2*f*t))+0.35*np.sin(2*np.pi*2*f*t)*np.exp(-t*9)
    return fade(x*np.exp(-t*8)*0.6,0.001,0.02)
def bell(m,d=2.2):
    t=T(d); f=note(m); x=sum(a*np.sin(2*np.pi*f*r*t)*np.exp(-t*k) for r,a,k in [(1,1,1.8),(2.0,.5,2.6),(2.76,.42,3.6),(4.07,.2,5.5),(5.4,.13,8)]); return fade(x*0.4,0.001,0.2)
def keys(m,d=1.6):
    t=T(d); f=note(m); x=sum(np.sin(2*np.pi*f*h*(1+0.0004*h*h)*t)*np.exp(-t*(1.6+0.9*h))/h**1.25 for h in range(1,9)); x[:n(.008)]+=filt(noise(.008),'lowpass',2500)*0.12; return fade(x*0.5,0.002,0.12)
def choir(m,d,v=(730,1090,2440)):
    s=saws(m,d,7,0.16,cut=9000); return fade(sum(filt(s,'bandpass',[f*0.9,f*1.1])*g for f,g in zip(v,(1,.7,.35)))*2.2,0.06,0.12)
def chop(m,d,v=(800,1150,2900)):
    x=choir(m,d,v); t=T(d)[:len(x)]; return fade(x*np.minimum(1,t/0.01)[:,None]*np.exp(-t*4)[:,None],0.004,0.03)
def boom(d=2.4):
    t=T(d); x=np.sin(2*np.pi*np.cumsum(34+90*np.exp(-t*16))/SR)*np.exp(-t*2.1); y=filt(noise(d),'lowpass',2600)*np.exp(-t*5)*0.35; z=filt(noise(d),'highpass',5000)*np.exp(-t*3.2)*0.16
    return fade(np.tanh((x*1.3+y+z)*1.5)*0.9,0.001,0.3)
def whoosh(d,up=True,f=(300,6500)):
    t=T(d)/d; e=np.sin(np.pi*np.clip(t,0,1)**(1.9 if up else .55))**2; x=movebp(noise(d),*(f if up else f[::-1])); y=movebp(noise(d),*(f if up else f[::-1])); return fade(np.stack([x*(1.1-t*.6),y*(.5+t*.6)],1)*e[:,None]*1.5)
def riser(d,m=53):
    t=T(d)/d; x=movebp(noise(d),500,11000,1.8,60)*t**2*1.3; ph=sweep(d,note(m),note(m+24),1.4); y=sum(((ph*k/(2*np.pi))%1*2-1) for k in (1,1.007,.993)); y=filt(y,'lowpass',5200)*t**2.2*0.17; return fade(x+y,0.01,0.004)
def rev(x): return x[::-1].copy()
def click(f=2400): 
    t=T(.03); return fade((np.sin(2*np.pi*f*t)*np.exp(-t*260)+filt(noise(.03),'highpass',3000)*np.exp(-t*500)*.5)*0.6,0.0003,0.005)
def tick(k=0): t=T(.05); return fade(np.sin(2*np.pi*(1500+k)*t)*np.exp(-t*140)*.5,0.0003)
def zap(d,f0,f1): return fade(np.sin(sweep(d,f0,f1,.6))*np.linspace(1,.2,n(d))*.6)
# --- harmony: F minor. chord every 4 beats
CH=[[53,56,60,65,68],[49,56,61,65,68],[56,60,63,68,72],[51,58,63,67,70]]; RT=[29,25,32,27]
def groove(a,z,lead=True,bass=True,hats=True,chords=True,cut=(700,9000,9),g=1.0,off=0):
    x=a
    while x<z-1e-6:
        q=x-a; bar=int(q//4+off)%4; p=q%4
        if abs(p%1)<1e-6:
            if p in (0.0,) : KICKS.append(x); add('drum',x,kick(),.95*g)
            if p==2.0: add('drum',x,clap(),.72*g,wet=.12)
        if any(abs(p-k)<1e-6 for k in (0.75,2.5,3.25)): KICKS.append(x); add('drum',x,kick(),.8*g)
        if bass:
            for k,d,m,to in ((0,.72,0,None),(.75,1.2,0,None),(2.5,.7,0,12),(3.25,.7,0,-2 if bar!=3 else 3)):
                if abs(p-k)<1e-6 and x+0.01<z: add('bass',x,b808(RT[bar]+(0 if RT[bar]>26 else 12),d*b,None if to is None else RT[bar]+(0 if RT[bar]>26 else 12)+to),.62*g)
        if hats:
            if abs((p*2)%1)<1e-6: add('drum',x,hat(),(.34 if p%1 else .24)*g,pan=.18)
            if abs(p-1.75)<1e-6 or abs(p-3.75)<1e-6:
                for j in range(4): add('drum',x+j/16,hat(.03),(.16+.05*j)*g,pan=-.3+.2*j)
            if abs(p-1.5)<1e-6 or abs(p-3.5)<1e-6: add('drum',x,hat(o=True),.17*g,pan=-.2)
        if chords and any(abs(p-k)<1e-6 for k in (0,.75,1.5,2.5,3.25)): add('music',x,stab(CH[bar],.42*b*1.6,cut),.42*g,wet=.22)
        if lead:
            pat={0:68,.5:72,.75:75,1.25:77,1.5:75,2:72,2.5:68,2.75:70,3.25:72,3.5:75} if bar%2==0 else {0:73,.5:72,.75:68,1.25:65,1.5:68,2:72,2.5:75,3:77,3.5:80}
            for k,m in pat.items():
                if abs(p-k)<1e-6: add('music',x,pluck(m,.34,1.2),.30*g,pan=.25 if int(k*4)%2 else -.25,wet=.35)
        x=round(x+.25,6)
KICKS=[]
def slam(at,ms,g=1.0,d=.5):
    KICKS.append(at); add('drum',at,kick(1.2),.95*g); add('music',at,stab(ms,d,(900,12000,7)),.62*g,wet=.3); add('drum',at,clap(),.42*g,wet=.12)
F5=[53,60,65,68,72]
# 0–8: the dull part
add('music',0,pad([29,41,53],8*b*.97,420),.30); add('fx',0,filt(noise(8*b),'lowpass',240)*np.linspace(.3,1.4,n(8*b)),.28)
steps=[0,1,2,3]+[4,4.5,5,5.5]+[6+ (k/6)**(1/2.2) for k in range(0,24) if (k/6)**(1/2.2)<1.62]
for i,s in enumerate(steps): add('fx',s,tick(i*14),.34+.012*i,pan=(-.3 if i%2 else .3),wet=.25)
for s in (0,1,2,3): add('music',s,keys(65-12*(s%2)),.18,wet=.4)
add('fx',5.6,riser(2.0*b,41),.42); add('fx',7.5,zap(.5*b,2600,40),.5,wet=.3)
# 8–12: what if you could feel it
for s,ms in ((8,[53,60,68]),(9,[49,61,65])):
    add('music',s,sum(keys(m,2.0) for m in ms),.42,wet=.6); add('bass',s,b808(ms[0]-24 if ms[0]>49 else 25,.8*b,drive=1.4),.4)
add('drum',10,kick(),.8); KICKS.append(10); add('music',10,choir(56,1.9*b)+choir(63,1.9*b)+choir(68,1.9*b),.30,wet=.5); add('fx',10,riser(1.9*b),.95)
for k in range(8): add('drum',11+k/8*.86,clap(),.16+.05*k)
add('fx',11.35,rev(boom(1.4))[-n(.52*b):]*0+0,1) if False else None
# 12–20: drop
add('fx',12,boom(3.0),.85,wet=.25); groove(12,16,g=1.0)
prog=[65,68,70,72,73,75,77,80]
for k in range(8):
    at=16+k/2; slam(at,[prog[k]-12,prog[k]-5,prog[k],prog[k]+(3 if k%2==0 else 4)],.92,.24); add('bass',at,b808([29,32,34,36,25,27,29,32][k],.42*b),.6); add('drum',at+.25,hat(),.34); add('fx',at-.10,whoosh(.16,True,(900,9000)),.30)
add('fx',18.6,riser(1.4*b,53),.5)
# 20–27: one word, one cut
add('fx',20,boom(2.2),.7); groove(20,27,lead=False,chords=False,g=.95)
for i,(s,c) in enumerate([(20,0),(21,0),(22,1),(22.5,1),(23,1),(24,2),(25,3)]):
    add('music',s,stab([m+12*(i%2) for m in CH[c]],.6*b if s!=25 else 1.6*b,(900,12000,6)),.66,wet=.3); add('fx',s-.2,whoosh(.32*b*1.2,True,(500,8000)),.55)
    add('music',s,chop([68,72,75,72,77,75,80][i],.5*b),.34,wet=.35)
# 27–31: pull out
add('fx',26.9,whoosh(2.4*b,False,(200,7000)),.8)
for bar,(s,c) in enumerate(((27,0),(29,1))): add('music',s,pad(CH[c],2.1*b,1100+1400*bar),.42,wet=.5)
for i in range(16): add('music',27+i*.25,pluck([65,68,72,75,77,75,72,68][i%8]+(12 if i%8>3 else 0),.3,.7+.05*i),.12+.013*i,pan=np.sin(i*1.3)*.7,wet=.6)
add('fx',29.4,riser(1.55*b,53),.5)
# 31–36
add('fx',31,boom(2.4),.8,wet=.2); groove(31,34.5,g=.95,off=0)
for i in range(13): add('fx',31+.85*(i/13)**1.8,tick(i*110),.22)
add('music',31.5,chop(75,.5*b),.3,wet=.4); add('music',32,chop(80,.6*b),.3,wet=.4)
add('fx',34.5,riser(1.4*b,48),.6); add('fx',35,rev(boom(1.0))[-n(b):],.55)
# 36–38
add('bass',36,b808(29,1.5*b,drive=1.3),.5); add('music',36,sum(keys(m,1.4) for m in (53,60,63)),.34,wet=.6)
add('music',36.87,sum(bell(m,2) for m in (77,80,84)),.24,wet=.8); add('fx',36.87,whoosh(.4*b,True,(2000,12000)),.3); add('fx',37.5,whoosh(.6*b,True),.6)
# five vibes, two beats each
add('music',38,sum(keys(m,1.4) for m in (53,56,60)),.46,wet=.8); add('music',39,keys(63,1.2)+keys(68,1.2)*.8,.40,wet=.8); add('fx',38,filt(noise(2*b),'bandpass',[1500,6000]),.05); add('music',38,pad([41,53,56],2*b,500),.35,wet=.4)
add('music',40,pad([49,56,65,72],2*b,1800),.42,wet=.7); [add('music',40+i*.5,bell([77,72,80,75][i],1.2),.15,pan=(-1)**i*.5,wet=.9) for i in range(4)]; add('fx',40,filt(noise(2*b),'bandpass',[300,1200])*np.sin(np.pi*T(2*b)/(2*b))**2,.10)
for i,s in enumerate(np.arange(42,44,.25)): add('music',s,pluck([68,72,75,80,84,80,75,72][i],.3,1.6),.34,pan=(-1)**i*.35,wet=.3)
for s in (42,43): add('drum',s,kick(),.8); KICKS.append(s); add('drum',s+.5,clap(),.55,wet=.1); add('music',s+.5,stab([68,72,75,80],.3*b*1.2,(1200,11000,10)),.36,wet=.2)
for s in np.arange(42,44,.25): add('drum',s,hat(),.24)
add('bass',42,b808(32,.7*b),.5); add('bass',43,b808(32,.7*b),.5)
add('fx',44,boom(1.6),.7)
for s in (44,44.5,45,45.5): slam(s,[53,60,65,68,77],.95,.3); add('bass',s,b808([29,29,32,27][int((s-44)*2)],.45*b,drive=4),.68)
for s in np.arange(44,46,.125): add('drum',s,hat(.03),.26,pan=.2*np.sin(s*9))
add('music',44.5,chop(77,.4*b),.36,wet=.3); add('music',45.5,chop(80,.4*b),.36,wet=.3)
add('bass',46,b808(17+12,1.7*b,22,3),.75); add('music',46,sum(bell(m,3) for m in (41,48,53)),.42,wet=.8); add('music',46,choir(41,1.6*b,(400,750,2300))+choir(48,1.6*b,(400,750,2300)),.42,wet=.7); add('drum',46,kick(),.9); KICKS.append(46); add('drum',47,clap(),.35,wet=.8)
add('fx',47.15,riser(.85*b,41),.55); add('fx',47.3,zap(.7*b,3200,110),.25,wet=.3)
# 48–60 velocity
add('fx',48,boom(1.4),.4); add('music',48,pad([53,60,65],4*b,700),.30,wet=.4)
ph=[]
t=T(3.6*b); f=note(53)*2**(np.interp(t/b,[0,.1,1.3,1.7,2.4,2.7,3.4,3.6],[0,0,1,1,1.42,1.42,2,2])); add('music',48,fade(np.sin(2*np.pi*np.cumsum(f)/SR)*.4+np.sin(4*np.pi*np.cumsum(f)/SR)*.12,.05,.1),.34,wet=.5)
for s in (49.6,50.4,50.65,51.4): add('fx',s,click(2100 if s in(49.6,50.65) else 1500),.6)
for s in np.arange(48,52,.5): add('drum',s,hat(),.16+.02*(s-48)); 
for s in (50,51): add('drum',s,kick(),.6); KICKS.append(s)
add('fx',51.2,riser(.85*b,53),.45)
add('fx',52,whoosh(.8*b,True,(500,9000)),1.0); slam(52,F5,.9,.35)
add('bass',52.75,b808(29,2.1*b,24,2.2),.62); add('music',52.75,choir(53,2.1*b)+choir(60,2.1*b),.34,wet=.6); [add('drum',52.75+k*.5,hat(.05),.2) for k in range(4)]
add('fx',54.75,whoosh(.95*b,True,(500,10000)),1.0); slam(54.9,[56,63,68,72],.9,.35); add('fx',55.2,riser(.8*b,60),.5)
for s,g in ((56,1),(57,.95),(58,.95),(59,1)): slam(s,CH[int(s-56)],g,.4)
add('fx',55.9,whoosh(.4*b,True,(700,9000)),.7); add('bass',56,b808(29,.8*b),.65); add('bass',57,b808(25+12,1.9*b,25,2.6),.7); add('bass',59,b808(27,.6*b),.65); add('fx',59.2,whoosh(.6*b,True,(500,9000)),.9)
for s in (56.5,56.75,59.25,59.5): add('drum',s,hat(),.3)
# 60–76 the app
add('fx',60,boom(2.2),.7,wet=.2); add('fx',59.95,whoosh(1.2*b,False),.5)
groove(60,64,g=.72,chords=False); add('music',60,pad(CH[0],4*b,900),.36,wet=.4)
add('music',64,pad(CH[1],2*b,1500),.36,wet=.4); [add('drum',s,hat(),.22) for s in np.arange(64,66,.5)]; add('fx',63.6,whoosh(1.3*b,True,(200,4000)),.5); add('fx',64.6,riser(1.38*b,53),.6)
[add('drum',65+k/8,clap(),.10+.05*k) for k in range(8)]
add('fx',66,click(2600),1.0); add('fx',66.02,boom(2.6),.85,wet=.2); groove(66,71,g=1.0,off=2)
add('fx',67.9,whoosh(1.1*b,True),.5); add('fx',70.1,whoosh(.9*b,True),.5)
for i,s in enumerate((71,72,73,74)): slam(s,CH[i],.98,.6); add('bass',s,b808(RT[i] if RT[i]>26 else RT[i]+12,.8*b),.65); add('fx',s-.16,whoosh(.3*b,True,(900,9000)),.45); add('fx',s,click(1800),.6); [add('drum',s+k/4,hat(),.28) for k in (1,2,3)]; add('drum',s+.5,clap(),.3)
add('bass',75,b808(29,.8*b,41),.6); add('drum',75,kick(),.9); KICKS.append(75); [add('drum',75+k/8,hat(.03),.2+.02*k) for k in range(8)]; add('fx',75.2,whoosh(.8*b,True),.9)
# 76–84 clips
add('fx',76,boom(1.8),.6); groove(76,80.5,g=.95,off=1)
for s,m in ((76,80),(77,84),(77.5,80),(78.5,75),(79.5,77)): add('music',s,chop(m,.45*b),.36,wet=.4)
add('fx',79.4,whoosh(1.0*b,True),.5); add('fx',80.6,zap(.18*b,500,2400),.45,wet=.5); add('music',80.6,sum(bell(m,1.6) for m in (80,84,87)),.18,wet=.8); add('music',80.5,pad(CH[2],1.5*b,2200),.34,wet=.5)
groove(82,83.4,g=.95,off=3,lead=False); add('fx',82.6,riser(1.35*b,53),.75)
# 84–90 numbers
for i,s in enumerate(range(84,90)): m=[53,56,58,60,61,63][i]; slam(s,[m,m+7,m+12,m+(15 if i%2==0 else 16),m+19],1.0,.55); add('bass',s,b808([29,32,34,36,25,27][i],.8*b,drive=3),.68); [add('drum',s+k/4,hat(),.3) for k in (1,2,3)]; add('drum',s+.5,clap(),.34); add('fx',s-.12,whoosh(.26*b,True,(900,9000)),.4)
# 90 nothing, a star
[add('music',90.6+i*.12,bell(m,1.4),.16,pan=(-.5+.33*i),wet=.9) for i,m in enumerate((89,92,96,101))]
add('fx',91,rev(boom(1.4))[-n(.98*b):],.6); add('fx',90.9,riser(1.08*b,53),.5)
# 92 the name
KICKS.append(92); add('drum',92,kick(1.3),1.0); add('fx',92,boom(4.0),1.0,wet=.35); add('music',92,pad([41,53,60,65,68,72],8*b,4200),.62,wet=.5); add('bass',92,b808(29,5*b,drive=1.8),.6); add('music',92,choir(65,5*b)+choir(72,5*b),.22,wet=.7)
for i,m in enumerate((72,75,77,80)): add('music',93.75+i*.14,bell(m,2),.26,pan=-.45+.3*i,wet=.6)
for i,m in enumerate((80,77,75,72,68,72)): add('music',96+i*.5,keys(m,1.8),.24,pan=.2*(-1)**i,wet=.8)
add('music',100,pad([37,49,56,65,68],3.9*b,1500),.42,wet=.6); add('music',100,sum(keys(m,3) for m in (49,56,65,80)),.24,wet=.8)
# --- mix
duck=np.ones(L+SR*6); t=T(.34); curve=1-.62*np.exp(-t*12)
for k in KICKS: i=n(k*b); duck[i:i+len(curve)]=np.minimum(duck[i:i+len(curve)],curve[:len(duck)-i])
ir=np.stack([rng.standard_normal(n(2.4))*np.exp(-T(2.4)*2.7) for _ in (0,1)],1); ir=filt(filt(ir,'highpass',260),'lowpass',6800); ir/=np.sqrt((ir**2).sum(0)); 
wet=np.stack([fftconvolve(bus['wet'][:,c],ir[:,c])[:len(duck)] for c in (0,1)],1)
music=filt(bus['music'],'highpass',95)*duck[:,None]
grit=np.stack([filt(np.tanh(filt(bus['bass'][:,c],'highpass',70)*7+bus['bass'][:,c]*3),'bandpass',[160,1500]) for c in (0,1)],1)
def spread(x,ms,g):  # a short, late copy, one side against the other: wider, and still whole in mono
    k=n(ms/1000); d=np.zeros(len(x)); d[k:]=filt(x.mean(1),'highpass',400)[:-k]; return np.stack([x[:,0]+d*g,x[:,1]-d*g],1)
music=spread(music,13,.38); drum=bus['drum']; top=filt(drum,'highpass',2500); fx=bus['fx']; low=filt(fx,'lowpass',110)
bd=(.35+.65*duck[:,None])
mix=(filt(drum,'highpass',38)*.80+spread(top,9,.25)*.55)+filt(bus['bass'],'highpass',33)*.50*bd+grit*.26*bd+music*1.75+(fx-low*.45)*.80+wet*1.0*(.4+.6*duck[:,None])
mix=mix[:L]; mix[n(89.86*b):n(90.55*b)]*=np.linspace(1,0,n(.05))[-1] if False else 1
i0,i1=n(89.88*b),n(90.58*b); mix[i0:i1]*=np.maximum(.0,1-np.arange(i1-i0)/n(.05))[:,None]
i0,i1=n(11.88*b),n(12*b); mix[i0:i1]*=.12
i0,i1=n(7.9*b),n(8*b); mix[i0:i1]*=.05
for c in (20,31,56,66,92):
    i0,i1=n((c-.13)*b),n(c*b); k=n(.012); w=np.full(i1-i0,.10); w[:k]=np.linspace(1,.10,k); mix[i0:i1]*=w[:,None]
e=np.ones(L); q=n(3.2*b); e[-q:]=np.cos(np.linspace(0,np.pi/2,q))**1.5; mix*=e[:,None]
pts=[(0,.55),(7.9,.62),(8,.62),(11.9,.78),(12,1.12),(27,1.12),(27.2,.82),(30.9,.95),(31,1.1),(35.9,1),(36,.72),(42,.75),(42.1,1.0),(44,1.12),(48,1.0),(48.1,.8),(51.9,.9),(52,1.1),(60,1.05),(65.9,.98),(66,1.14),(84,1.12),(89.9,1.18),(91.9,.9),(92,.98),(104,.85)]
mix*=np.interp(np.arange(L)/SR/b,[p for p,_ in pts],[v for _,v in pts])[:,None]
side=filt(mix[:,0]-mix[:,1],'highpass',140)/2; mid=mix.mean(1); mix=np.stack([mid+side,mid-side],1)
mix=filt(mix,'highpass',24); env=np.abs(mix).max(1); g=0.98
x=np.tanh(mix*g*1.25)/np.tanh(1.25)*1.0; x=x/np.abs(x).max()*10**(-1.2/20)
wavfile.write(sys.argv[1],SR,(x*32767).astype(np.int16))
r=lambda a,z: 20*np.log10(np.sqrt((x[n(a*b):n(z*b)]**2).mean())+1e-9)
print('seconds',L/SR,'peak before',round(float(np.abs(mix).max()),2),'clipped share',round(float((np.abs(mix*g*1.25)>1.6).mean()*100),2),'%')
for a,z in ((0,4),(4,8),(8,12),(12,16),(16,20),(20,27),(27,31),(31,34.5),(36,38),(38,40),(40,42),(42,44),(44,46),(46,48),(48,52),(52,56),(56,60),(60,64),(66,71),(71,75),(76,80),(84,89.8),(90,90.5),(92,96),(96,100),(102,104)): print(f'{a}-{z}: {r(a,z):.1f} dB',end=' | ')
print()
