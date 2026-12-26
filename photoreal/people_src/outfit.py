import bpy, bmesh, sys, numpy as np, math, time
sys.path.insert(0,__import__('os').path.dirname(__import__('os').path.abspath(__file__))); import human, body
from scipy.spatial import cKDTree
from scipy import ndimage as ndi
B2=lambda p: np.stack([p[...,0],-p[...,2],p[...,1]],-1)       # model -> blender
M2=lambda p: np.stack([p[...,0],p[...,2],-p[...,1]],-1)
def fbm(p,f,seed=0):
    r=np.random.default_rng(seed); o=np.zeros(len(p))
    for i in range(5):
        for _ in range(5): d=r.normal(size=3); d/=np.linalg.norm(d); o+=np.sin(p@d*f*2**i*2*np.pi+r.uniform(0,6.3))*.5**i
    return o/4.5
class Mesh:                                   # polygon mesh in model space
    def __init__(s,v,f): s.v=np.asarray(v,float); s.f=[list(map(int,a)) for a in f]
    def compact(s):
        u=np.unique(np.concatenate([np.array(a) for a in s.f])); m=-np.ones(len(s.v),int); m[u]=np.arange(len(u)); s.v=s.v[u]; s.f=[[m[i] for i in a] for a in s.f]; return u
    def obj(s,name,smooth=True):
        me=bpy.data.meshes.new(name); me.from_pydata(B2(s.v).tolist(),[],s.f); me.update()
        if smooth: me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
        o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); return o
    def normals(s):
        n=np.zeros_like(s.v)
        for a in s.f:
            p=s.v[a]; k=np.cross(p[2]-p[0],(p[3] if len(a)>3 else p[2])-p[1]); 
            for i in a: n[i]+=k
        return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-12)
    def subdiv(s,l):
        o=s.obj('tmp'); m=o.modifiers.new('s','SUBSURF'); m.levels=l; m.boundary_smooth='ALL'; r=ev(o); bpy.data.objects.remove(o); s.v,s.f=r.v,r.f; return s
    def loops(s):
        e={}
        for a in s.f:
            for i in range(len(a)): e[(a[i],a[(i+1)%len(a)])]=1
        nx={a:b for a,b in e if (b,a) not in e}; L=[]; seen=set()
        for st in list(nx):
            if st in seen: continue
            l=[]; c=st
            while c in nx and c not in seen: seen.add(c); l.append(c); c=nx[c]
            L.append(l)
        return L
def ev(o):
    d=bpy.context.evaluated_depsgraph_get(); e=o.evaluated_get(d); me=e.to_mesh(); v=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',v); f=[list(p.vertices) for p in me.polygons]; e.to_mesh_clear(); return Mesh(M2(v.reshape(-1,3)),f)
