"""Synthesises every sound effect and the Bellwarden's music. python3 make_sfx.py <repo root>"""
import numpy as np, sys, os, wave, subprocess
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100; R=np.random.default_rng(7); ROOT=sys.argv[1] if len(sys.argv)>1 else '.'
def t(d): return np.arange(int(SR*d))/SR
def nz(d): return R.normal(0,1,int(SR*d))
def bp(x,lo,hi,o=2): return sosfilt(butter(o,[max(lo,10)/(SR/2),min(hi,SR*.49)/(SR/2)],'band',output='sos'),x)
def lp(x,f,o=2): return sosfilt(butter(o,f/(SR/2),output='sos'),x)
def hp(x,f,o=2): return sosfilt(butter(o,f/(SR/2),'high',output='sos'),x)
def env(d,a,k): x=t(d); return np.minimum(x/max(a,1e-4),1)*np.exp(-x*k)
def mix(*p):
    n=max(int(o*SR)+len(x) for o,x in p); y=np.zeros(n)
    for o,x in p: i=int(o*SR); y[i:i+len(x)]+=x
    return y
def sweepbp(x,f0,f1,q=2.,curve=1.):
    # time-varying resonant band-pass (state variable filter)
    n=len(x); u=np.linspace(0,1,n)**curve; f=f0*(f1/f0)**u if np.ndim(f1)==0 else f1; g=2*np.sin(np.pi*np.minimum(f,SR*.16)/SR); lo=ba=0.; o=np.empty(n); k=1/q
    for i in range(n): lo+=g[i]*ba; h=x[i]-lo-k*ba; ba+=g[i]*h; o[i]=ba
    return o
def room(x,d=.5,k=9.,w=.18,bright=4000):
    ir=lp(nz(d),bright)*np.exp(-t(d)*k); ir[0]=0; ir/=np.sqrt((ir**2).sum()); y=fftconvolve(x,ir); y[:len(x)]+=x/w; return y*w
def modes(fr,am,dk,d,det=0.):
    x=t(d); y=np.zeros(len(x))
    for f,a,k in zip(fr,am,dk): y+=a*np.sin(2*np.pi*f*x+R.uniform(0,6))*np.exp(-x*k)+(a*.6*np.sin(2*np.pi*f*(1+det)*x)*np.exp(-x*k) if det else 0)
    return y
