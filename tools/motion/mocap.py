"""Turns motion capture (BVH) into the pose numbers scripts/person.gd understands.

Data: CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu), free for all uses, BVH conversion by B. Hahne.
The database was created with funding from NSF EIA-0196217."""
import numpy as np, glob, os, re
from scipy.ndimage import gaussian_filter1d as gf
KEYS='px py pz pp pw pr sp sw sr hp hw hr rx ry rz bx by bz lx ly lz er el lfx lfy lfz lfp lfw rfx rfy rfz rfp rfw gr gl jaw lbx lby lbz two tk ty tz qrx qry qrz qlx qly qlz'.split()
I={k:i for i,k in enumerate(KEYS)}; ARM=.53; LEG=.865     # hero's shoulder-wrist and hip-ankle lengths, in metres at size 1
def rot(ax,a):
    c,s=np.cos(a),np.sin(a); R=np.zeros(a.shape+(3,3)); i,j=[(1,2),(2,0),(0,1)][ax]; R[...,ax,ax]=1; R[...,i,i]=c; R[...,j,j]=c; R[...,i,j]=-s; R[...,j,i]=s; return R
class Clip:
    def __init__(s,path,step=2):
        L=open(path,errors='replace').read().split('MOTION'); s.n=[]; s.par={}; s.off={}; st=[]; cur=None; ch=[]
        for l in L[0].splitlines():
            w=l.split()
            if not w: continue
            if w[0] in('ROOT','JOINT'): cur=w[1]; s.n.append(cur); s.par[cur]=st[-1] if st else None
            elif w[0]=='End': cur='end'+st[-1]; s.par[cur]=st[-1]
            elif w[0]=='{': st.append(cur)
            elif w[0]=='}': st.pop()
            elif w[0]=='OFFSET': s.off[cur]=np.array(list(map(float,w[1:4])))
            elif w[0]=='CHANNELS': ch+=[(cur,c) for c in w[2:]]
        b=L[1].split('\n'); D=np.array([list(map(float,x.split())) for x in b if x and (x[0] in'-0123456789' or x[0]==' ') and len(x.split())==len(ch)]); D=D[1::step]; s.dt=step/120.
        g={}; p={}; T={}
        for j in s.n+[k for k in s.off if k.startswith('end')]:
            q=s.par[j]
            if q is None: ix=[i for i,c in enumerate(ch) if c[0]==j]; pos=D[:,ix[:3]]; T[j]=np.zeros(3); ax=ix[3:]
            else: pos=p[q]+(g[q]@s.off[j]); T[j]=T[q]+s.off[j]; ax=[i for i,c in enumerate(ch) if c[0]==j]
            p[j]=pos
            if ax:
                R=np.broadcast_to(np.eye(3),(len(D),3,3))
                for i in ax: R=R@rot('XYZ'.index(ch[i][1][0]),np.radians(D[:,i]))
                g[j]=(g[q]@R) if q else R
        leg=np.linalg.norm(s.off['LeftLeg'])+np.linalg.norm(s.off['LeftFoot']); s.k=LEG/leg; s.p={j:v*s.k for j,v in p.items()}; s.g=g; s.T={j:v*s.k for j,v in T.items()}; s.N=len(D)
        h=np.concatenate([s.p['LeftToeBase'][:,1],s.p['RightToeBase'][:,1]]); s.floor=np.percentile(h,4)
        for j in s.p: s.p[j]=s.p[j]-[0,s.floor-.028,0]           # soles on the ground
    def heading(s,sm=30):
        x=s.p['LeftUpLeg']-s.p['RightUpLeg']; x2=s.p['LeftArm']-s.p['RightArm']; x=x/np.linalg.norm(x,axis=1,keepdims=True)+x2/np.linalg.norm(x2,axis=1,keepdims=True); return gf(np.unwrap(np.arctan2(-x[:,2],x[:,0])),sm)     # model yaw about +y; 0 faces +z
    def vel(s,sm=12): return gf(np.gradient(gf(s.p['Hips'][:,[0,2]],sm,axis=0),s.dt,axis=0),sm,axis=0)
    def contacts(s,vm=None):
        o=[]
        for q in('Left','Right'):
            t=s.p[q+'ToeBase']; a=s.p[q+'Foot']; v=np.linalg.norm(np.gradient(t,s.dt,axis=0),axis=1); va=np.linalg.norm(np.gradient(a,s.dt,axis=0),axis=1); o.append((np.minimum(gf(v,1),gf(va,1))<(vm or getattr(s,"vm",.55)))&(t[:,1]<.085))
        return o
    def pose(s,yaw,org):
        """pose rows for heading `yaw` (radians, per frame) and ground origin `org` (N,2)"""
        N=s.N; O=np.zeros((N,len(KEYS))); H=rot(1,np.broadcast_to(yaw,(N,)).astype(float)); Hi=H.transpose(0,2,1); up=np.zeros((N,3)); up[:,0]=org[:,0]; up[:,2]=org[:,1]
        loc=lambda v:(Hi@v[...,None])[...,0]; own=lambda v:v*[-1,1,1]
        def dec(R):     # R = Ry(-w) Rx(p) Rz(r)
            p=np.arcsin(np.clip(-R[:,1,2],-1,1)); w=-np.arctan2(R[:,0,2],R[:,2,2]); r=np.arctan2(R[:,1,0],R[:,1,1]); return p,w,r
        hip=loc(s.p['Hips']-up); O[:,0:3]=own(hip-[0,0,0]); hipy=s.T['Hips'][1]-min(s.T['LeftFoot'][1],s.T['RightFoot'][1]); ank=.085; O[:,1]-=hipy+ank
        A=Hi@s.g['Hips']; O[:,3],O[:,4],O[:,5]=dec(A); C=s.g['Hips'].transpose(0,2,1)@s.g['Spine1']; O[:,6],O[:,7],O[:,8]=dec(C); E=s.g['Spine1'].transpose(0,2,1)@s.g['Head']; O[:,9],O[:,10],O[:,11]=dec(E)
        Y=rot(1,O[:,4]+O[:,7])     # undo hips' and chest's yaw (own yaw is negative model yaw)
        for q,c,e in(('Right','rx','qrx'),('Left','lx','qlx')):
            sh,el,wr=(s.p[q+j] for j in('Arm','ForeArm','Hand')); al=np.linalg.norm(s.T[q+'ForeArm']-s.T[q+'Arm'])+np.linalg.norm(s.T[q+'Hand']-s.T[q+'ForeArm']); f=lambda v:own((Y@loc(v)[...,None])[...,0])
            O[:,I[c]:I[c]+3]=f(wr-sh)*ARM/al; ac=(wr-sh)/np.linalg.norm(wr-sh,axis=1,keepdims=True); pe=(el-sh)-ac*((el-sh)*ac).sum(1,keepdims=True); O[:,I[e]:I[e]+3]=f(pe/(np.linalg.norm(pe,axis=1,keepdims=True)+1e-6))
        for q,c in(('Left','lfx'),('Right','rfx')):
            a=loc(s.p[q+'Foot']-up); d=loc(s.p[q+'ToeBase']-s.p[q+'Foot']); d0=s.T[q+'ToeBase']-s.T[q+'Foot']; pitch=-np.arctan2(d[:,1],np.hypot(d[:,0],d[:,2]))+np.arctan2(d0[1],np.hypot(d0[0],d0[2])); yw=-np.arctan2(d[:,0],d[:,2])+np.arctan2(d0[0],d0[2])
            r=own(a)-np.array([-1 if q=='Left' else 1,0,0])*.090; r[:,1]=a[:,1]-ank; sp=np.sin(pitch); r[:,1]-=np.maximum(sp,0)*.075+np.maximum(-sp,0)*.02; r[:,2]+=sp*.02; j=I[c]; O[:,j:j+3]=r; O[:,j+3]=pitch; O[:,j+4]=yw
        return O