class Person:
    def __init__(s,name,grip=None):
        s.n=name; s.h=h=body.relaxed(human.build(name),grip); s.V=h['v']; s.J=h['B']; s.H=h['c']['m']
        nb=len(s.V); s.bn=list(h['weights']); s.W=np.zeros((nb,len(s.bn)))
        for j,b in enumerate(s.bn): a=np.array(h['weights'][b]); s.W[a[:,0].astype(int),j]=a[:,1]
        s.W/=np.maximum(s.W.sum(1,keepdims=True),1e-6)
        g=lambda *k: s.W[:,[i for i,b in enumerate(s.bn) if any(b.startswith(q) for q in k)]].sum(1)
        s.R={'arm':g('upperarm','lowerarm','wrist','finger','metacarpal'),'fore':g('lowerarm','wrist','finger','metacarpal'),'hand':g('wrist','finger','metacarpal'),'leg':g('upperleg','lowerleg','foot','toe'),'shin':g('lowerleg','foot','toe'),'foot':g('foot','toe'),'neck':g('neck','head','jaw','special','temporalis','oris','levator','risorius','orbicularis','oculi','tongue','eye')}
        s.bodyi=np.unique(h['F']['body'][...,0]); s.bt=cKDTree(s.V[s.bodyi])
        s.t2=s.piece('helper-tights')
    def piece(s,g):
        m=Mesh(s.V,s.h['F'][g][...,0]); u=m.compact(); m.reg={k:v[u] for k,v in s.R.items()}; return m
    def reg(s,p,k=6):                          # region weights at arbitrary points
        d,j=s.bt.query(p,k=k); w=1/(d+1e-3)**2; w/=w.sum(1,keepdims=True); return {n:(v[s.bodyi][j]*w).sum(1) for n,v in s.R.items()}
    def regt(s,p,k=4):                         # same, from the suit itself (never picks up a hand resting on the hip)
        if not hasattr(s,'tt'): s.tt=cKDTree(s.t2.v)
        d,j=s.tt.query(p,k=k); w=1/(d+1e-3)**2; w/=w.sum(1,keepdims=True); return {n:(v[j]*w).sum(1) for n,v in s.t2.reg.items()}
    def slim(s,m):
        """pull the shoulder and upper-arm part of the suit in to the body, then smooth it"""
        b=s.piece('body'); n=b.normals(); t=cKDTree(b.v); ay=s.J['upperarm01.L'][2][1]; ex=s.J['lowerarm01.L'][2][1]; ax=s.J['upperarm01.L'][2][0]
        near=np.clip((np.abs(m.v[:,0])-ax*.55)/(ax*.3),0,1)*np.clip((m.v[:,1]-ex+.08)/.08,0,1); near=near*np.clip((m.r['arm']+.0)*4+(m.v[:,1]>ay-.10),0,1)
        E=np.concatenate([np.stack([a,a[1:]+a[:1]],1) for a in m.f]); from scipy.sparse import coo_matrix; W=coo_matrix((np.ones(len(E)),(E[:,0],E[:,1])),(len(m.v),)*2).tocsr(); W=(W+W.T); dg=np.asarray(W.sum(1)).ravel()+1e-9
        for it in range(4):
            d,j=t.query(m.v,k=5); w=1/(d+1e-3); w/=w.sum(1,keepdims=True); q=(b.v[j]*w[...,None]).sum(1); nn=(n[j]*w[...,None]).sum(1); nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-9; g=((m.v-q)*nn).sum(1); e=np.clip(g,.002,.005)-g; m.v=m.v+nn*(e*near)[:,None]
            for _ in range(8): p=(W@m.v)/dg[:,None]; m.v=m.v+(p-m.v)*(.5*near)[:,None]
    def fine(s,l=2):
        if not hasattr(s,'_f'): 
            m=Mesh(s.t2.v,s.t2.f).subdiv(l); m.r=s.regt(m.v); s.slim(m); m.nr=m.normals(); s._f=m
        return s._f
    def along(s,p,a,b):                        # 0..1 parameter along bone chain a.head -> b.head
        q=s.J[a][2]; d=s.J[b][2]-q; return ((p-q)@d)/(d@d)
    def cut(s,mask):                           # sub-mesh of the fine suit where all verts pass
        m=s.fine(); f=[a for a in m.f if all(mask[i] for i in a)]; k=Mesh(m.v,f); u=k.compact()
        # keep only the big connected pieces
        k.nr=m.nr[u]; k.r={n:v[u] for n,v in m.r.items()}; return k
    def weights(s,p,k=5):
        u=np.unique(s.h['F']['helper-tights'][...,0]); d,j=cKDTree(s.V[u]).query(p,k=k); w=1/(d+2e-3)**2; w/=w.sum(1,keepdims=True); return (s.W[u][j]*w[...,None]).sum(1)
def smooth_loop(m,l,it=30,keep=None):
    p=m.v[l]
    for _ in range(it): q=(np.roll(p,1,0)+np.roll(p,-1,0))/2; p=p*.5+q*.5
    m.v[l]=p
def hem(m,l,rings,drop,flare,centre,wave=0.,seed=0):
    """extend boundary loop l downwards as a flared skirt"""
    p=m.v[l].copy(); c=centre.copy(); d=p-c; d[:,1]=0; r=np.linalg.norm(d,axis=1,keepdims=True); d/=r; prev=l; base=p[:,1].mean(); ang=np.arctan2(d[:,2],d[:,0])
    for i in range(1,rings+1):
        t=i/rings; q=p.copy(); q[:,1]=p[:,1]*(1-t)+(base)*t-drop*t; q+=d*(flare*t**.85+wave*t*np.sin(ang*9+seed)[...]*0)[...,None] if False else d*(flare*t**.85)
        i0=len(m.v); m.v=np.concatenate([m.v,q]); cur=list(range(i0,i0+len(l)))
        for k in range(len(l)): a,b=k,(k+1)%len(l); m.f.append([prev[b],prev[a],cur[a],cur[b]])
        prev=cur
    return prev