def save(n,x,pk=.85,fade=.01):
    x=np.tanh(x/np.abs(x).max()*1.15); x=x/np.abs(x).max()*pk; k=int(fade*SR); x[-k:]*=np.linspace(1,0,k); os.makedirs(ROOT+'/assets/sfx',exist_ok=True)
    w=wave.open(f'{ROOT}/assets/sfx/{n}.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def whoosh(d,f0,f1,pk,q=1.6):
    u=np.linspace(0,1,int(SR*d)); e=np.exp(-((u-pk)/.17)**2); f=f0+(f1-f0)*np.exp(-((u-pk)/.22)**2); return sweepbp(nz(d),f0,f,q)*e+.25*hp(nz(d),5000)*e**3
def thud(f=70,d=.3,k=14,n=.5): x=t(d); return np.sin(2*np.pi*np.cumsum(f*(1+1.6*np.exp(-x*45)))/SR)*np.exp(-x*k)+n*lp(nz(d),700)*np.exp(-x*38)
def steel(base,d,k,br=1.): fr=base*np.array([1,1.52,2.31,2.74,3.67,4.45,5.12,6.38,7.9,9.6]); return modes(fr,np.array([.7,1,.8,.9,.6,.55,.5,.4,.3,.22])*br**np.arange(10),k*(1+.35*np.arange(10)),d,.0017)
for i in range(1,4): save(f'swing{i}',whoosh(.30+.03*i,260,1500+260*i,.45),.7)
save('spin',whoosh(.48,190,1900,.5,2.)+.6*whoosh(.48,90,500,.5),.8)
for i in range(1,5):
    d=.34; x=1.0*thud(62+7*i,d,17,.4)+.9*bp(nz(d),500,2600)*env(d,.001,34)+.55*sweepbp(nz(d),1700,420,3)*env(d,.012,17)+.3*hp(nz(d),4200)*env(d,.001,75); save(f'hit{i}',room(x,.3,16,.3))
for i in range(1,3):   # the hero, struck: breath forced out
    d=.42; x=t(d); f=165*(1-.35*x/d)*(1+.02*np.sin(2*np.pi*31*x)); g=np.sign(np.sin(2*np.pi*np.cumsum(f)/SR))*.4+np.sin(2*np.pi*np.cumsum(f)/SR); v=(bp(g,480,800)+.7*bp(g,1000,1400)+.25*bp(g,2300,2900)+.4*bp(nz(d),700,3000))*env(d,.012,9); save(f'hurt{i}',mix((0,.7*thud(75,.25,18)),(.015,1.6*v)))
save('roll',room(mix((0,.6*bp(nz(.5),200,1800)*np.exp(-((t(.5)-.2)/.12)**2)),(.08,.5*thud(80,.2,20)),(.26,.6*thud(66,.24,17)),(.3,.3*bp(nz(.2),900,4000)*env(.2,.02,18))),.25,16,.3),.6)
save('lock',modes([1180,2360],[1,.3],[38,50],.14),.4); save('blip',modes([620,930],[1,.4],[60,75],.09),.4)
save('charged',room(steel(520,1.2,3.4)*.5+modes([392,587,784],[.6,.5,.4],[2.6,3,3.4],1.2),.8,5,.4),.55)
save('shard',room(mix((0,modes([2100,3350,4800],[1,.7,.4],[22,28,35],.3)),(.05,.6*modes([2600,3900],[1,.6],[24,30],.3))),.3,10,.4),.5)
x=t(1.1); save('heart',room(modes([261.6,392,523.2,659.2],[.8,.6,.5,.35],[2.6,3,3.3,3.8],1.1)*np.minimum(x/.06,1)+.10*bp(nz(1.1),2500,7000)*np.exp(-((x-.2)/.15)**2),.9,4,.4),.55)
for i in range(1,3): save(f'swipe{i}',whoosh(.42,150,760+150*i,.5,1.8),.75)
def voice(d,f0,rough,form,seed,breath=.35):
    r=np.random.default_rng(seed); x=t(d); w=np.cumsum(r.normal(0,1,len(x))); w=lp(w-np.linspace(w[0],w[-1],len(w)),5); w/=np.abs(w).max()+1e-9; f=f0*(1+.16*w+.10*np.sin(2*np.pi*r.uniform(1.5,3)*x)); ph=np.cumsum(f)/SR; g=2*((ph%1)-.5)-.8*(((ph*.5)%1)-.5)*rough; g=g*(1+rough*.8*lp(r.normal(0,1,len(x)),60)*12)+breath*r.normal(0,1,len(x)); y=sum(a*bp(g,c*.86,c*1.16) for c,a in form); return y*np.sin(np.pi*np.minimum(x/d,1))**.6
for i in range(1,5): save(f'groan{i}',room(voice(1.1+.25*i,58+9*i,1.,[(420+40*i,1),(900+70*i,.7),(2300,.25)],20+i),.6,7,.35),.75)
for i in range(1,3): save(f'die{i}',room(voice(1.5,74-10*i,1.2,[(520,1),(980,.7),(2400,.3)],40+i,.6)*np.linspace(1,.35,int(SR*1.5)),.7,6,.35),.8)
for i in range(1,3): c=voice(.30,150+20*i,.8,[(900,1),(1700,.7),(2900,.4)],60+i,1.6); save(f'cough{i}',room(mix((0,c),(.36,.7*c)),.3,12,.3),.6)
def bell(f,d,k,cr=.0): r=np.array([.5,1,1.19,1.5,2,2.51,3.01,4.05,5.4,6.8]); a=np.array([.9,1,.75,.45,.8,.4,.35,.25,.15,.1]); y=modes(f*r,a,k*np.array([.45,.7,.9,1.1,1,1.5,1.9,2.6,3.6,4.8]),d,.0035); return y+cr*(np.sin(2*np.pi*f*2.13*t(d))*np.sign(np.sin(2*np.pi*f*.5*t(d)))*np.exp(-t(d)*k*2.2)) 
save('toll',room(mix((0,bell(92,4.6,.85,.35)),(0,.5*bp(nz(.05),900,5000)*env(.05,.001,70))),1.6,2.4,.35),.9,.5)
save('gameover',room(mix((0,bell(69,4.,.8,.3)),(.0,.6*thud(42,1.2,3,.1))),1.6,2.2,.4),.8,.5)
save('stomp',room(mix((0,thud(74,.35,13,.5)),(0,.35*modes([310,520,870],[1,.6,.4],[30,38,45],.25))),.35,12,.3),.8)
save('land',thud(82,.24,19,.8)+.35*bp(nz(.24),700,4200)*env(.24,.002,26),.6); save('jump',.7*whoosh(.24,220,900,.4)+.25*thud(95,.24,24),.5)
for i in range(1,4): save(f'block{i}',room(mix((0,.9*thud(120,.3,20,.7)),(0,.55*steel(430+60*i,.6,11)),(0,.5*modes([240,410,690],[1,.7,.5],[24,30,38],.3))),.35,11,.3),.8)
save('parry',room(mix((0,1.1*steel(890,1.5,4.2,.97)),(0,.6*hp(nz(.05),3000)*env(.05,.0005,80)),(0,.7*thud(130,.3,18,.3)),(.012,.5*steel(1340,1.2,5.5))),.9,5,.4),.95,.1)
save('break',room(mix((0,1.1*thud(48,.6,8,.5)),(0,.6*bp(nz(.4),300,2400)*env(.4,.001,14)),(.0,.4*steel(300,.9,6)),(.09,.35*bp(nz(.4),900,5000)*env(.4,.02,12))),.8,5,.35),.95,.1)
save('thunk',mix((0,thud(190,.2,28,.5)),(0,.5*modes([420,760,1300],[1,.6,.4],[34,42,50],.2)),(.01,.25*modes([88],[1],[14],.35))),.7)
d=2.2; save('boom',room(mix((0,1.4*thud(38,d,3.2,.2)),(0,1.1*lp(nz(d),900)*env(d,.002,5)),(0,.8*bp(nz(.3),400,6000)*env(.3,.0005,20)),(.15,.4*lp(nz(1.8),350)*env(1.8,.1,2.6))),1.2,3,.4),.98,.3)
save('bowshot',mix((0,.8*modes([148,296,455],[1,.6,.4],[20,26,34],.3)),(.01,.6*whoosh(.25,500,2600,.25))),.7); save('draw',sweepbp(nz(.5),420,980,6)*np.minimum(t(.5)/.1,1)*(.5+.5*(np.sin(2*np.pi*38*t(.5))>0))*env(.5,.05,2),.35)
save('fuse',hp(nz(1.),3200)*(.5+.5*np.abs(lp(nz(1.),40))*9)*env(1.,.02,1.5),.4)
x=.5*thud(95,.35,16,.5); cr=sweepbp(nz(.7),380,720,14)*(np.sin(2*np.pi*np.cumsum(26+22*t(.7))/SR)>.2)*np.sin(np.pi*t(.7)/.7); save('door',room(mix((0,.35*modes([1100,1900],[1,.6],[60,70],.1)),(.06,.7*cr),(.72,1.6*x)),.4,9,.3),.7)
def chirp(d,f,h,seed): x=t(d); ph=np.cumsum(np.interp(x/d,np.linspace(0,1,len(f)),f))/SR; return sum(np.sin(2*np.pi*ph*(i+1))/(i+1)**h for i in range(8))*np.sin(np.pi*x/d)**.7
for i in range(1,3): save(f'cluck{i}',mix(*[(o,bp(chirp(.09,[420,760+60*i,480],.5,0)+.2*nz(.09)*np.sin(np.pi*t(.09)/.09),500,3400)) for o in (0,.17,.31+.05*i)],(.52,bp(chirp(.22,[500,980,620],.5,0),500,3600))),.5)
for i in range(1,3): b=bp(chirp(.17,[260,520+40*i,230],.3,0)+.7*nz(.17)*np.sin(np.pi*t(.17)/.17),260,2800); save(f'bark{i}',room(mix((0,b),(.27,.9*b)),.4,9,.3),.7)
save('meow',room(bp(chirp(.75,[480,760,820,640,420],1.0,0),500,4200),.3,10,.3),.4)
for i in range(1,7): d=.17; save(f'step{i}',.7*thud(76+6*i,d,30,.5)+.55*bp(nz(d),500+90*i,3200)*env(d,.006,32)+.3*hp(nz(d),3500)*env(d,.012,40)*(R.random(int(SR*d))>.6),.6)
save('dig',room(mix(*[(o,.8*bp(nz(.4),180,2200)*env(.4,.05,9)+.5*thud(60,.4,12)) for o in (0,.45,.8,1.3)]),.4,9,.3),.7)
x=t(1.); save('ash',(bp(nz(1.),1800,7000)*.5+modes([880,1320,1760],[.3,.25,.2],[4,5,6],1.))*np.sin(np.pi*x)**2,.35)
# ------------------------------------------------------------------ the Bellwarden
def boss():
    bpm=92; q=60/bpm; bars=24; L=bars*4*q; N=int(SR*L); Lh=np.zeros(N+SR*4); Rh=np.zeros(N+SR*4)
    def add(o,x,g=1.,pan=0.): i=int(o*SR)%N; Lh[i:i+len(x)]+=x*g*np.sqrt(.5*(1-pan)); Rh[i:i+len(x)]+=x*g*np.sqrt(.5*(1+pan))
    drum=room(thud(46,.9,5.5,.5)+.3*bp(nz(.9),150,900)*env(.9,.002,10),1.1,4,.4); drum/=np.abs(drum).max(); tom=room(thud(84,.5,9,.5),.7,6,.4); tom/=np.abs(tom).max(); tick=bp(nz(.09),2500,8000)*env(.09,.002,40); tick/=np.abs(tick).max(); bl=bell(73.4,5.,.8,.4); bl/=np.abs(bl).max()
    def strings(f,d,a=.05,br=1300,tr=0.):
        x=t(d); y=np.zeros(len(x))
        for det in (-.006,-.0025,.0,.003,.0065): ph=(f*(1+det)*(1+.0025*np.sin(2*np.pi*5.1*x+det*900)))*x+R.random(); y+=2*(ph%1)-1
        y=lp(y,br)+.12*bp(nz(d),1500,5000); e=np.minimum(x/a,1)*np.minimum((d-x)/.12,1); return y*e*(1-tr*(.5+.5*np.sin(2*np.pi*(4/q)*x)))/5
    n=lambda s: 73.42*2**(s/12)     # D minor with a flat second: D Eb F G A Bb
    prog=[0,0,-4,1, 0,0,-2,-5]; ost=[0,12,1,12,0,12,3,1]
    for b in range(bars):
        o=b*4*q; r=prog[b%8]; inten=[.55,.55,.8,.8,1,1][b//4]
        for k,g in ((0,1),(1.5,.6),(2,.9),(3.25,.5),(3.5,.7)):
            if b>=4 or k in(0,2): add(o+k*q,drum,.75*g)
        if b>=8:
            for k in (1,2.75,3,3.75): add(o+k*q,tom,.35,(-1)**int(k*4)*.4)
        if b>=4:
            for k in range(8): add(o+k*q/2,tick,.05+.05*(k%2==0),.5)
        add(o,strings(n(r-12),4*q+.1,.08,420+300*inten),.62*inten); add(o,strings(n(r),4*q+.1,.2,700+500*inten),.30*inten,-.4); add(o,strings(n(r+7),4*q+.1,.25,900),.20*inten,.4)
        if b>=4:
            for k in range(8): add(o+k*q/2,strings(n(ost[k]+(r if ost[k]!=12 else r)),q*.46,.008,1500+900*inten),.40*inten,.15)
        if b>=12:
            mel=[(0,12,1.5),(1.5,13,.5),(2,15,1),(3,13,1)] if b%2==0 else [(0,12,2),(2,8,1),(3,7,1)]
            for k,s,dd in mel: add(o+k*q,strings(n(r*0+s+(12 if b>=20 else 0)),dd*q+.15,.06,2300),.34*inten,-.2)
        if b%4==0: add(o,bl,.55,.1)
    for c in (Lh,Rh): c[:SR*4]+=c[N:N+SR*4]
    y=np.stack([Lh[:N],Rh[:N]],1); ir=nz(2.)*np.exp(-t(2.)*3.2); ir=lp(ir,3800)
    w=np.stack([fftconvolve(np.concatenate([y[-SR*2:,i],y[:,i]]),np.roll(ir,i*37))[SR*2:SR*2+N] for i in (0,1)],1); y=y/np.abs(y).max()+.22*w/np.abs(w).max(); y=np.tanh(1.5*y/np.abs(y).max())*.82
    f=wave.open('/tmp/warden.wav','wb'); f.setnchannels(2); f.setsampwidth(2); f.setframerate(SR); f.writeframes((y*32767).astype('<i2').tobytes()); f.close()
    subprocess.run(['ffmpeg','-y','-loglevel','error','-i','/tmp/warden.wav','-c:a','libvorbis','-q:a','5',ROOT+'/assets/music/warden.ogg'],check=True); print('music',round(L,1),'s')
boss(); print(len(os.listdir(ROOT+'/assets/sfx')),'sounds')