def find(root,c): return glob.glob(f'{root}/**/{c}.bvh',recursive=True)[0]
def cycles(c,back=False):
    """[(start,end,speed,curvature)] between left foot strikes"""
    Lc,_=c.contacts(); v=c.vel(); sp=np.linalg.norm(v,axis=1); L=Lc.astype(int); st=[i for i in range(1,c.N) if L[i] and not L[i-1] and L[i:i+6].all()]; st=[a for k,a in enumerate(st) if k==0 or a-st[k-1]>20]; o=[]
    for a,b in zip(st[:-1],st[1:]):
        if not .45<(b-a)*c.dt<2.2: continue
        w=np.unwrap(np.arctan2(v[a:b,0],v[a:b,1])); o.append((a,b,sp[a:b].mean(),np.ptp(w),sp[a:b].std()/max(sp[a:b].mean(),.1)))
    return o
def loop(c,a,b,M=64,face='travel'):
    """one stride, straightened onto a treadmill and closed into a loop"""
    T=(b-a)*c.dt; h=c.p['Hips'][:,[0,2]]; d=(h[b]-h[a]); V=np.linalg.norm(d)/T; yaw=np.arctan2(d[0],d[1]) if face=='travel' else c.heading(40)[a:b].mean()+(np.pi*0); t=(np.arange(c.N)-a)/(b-a); mid=np.array([h[a:b][:,k].mean() for k in(0,1)]); org=mid+d*(t-.5+.5/(b-a))[:,None]; O=c.pose(yaw,org)
    if face!='travel': pass
    w=max(4,int((b-a)*.12)); P=O.copy()
    e=O[b]-O[a]; u=np.arange(a,b)-a; fade=u/(b-a); P[a:b]=O[a:b]-e*(fade-.5)[:,None]*1.0; S=np.concatenate([P[a:b],P[a:a+1]]); x=np.linspace(0,b-a,M,endpoint=False); R=np.stack([np.interp(x,np.arange(b-a+1),S[:,k]) for k in range(S.shape[1])],1)
    ct=np.stack([np.interp(x,np.arange(b-a),q[a:b].astype(float))>.5 for q in c.contacts()],1); vv=np.array([np.sin(yaw),np.cos(yaw)]); return R,ct,T,float(d@vv/T),np.abs(e[:36]).max()
if __name__=='__main__':
    import sys
    for n in sys.argv[2:]:
        c=Clip(find(sys.argv[1],n)); cs=cycles(c); print(n,f'{c.N*c.dt:.1f}s k={c.k:.3f}',' '.join(f'[{a}-{b} T{(b-a)*c.dt:.2f} v{v:.2f} turn{w:.2f} var{q:.2f} err{loop(c,a,b)[4]:.2f}]' for a,b,v,w,q in cs[:7]))
def blade(c,O,yaw,tilt=.45):
    """where a weapon in the right fist points, from the hand's own rotation"""
    H=rot(1,np.broadcast_to(yaw,(c.N,)).astype(float)).transpose(0,2,1); Y=rot(1,O[:,4]+O[:,7]); v=np.array([-tilt,0,np.sqrt(1-tilt**2)]); O[:,I['bx']:I['bx']+3]=(Y@(H@(c.g['RightHand']@v)[...,None]))[...,0]*[-1,1,1]