def drape(per,m,pin,frames=26,shrink=-.03,extra=(),stiff=8,mass=.25,dist=.004,q=6,bend=.25):
    """cloth simulation over the body (and other garments)"""
    t=time.time(); sc=bpy.context.scene
    o=m.obj('cloth'); vg=o.vertex_groups.new(name='pin')
    for i in np.nonzero(pin>.01)[0]: vg.add([int(i)],float(pin[i]),'REPLACE')
    col=[]
    for k in [Mesh(per.fine().v,per.fine().f)]+list(extra):
        b=k.obj('col'); 
        b.modifiers.new('c','COLLISION'); b.collision.thickness_outer=dist*.8; b.collision.cloth_friction=5; col.append(b)
    c=o.modifiers.new('c','CLOTH'); s=c.settings; s.quality=q; s.mass=mass; s.tension_stiffness=s.compression_stiffness=stiff; s.shear_stiffness=stiff*.5; s.bending_stiffness=bend; s.tension_damping=s.compression_damping=8; s.air_damping=2.5; s.vertex_group_mass='pin'; s.pin_stiffness=1.
    s.shrink_min=shrink; c.collision_settings.distance_min=dist; c.collision_settings.collision_quality=3; c.point_cache.frame_start=1; c.point_cache.frame_end=frames
    sc.frame_start=1; sc.frame_end=frames
    for f in range(1,frames+1): sc.frame_set(f)
    r=ev(o); sc.frame_set(1)
    for x in [o]+col: bpy.data.objects.remove(x)
    print(f'  drape {len(m.v)} verts {time.time()-t:.0f}s move {np.abs(r.v-m.v).max():.3f}',flush=True); m.v=r.v; return m
def relax(m,it,w=.5):
    n=np.zeros((len(m.v),1)); E=np.array([(a[i],a[(i+1)%len(a)]) for a in m.f for i in range(len(a))])
    np.add.at(n,E[:,0],1); np.add.at(n,E[:,1],1)
    for _ in range(it):
        s=np.zeros_like(m.v); np.add.at(s,E[:,0],m.v[E[:,1]]); np.add.at(s,E[:,1],m.v[E[:,0]]); m.v=m.v*(1-w)+s/n*w
def relax_near(m,L,it=6):
    keep=m.v.copy(); b=np.concatenate(L); d,_=cKDTree(m.v[b]).query(m.v); relax(m,it); k=np.clip(1-d/.03,0,1)[:,None]; m.v=keep*(1-k)+m.v*k; m.v[b]=keep[b]
def pushout(per,m,d,extra=None):
    f=per.fine(); P=[f.v]; N=[f.nr]
    if extra is not None: P.append(extra.v); N.append(extra.normals())
    P=np.concatenate(P); N=np.concatenate(N); dd,j=cKDTree(P).query(m.v); s=((m.v-P[j])*N[j]).sum(1); k=(s<d)&(dd<.05); m.v[k]+=N[j][k]*(d-s[k])[:,None]
def pushsheet(m,e,d,it=3,far=.045):
    n=e.normals(); t=cKDTree(e.v)
    for _ in range(it):
        dd,j=t.query(m.v,k=4); w=1/(dd+1e-3); w/=w.sum(1,keepdims=True); q=(e.v[j]*w[...,None]).sum(1); nn=(n[j]*w[...,None]).sum(1); nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-9
        s=((m.v-q)*nn).sum(1); k=(s<d)&(dd[:,0]<far); m.v[k]+=nn[k]*(d-s[k])[:,None]
