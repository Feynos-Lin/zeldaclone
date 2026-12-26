"""Tiling cloth / leather / steel / mail / rope detail maps (used until photo scans can be dropped in)."""
import numpy as np, cv2, os
S=1024; rng=np.random.default_rng(3)
def noise(beta,lo,hi,sx=1.,sy=1.,seed=0):
    r=np.random.default_rng(seed); fy=np.fft.fftfreq(S)[:,None]*S*sy; fx=np.fft.rfftfreq(S)[None]*S*sx; f=np.hypot(fx,fy); f[0,0]=1
    a=np.where((f>=lo)&(f<=hi),f**-beta,0); v=np.fft.irfft2(a*np.exp(2j*np.pi*r.random(a.shape)),s=(S,S)); return (v-v.mean())/v.std()
def nmap(h,k):
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*.5*k; gy=(np.roll(h,-1,0)-np.roll(h,1,0))*.5*k; z=1/np.sqrt(gx*gx+gy*gy+1); return np.stack([-gx*z,gy*z,z],-1)*.5+.5
def out(n,shade,h,k,rough,metal=0.):
    """shade: greyscale albedo multiplier around 1 (tinted per garment)"""
    np.savez_compressed(f'tex/{n}.npz',shade=shade.astype(np.float32),rough=np.clip(rough,0,1).astype(np.float32),nrm=nmap(h,k).astype(np.float32),metal=metal)
y,x=np.mgrid[0:S,0:S]/S
def weave(n,name,k,irregular,fuzz):
    u=x*n+noise(1.5,2,40,seed=1)*.05; v=y*n+noise(1.5,2,40,seed=2)*.05
    wx=1+.35*irregular*noise(1.0,4,200,1,.03,seed=3); wy=1+.35*irregular*noise(1.0,4,200,.03,1,seed=4)
    chk=(np.floor(u)+np.floor(v))%2; warp=np.abs(np.sin(np.pi*u))**.6*wx; weft=np.abs(np.sin(np.pi*v))**.6*wy
    h=np.where(chk>0,warp*(.55+.45*np.abs(np.sin(np.pi*v))),weft*(.55+.45*np.abs(np.sin(np.pi*u))))
    f=noise(.5,80,500,seed=5); wear=noise(1.7,1,14,seed=6)
    out(name,np.clip((.62+.5*h)*(1+.07*f*fuzz+.10*wear)*(1+.10*np.where(chk>0,wx-1,wy-1)),.2,1.5),h+f*.08*fuzz,k,.86+.05*f)
os.makedirs('tex',exist_ok=True)
weave(128,'linen',4.,1.,1.); weave(72,'wool',5.,1.2,2.2)
g=noise(1.0,30,300,seed=11); b=noise(1.6,2,20,seed=12); cr=np.abs(noise(1.3,10,120,seed=13)); c=np.clip(1-cr/.10,0,1)
out('leather',np.clip(1+.10*g+.20*b-.35*c,.3,1.6),g*.5+b-c*1.6,1.6,.55+.10*b+.08*g+.15*c)
sc=np.zeros((S,S),np.float32)
for _ in range(900):
    p=rng.integers(0,S,2); a=rng.normal(.4,.5); l=rng.uniform(10,150); cv2.line(sc,(int(p[0]),int(p[1])),(int(p[0]+l*np.cos(a)),int(p[1]+l*np.sin(a))),float(rng.uniform(.1,.55)),1,cv2.LINE_AA)
b=noise(1.5,2,60,seed=22); d=noise(1.8,3,14,seed=21)
out('steel',np.clip(1+.05*b-.18*sc-.22*np.clip(b-1.0,0,1),.2,1.3),d*1.6-sc*.4,1.2,.43+.08*b+.10*d*.6+.10*sc+.25*np.clip(b-1.,0,1),1.)
n=44; r=np.zeros((S,S)); 
for j in range(2):
    U=(x*n+(j*.5))%1-.5; V=(y*n*1.0+(j*.5))%1-.5; q=np.hypot(U,V); r=np.maximum(r,np.clip(1-np.abs(q-.42)/.14,0,1)**.5)
out('mail',.12+.95*r,r*3,1.6,np.where(r>.1,.42,.9),1.)
np.random.seed(0); f=noise(.8,20,500,1,.12,seed=31); out('fibre',np.clip(1+.2*f,.4,1.6),f*.8,1.5,.88+.03*f)
g=noise(1.1,3,220,6,.25,seed=41); b=noise(1.4,2,30,5,.4,seed=42); p=np.abs(((x*5)%1)-.5)*2; gap=np.clip((p-.985)/.012,0,1); out('wood',np.clip(1+.16*g+.14*b-.75*gap,.15,1.6),g*.6+b*.5-gap*6,1.5,.62+.08*g+.2*gap)
st=dict(np.load('tex/steel.npz')); b=noise(1.4,2,200,seed=61); f=noise(.9,30,480,seed=62); m=np.clip((b+.35*f+.35)/.7,0,1); m=m*m*(3-2*m)
ox=np.stack([.30+.10*f,.155+.055*f,.085+.03*f],-1)*(1+.22*b[...,None]); col=np.clip(np.stack([st['shade']*.33]*3,-1)*(1-m[...,None])+np.clip(ox,.02,1)*m[...,None]*.62,0,1); h=m*1.6+f*m*.9
np.savez_compressed('tex/rust.npz',shade=np.ones((S,S),np.float32),col=col.astype(np.float32),rough=np.clip(st['rough']*(1-m)+.88*m,0,1).astype(np.float32),nrm=nmap(h,1.3).astype(np.float32),metal=(1-m*.92).astype(np.float32))
print('ok')
