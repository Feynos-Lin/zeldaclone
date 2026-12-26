"""Pose helpers + Blender utilities shared by the garment and head builders. Space: glTF/MakeHuman (x left, y up, z front), metres."""
import numpy as np, human
from scipy.spatial import cKDTree
def rot(a,b):
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); v=np.cross(a,b); c=a@b; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
def axr(ax,t):
    ax=ax/np.linalg.norm(ax); K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]); return np.eye(3)+np.sin(t)*K+(1-np.cos(t))*K@K
def relaxed(h, grip=None):
    """Arms down at the sides, feet under the hips, fingers softly curled. grip='R'/'L': that forearm raised, fist closed."""
    B={b[0]:b for b in h['bones']}; dirn=lambda a,b: B[b][3]-B[a][2]
    G={}  # global rotation each bone should have (delta from bind)
    for s,sx in (('.L',1),('.R',-1)):
        up=rot(dirn('upperarm01'+s,'upperarm02'+s),np.array([sx*.20,-1,-.02])); 
        lo=rot(dirn('lowerarm01'+s,'lowerarm02'+s),np.array([sx*.09,-1,.20]))
        if grip==s[1]: up=rot(dirn('upperarm01'+s,'upperarm02'+s),np.array([sx*.42,-1,.12])); lo=rot(dirn('lowerarm01'+s,'lowerarm02'+s),np.array([sx*.30,.10,1.]))
        G['clavicle'+s]=axr(np.array([0,0,1.]),-sx*.10); G['shoulder01'+s]=axr(np.array([0,0,1.]),-sx*.20)
        G['upperarm01'+s]=up; G['upperarm02'+s]=up; G['lowerarm01'+s]=lo; G['lowerarm02'+s]=lo
        tw=axr(np.array([0,1.,0]),sx*(.55)) if grip!=s[1] else np.eye(3); G['wrist'+s]=tw@lo
        th=rot(dirn('upperleg01'+s,'upperleg02'+s),np.array([sx*.055,-1,.01])); sh=rot(dirn('lowerleg01'+s,'lowerleg02'+s),np.array([sx*.03,-1,-.03]))
        G['upperleg01'+s]=th; G['upperleg02'+s]=th; G['lowerleg01'+s]=sh; G['lowerleg02'+s]=sh; G['foot'+s]=axr(np.array([0,1.,0]),sx*.12)
    M={}; pos={}
    def solve(n):
        if n in M: return M[n]
        _,p,hd,tl=B[n]
        if p is None: R=np.eye(3); q=hd
        else:
            Rp,qp=solve(p); q=qp+Rp@(hd-B[p][2]); R=G.get(n,Rp)
            if n.startswith('finger') and n not in G:
                s=n[-2:]; f=int(n[6]); seg=int(n[8]); g=(grip==s[1]); wr=Rp
                across=B['finger2-1'+s][2]-B['finger5-1'+s][2]; 
                a=(1.25 if g else .20+.06*(f-2)) if f>1 else (.55 if g else .10)
                ax=across if f>1 else (B['finger2-1'+s][2]-B['wrist'+s][2]); sg=-1 if s==".L" else 1
                R=Rp@axr(ax,sg*CURL*a)
        M[n]=(R,q); return M[n]
    for n in B: solve(n)
    v=h['v']; out=np.zeros_like(v); W=np.zeros(len(v))
    for n,wl in h['weights'].items():
        a=np.array(wl); i=a[:,0].astype(int); w=a[:,1][:,None]; R,q=M[n]; np.add.at(out,i,w*((v[i]-B[n][2])@R.T+q)); np.add.at(W,i,a[:,1])
    ok=W>1e-6; out[ok]/=W[ok][:,None]
    # helper geometry (tights, skirt, lashes, eyes) follows the nearest weighted body vertices
    if (~ok).any():
        t=cKDTree(v[ok]); d,j=t.query(v[~ok],k=4); w=1/(d+1e-4); w/=w.sum(1,keepdims=True); mv=(out[ok]-v[ok])[j]; out[~ok]=v[~ok]+(mv*w[...,None]).sum(1)
    dy=out[np.unique(h['F']['body'][...,0]),1].min(); out[:,1]-=dy; U=np.array([0,dy,0]); print('ground shift',round(float(dy),4))
    nb=[(n,p,M[n][1]-U,M[n][1]-U+M[n][0]@(B[n][3]-B[n][2])) for n,p,_,_ in h['bones']]
    r=dict(h); r['v']=out; r['bones']=nb; r['B']={b[0]:b for b in nb}; return r
CURL=1.0