def tunic(per,hipy,waisty,sleeve,drop,flare,neckcut,vdepth,frames=26,sl_off=.015,extra=(),torso_off=.012,cinch=.004):
    f=per.fine(); v=f.v; r=f.r; nk=per.J['neck01'][2]; mask=np.ones(len(v),bool)
    arm=r['arm']>.5; t=np.zeros(len(v))
    for s in '.L','.R':
        side=(v[:,0]>0)==(s=='.L'); a=np.clip(per.along(v,'upperarm01'+s,'lowerarm01'+s),0,1)+np.clip(per.along(v,'lowerarm01'+s,'wrist'+s),0,1); t=np.where(side,a,t)
    mask&=~(arm&(t>sleeve)); mask&=~((v[:,1]<hipy)&~arm)
    nd=np.hypot(v[:,0]-nk[0],(v[:,2]-nk[2]-.01)*1.0); mask&=~((r['arm']<.2)&(v[:,1]>nk[1]-.05)&(nd<neckcut+(nk[1]+.02-v[:,1])*.25)); front=v[:,2]>nk[2]
    mask&=~(front&(v[:,1]>nk[1]-vdepth)&(np.abs(v[:,0])<.045*np.clip((v[:,1]-(nk[1]-vdepth))/vdepth,0,1)**.8))
    m=per.cut(mask); arm=m.r['arm']>.5
    # largest component only
    par=np.arange(len(m.v))
    def find(a):
        while par[a]!=a: par[a]=par[par[a]]; a=par[a]
        return a
    for a in m.f:
        for i in a[1:]: par[find(i)]=find(a[0])
    root=np.array([find(i) for i in range(len(m.v))]); big=np.bincount(root).argmax(); m.f=[a for a in m.f if root[a[0]]==big]; k=np.nonzero(root==big)[0]; nr=m.nr[k]; rg={q:z[k] for q,z in m.r.items()}; m.compact()
    arm=rg['arm']; y=m.v[:,1]; belt=np.exp(-((y-waisty)/.018)**2)*(arm<.3) if waisty else np.zeros(len(y))
    blouse=np.exp(-((y-waisty-.06)/.045)**2)*.014 if waisty else 0
    off=torso_off*(1-arm)+sl_off*arm+blouse*(1-arm); off=off*(1-belt)+cinch*belt; m.v=m.v+nr*off[:,None]
    L=sorted(m.loops(),key=len,reverse=True); L=[l for l in L if len(l)>12]
    for l in L: smooth_loop(m,l,60 if abs(m.v[l][:,0].mean())>.05 else 26)
    relax_near(m,L)
    low=min(L,key=lambda l:m.v[l][:,1].mean() if abs(m.v[l][:,0].mean())<.05 else 9); c=m.v[low].mean(0); n0=len(m.v)
    end=hem(m,low,max(4,int(drop/.011)),drop,flare,c) if drop else low
    pin=np.zeros(len(m.v)); top=[l for l in L if m.v[l][:,1].mean()>nk[1]-.1 and abs(m.v[l][:,0].mean())<.05]
    for l in top: pin[l]=1
    sh=np.clip((m.v[:,1]-(nk[1]-.045))/.03,0,1)*(np.abs(m.v[:,0])<per.J['upperarm01.L'][2][0]*.8); pin=np.maximum(pin,sh); 
    if waisty: pin[:n0]=np.maximum(pin[:n0],np.clip(belt*1.5-.35,0,1))
    m=drape(per,m,pin,frames,extra=extra); relax(m,1,.4)
    a=per.J['upperarm01.L'][2]; e=per.J['lowerarm01.L'][2]; pit=np.array([a[0]*.92,(a[1]*.55+e[1]*.45),a[2]]); q=(m.v*[1,1,1]).copy(); q[:,0]=np.abs(q[:,0]); g=np.exp(-(((q-pit)/[.045,.10,.075])**2).sum(1)); g=np.where(g>.15,np.clip(g*1.6,0,1),0)[:,None]
    for _ in range(18): k0=m.v.copy(); relax(m,1,.6); m.v=k0*(1-g)+m.v*g
    pushout(per,m,.003)
    for e in extra: pushsheet(m,e,.004)
    m.torso=np.r_[arm<.35,np.ones(len(m.v)-n0,bool)]; m.end=end; m.L=L; m.n0=n0; return m
def trousers(per,topy,boott,loose,frames=24,shrink=-.05):
    f=per.fine(); v=f.v; mask=(v[:,1]<topy)&(f.r['arm']<.3); t=np.zeros(len(v))
    for s in '.L','.R':
        side=(v[:,0]>0)==(s=='.L'); t=np.where(side,np.clip(per.along(v,'upperleg01'+s,'lowerleg01'+s),0,1)+np.clip(per.along(v,'lowerleg01'+s,'foot'+s),0,1.2),t)
    mask&=t<boott; m=per.cut(mask); d,j=cKDTree(v).query(m.v); t=t[j]
    k=np.clip((t-.05)/.4,0,1)*np.clip((boott-t)/.16,0,1)**.7; m.v=m.v+m.nr*(.005+loose*k)[:,None]; pin=np.maximum(np.clip((m.v[:,1]-topy+.03)/.02,0,1),np.clip((t-boott+.07)/.05,0,1))
    m=drape(per,m,pin,frames,shrink=shrink); relax(m,1,.4); pushout(per,m,.003); return m
def boots(per,top,cuff=.0,off=.007):
    f=per.fine(); v=f.v; t=np.zeros(len(v))
    for s in '.L','.R':
        side=(v[:,0]>0)==(s=='.L'); t=np.where(side,per.along(v,'lowerleg01'+s,'foot'+s),t)
    m=per.cut((t>top)&(f.r['leg']>.5)&(v[:,1]<per.H*.3)); d,j=cKDTree(v).query(m.v); t=t[j]; y=m.v[:,1]
    ank=np.exp(-((t-.96)/.13)**2); wr=ank*(fbm(m.v*[.6,3.2,.6],9,3)*.006+.004); up=np.clip((top+.45-t)/.45,0,1); m.v+=m.nr*(off+wr+.013*up)[:,None]
    m.v[:,1]=np.maximum(m.v[:,1],.016); out=[m]
    # sole: outline of the lowest part, extruded
    so=[]
    for sx in (1,-1):
        p=m.v[(m.v[:,1]<.04)&(m.v[:,0]*sx>0)]; c=p.mean(0); a=np.arctan2(p[:,2]-c[2],p[:,0]-c[0]); r=np.hypot(p[:,0]-c[0],p[:,2]-c[2]); A=np.linspace(-np.pi,np.pi,72,endpoint=False); R=np.array([r[np.abs((a-q+np.pi)%(2*np.pi)-np.pi)<.12].max() for q in A]); R=ndi.gaussian_filter1d(R,1.5,mode='wrap')+.005
        V=[];F=[]; ys=[(.0,-.003),(.003,.0),(.016,.0),(.019,-.003)]
        for yy,dr in ys: V+= [[c[0]+np.cos(q)*(w+dr),yy,c[2]+np.sin(q)*(w+dr)] for q,w in zip(A,R)]
        n=72
        for k in range(3): F+=[[k*n+(i+1)%n,k*n+i,(k+1)*n+i,(k+1)*n+(i+1)%n] for i in range(n)]
        F.append(list(range(n))); F.append([3*n+i for i in range(n)][::-1]); so.append(Mesh(V,F))
    return m,join(so)
def join(ms):
    v=[];f=[];o=0
    for m in ms: v.append(m.v); f+=[[i+o for i in a] for a in m.f]; o+=len(m.v)
    return Mesh(np.concatenate(v),f)
def thick(m,t,rim=True):
    """give an open sheet thickness with a rounded edge"""
    o=m.obj('t'); s=o.modifiers.new('s','SOLIDIFY'); s.thickness=t; s.offset=-1; s.use_rim=True; r=ev(o); bpy.data.objects.remove(o); return r
def tube(path,rad,sides=8,closed=False):
    p=np.asarray(path,float); n=len(p); T=np.roll(p,-1,0)-np.roll(p,1,0) if closed else np.gradient(p,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-9; rad=np.broadcast_to(rad,(n,)); N=np.cross(T[0],[0.1,.9,.2]); N/=np.linalg.norm(N); V=[];F=[]
    for i in range(n):
        N=N-T[i]*(N@T[i]); N/=np.linalg.norm(N); b=np.cross(T[i],N); a=np.linspace(0,2*np.pi,sides,endpoint=False); V.append(p[i]+rad[i]*(np.cos(a)[:,None]*N+np.sin(a)[:,None]*b))
    for i in range(n if closed else n-1):
        for k in range(sides): a=i*sides+k;b=i*sides+(k+1)%sides; c=((i+1)%n)*sides; F.append([a,b,c+(k+1)%sides,c+k])
    return Mesh(np.concatenate(V),F)
def rope(path,r,closed=False,pitch=.026):
    """three-strand laid rope along a path"""
    p=np.asarray(path,float)
    if closed: p=np.concatenate([p,p[:1]])
    s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]; n=max(8,int(s[-1]/.0022)); q=np.stack([np.interp(np.linspace(0,s[-1],n),s,p[:,k]) for k in range(3)],1); T=np.gradient(q,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); up=np.array([.05,1,.02]) if abs(T[0][1])<.8 else np.array([1,.05,.1]); A=np.cross(T,up); A/=np.linalg.norm(A,axis=1,keepdims=True); C=np.cross(T,A); ph=np.linspace(0,s[-1],n)/pitch*2*np.pi
    return join([tube(q+(np.cos(ph+k*2.094)[:,None]*A+np.sin(ph+k*2.094)[:,None]*C)*r*.55,r*.56,6) for k in range(3)])
def belt_path(m,y,out=.004,n=160,rmax=.4):
    k=(np.abs(m.v[:,1]-y)<.016)&(m.torso if hasattr(m,'torso') else True); p=m.v[k]; p=p[np.abs(p[:,0])<rmax]; c=np.array([0,y,np.median(p[:,2])]); a=np.arctan2(p[:,2]-c[2],p[:,0]); r=np.hypot(p[:,0],p[:,2]-c[2]); A=np.linspace(-np.pi,np.pi,n,endpoint=False); R=np.array([np.percentile(r[np.abs((a-q+np.pi)%(2*np.pi)-np.pi)<.09],85) for q in A]); R=ndi.gaussian_filter1d(R,3,mode='wrap')+out
    return np.stack([np.cos(A)*R,y+.006*np.sin(A*2+1),c[2]+np.sin(A)*R],1)
def rope_belt(m,y,r=.0062,side=.03,tails=(.17,.21),turns=1,rmax=.4):
    p=belt_path(m,y,r*.8,rmax=rmax); ms=[rope(p,r,True)]
    if turns>1: ms.append(rope(p+[0,-r*2.0,0]+np.array([0,.003,0])*np.sin(np.linspace(0,9,len(p)))[:,None],r,True))
    i=np.argmin(np.abs(p[:,0]-side)+(p[:,2]<p[:,2].mean())*9); k=p[i]+[0,-r*.4,r*1.6]
    a=np.linspace(0,2*np.pi,40); ms.append(rope(k+np.stack([np.cos(a)*r*2.1,np.sin(a)*r*1.5+np.cos(a)*r*.4,np.sin(2*a)*r*.9+r*.5],1),r)); ms.append(rope(k+np.stack([np.sin(a)*r*1.0,np.cos(a)*r*2.2,np.cos(2*a)*r*.8+r*.6],1),r))
    f=cKDTree(m.v)
    for j,L in enumerate(tails):
        s=np.linspace(0,1,30); q=np.stack([k[0]+(j-.45)*.035*s+.004*np.sin(s*7+j),k[1]-L*s,np.full(30,k[2])],1)
        for u in range(30):                       # hang against the cloth
            near=m.v[(m.torso if hasattr(m,'torso') else True)&(np.abs(m.v[:,0]-q[u,0])<.012)&(np.abs(m.v[:,1]-q[u,1])<.012)&(m.v[:,2]>0)]
            q[u,2]=(near[:,2].max()+r*1.1) if len(near) else q[max(u-1,0),2]
        q[:,2]=ndi.maximum_filter1d(q[:,2],5); q[:,2]=ndi.gaussian_filter1d(q[:,2],2); ms.append(rope(q,r*.92)); e=q[-1]
        rr=np.random.default_rng(j); ms+= [tube(np.linspace(e,e+[rr.normal(0,.006),-rr.uniform(.012,.03),rr.normal(0,.004)],4),[.0011,.001,.0008,.0003],3) for _ in range(22)]
    return join(ms)

def apron(dress,y0,y1,w0,w1,off=.006):
    nx,ny=60,90; V=[];F=[]; T=dress.torso; p=dress.v[T&(dress.v[:,2]>-.02)]
    t=cKDTree(p[:,:2]); y=np.linspace(y0,y1,ny); g=[]
    for j,yy in enumerate(y):
        s=j/(ny-1); w=w0+(w1-w0)*s**.8; x=np.linspace(-w,w,nx); q=np.stack([x,np.full(nx,yy)],1); d,i=t.query(q,k=8); g.append(p[i][...,2].max(1))
    g=ndi.gaussian_filter(np.array(g),(3,2.2))
    for j,yy in enumerate(y):
        s=j/(ny-1); w=w0+(w1-w0)*s**.8; x=np.linspace(-w,w,nx); fold=.004*s*np.sin(x*70+2*np.sin(x*23))+.003*np.sin(x*150+1)*np.exp(-s*5)
        V+=np.stack([x,np.full(nx,yy)+.004*np.sin(x*31)*s,g[j]+off+fold+.004*s],1).tolist()
    F=[[j*nx+i+1,j*nx+i,(j+1)*nx+i,(j+1)*nx+i+1] for j in range(ny-1) for i in range(nx-1)]
    m=Mesh(V,F); 
    dd,i=cKDTree(dress.v).query(m.v); n=dress.normals(); s=((m.v-dress.v[i])*n[i]).sum(1); k=s<off*.7; m.v[k]+=n[i][k]*(off*.7-s[k])[:,None]; relax(m,2,.4); return m
