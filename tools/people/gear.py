"""Second layer of dress: what people actually carry and wear out. Adds hoods, wraps, bracers, straps, quivers,
pouches and patches over the simulated clothes in base_d_<name>.pkl and writes d_<name>.pkl."""
import sys,os,pickle; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); os.chdir(HERE)
from dress import *
def field(p,A,d,e1,e2,T,na,dt,pct=1.):
    """how far cloth and body reach from an axis, per height and angle"""
    q=p-A; t=q@d; a=np.arctan2(q@e2,q@e1); r=np.hypot(q@e1,q@e2); i=np.round((t-T[0])/(T[1]-T[0])).astype(int); j=np.round((a+np.pi)/(2*np.pi)*na).astype(int)%na; k=(i>=0)&(i<len(T)); G=np.zeros((len(T),na)); np.maximum.at(G,(i[k],j[k]),r[k])
    m=(G>0).astype(float); s=(2.0,2.0); N=ndi.gaussian_filter(m,s,mode=('nearest','wrap')); S=ndi.gaussian_filter(G,s,mode=('nearest','wrap'))/np.maximum(N,1e-6); S[N<1e-4]=np.nan
    for c in S.T: b=np.isnan(c); c[b]=np.interp(np.flatnonzero(b),np.flatnonzero(~b),c[~b]) if (~b).any() else .05
    S=np.maximum(S,ndi.maximum_filter(np.where(G>0,G,0),(3,3),mode=('nearest','wrap'))); return ndi.gaussian_filter(S,(1.6,1.8),mode=('nearest','wrap'))
def frame(P,a,b,s):
    A=P.J[a+s][2]; B=P.J[b+s][2]; d=B-A; L=np.linalg.norm(d); d=d/L; e1=np.cross([1.,0,0],d) if abs(d[0])<.8 else np.cross([0,0,1.],d); e1/=np.linalg.norm(e1); return A,d,e1,np.cross(d,e1),L
def grid(V,closed=True):
    n,m=V.shape[:2]; F=[[i*m+j,i*m+(j+1)%m,(i+1)*m+(j+1)%m,(i+1)*m+j] for i in range(n-1) for j in range(m if closed else m-1)]; return Mesh(V.reshape(-1,3),F)
def outward(m,c):
    if (m.normals()*(m.v-c)).sum()<0: m.f=[f[::-1] for f in m.f]
    return m
def limbpts(P,D,side,region,parts):
    f=P.fine(); L=[f.v[(f.r[region]>.4)]]+[D[q][0].v for q in parts if q in D]; p=np.concatenate(L); return p[(p[:,0]>0)==(side=='.L')]
def wraps(P,D,a,b,t0,t1,turns,w,parts,region,off=.002,seed=1,sides=('.L','.R')):
    out=[]; r=np.random.default_rng(seed)
    for s in sides:
        A,d,e1,e2,L=frame(P,a,b,s); p=limbpts(P,D,s,region,parts); q=p-A; k=np.linalg.norm(q-np.outer(q@d,d),axis=1)<.13; T=np.linspace((t0-.05)*L,(t1+.05)*L,60); R=field(p[k],A,d,e1,e2,T,72,0); n=int(turns*64); u=np.linspace(0,1,n); th=u*turns*2*np.pi*(1 if s=='.L' else -1)+.8; ax=((t0+(t1-t0)*u)+.006*np.sin(u*turns*4.4+seed))*L; V=[]
        for v in np.linspace(-.5,.5,6):
            t=ax+v*w*(1+.10*np.sin(u*31+seed))+.004*np.sin(th*1.+v)*1.; i=np.clip((t-T[0])/(T[1]-T[0]),0,58.99); jx=((th+np.pi)/(2*np.pi)*72)%72; rr=ndi.map_coordinates(np.pad(R,((0,0),(0,2)),mode='wrap'),[i,jx],order=1)+off+.0034*(.5-v)*(1 if region=='shin' else 1)+.0009*np.sin(u*170+v*9)
            V.append(A+d*t[:,None]+(np.cos(th)*rr)[:,None]*e1+(np.sin(th)*rr)[:,None]*e2)
        m=grid(np.stack(V,1),False); c=A+d*(((m.v-A)@d)[:,None]); out.append(thick(outward(m,c),.0016))
    return join(out)
def bracer(P,D,parts,t0=.14,t1=.80,th=.0032):
    out=[]; lace=[]
    for s in('.L','.R'):
        A,d,e1,e2,L=frame(P,'lowerarm01','wrist',s); p=limbpts(P,D,s,'fore',parts); q=p-A; k=np.linalg.norm(q-np.outer(q@d,d),axis=1)<.10; T=np.linspace(t0*L,t1*L,44); na=72; R=field(p[k],A,d,e1,e2,T,na,0); R=ndi.gaussian_filter(R,(3,3),mode=('nearest','wrap'))+.0016+.0022*np.exp(-((np.linspace(0,1,44)-0)/.06)**2)[:,None]; Q=np.linspace(-np.pi,np.pi,na,endpoint=False)
        X=lambda r,t,a: A+d*t+r*(np.cos(a)*e1+np.sin(a)*e2); V=(A+d*T[:,None])[:,None]+R[...,None]*(np.cos(Q)[None,:,None]*e1+np.sin(Q)[None,:,None]*e2); m=outward(grid(V),np.repeat(A+d*T[:,None],na,0)); out+=[thick(m,th),tube(V[0],.0026,6,True),tube(V[-1],.0024,6,True)]
        for f in(.30,.72): j=int(f*43); out.append(thick(outward(grid(np.stack([V[j-3]+(V[j-3]-A-d*T[j-3])*.05,V[j]+(V[j]-A-d*T[j])*.07,V[j+3]+(V[j+3]-A-d*T[j+3])*.05])),A+d*T[j]),.0026))
        ang=np.arctan2(np.array([0,0,1.])@e2,np.array([0,0,1.])@e1)+(-.9 if s=='.L' else .9); ja=lambda a:int(round((a+np.pi)/(2*np.pi)*na))%na; n=7; y=np.linspace(.07,.93,n+1)
        for c in(1,-1):
            pts=[]
            for i in range(n+1): a=ang+(.20 if (i%2)==(c>0) else -.20); tt=T[0]+(T[-1]-T[0])*y[i]; pts.append(X(R[int(y[i]*43),ja(a)]+.0042,tt,a))
            pts=np.array(pts); z=np.linspace(0,n,n*9); w=np.stack([np.interp(z,np.arange(n+1),pts[:,k]) for k in range(3)],1); lace.append(tube(w,.0017,6))
    return join(out),join(lace)
def cloak(P,D,reach,seed,torn=.05,off=.017,back=0.,fold=.0045,ymin=9.):
    """short hood-cape lying over the shoulders, edge ragged"""
    f=P.fine(); h=P.H/1.74; nk=P.J['neck01'][2]; p=f.v-nk; p[:,1]+=.01*h; d=np.linalg.norm(p*[.92,1.,1.],axis=1); n=fbm(f.v,5,seed); edge=reach*h*(1+.10*n)+back*np.clip(-p[:,2]/(.1*h),0,1)*h*(1-np.clip(np.abs(p[:,0])/(.16*h),0,1)); m=P.cut((d<edge)&(np.hypot(p[:,0],p[:,2]-.01*h)>.058*h)&(p[:,1]<.05*h)&(p[:,1]>-ymin*h)); nr=m.nr
    a=np.arctan2(m.v[:,0]-nk[0],m.v[:,2]-nk[2]); o=np.linalg.norm(m.v-nk,axis=1)/(reach*h); m.v=m.v+nr*(off+.004*o+fold*np.sin(a*8+3*fbm(m.v,4,seed+3))*np.clip(o*1.3-.25,0,1)+.0035*fbm(m.v,9,seed+4))[:,None]
    pushout(P,m,.012); q=tear(m,torn*h,seed) if torn else m; relax(q,2,.5); under=[D[k][0] for k in('tunic','dress','mail','tabard') if k in D]
    for u in under:                                                   # always above what's beneath
        un=u.normals(); t=cKDTree(u.v)
        for _ in range(3): g,j=t.query(q.v,k=4); b=u.v[j].mean(1); nn=un[j].mean(1); nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-9; e=((q.v-b)*nn).sum(1); k=(e<.005)&(g[:,0]<.05); q.v[k]+=nn[k]*(.005-e[k])[:,None]
        relax(q,1,.4)
    return thick(q,.0032)
def cowl(P,D,over,seed=3,fat=1.,top=.050,folds=2.3):
    """cloth bunched loosely about the neck"""
    h=P.H/1.74; nk=P.J['neck01'][2]; na=200; b=P.piece('body'); p=b.v[(b.reg['neck']>.4)&(b.v[:,1]<nk[1]+.09*h)&(b.v[:,1]>nk[1]-.01)]; c=np.array([0,0,np.median(p[:,2])]); Q=np.linspace(-np.pi,np.pi,na,endpoint=False); aa=np.arctan2(p[:,2]-c[2],p[:,0]); rr=np.hypot(p[:,0],p[:,2]-c[2]); Rn=np.array([np.percentile(rr[np.abs((aa-q+np.pi)%(2*np.pi)-np.pi)<.25],90) for q in Q]); Rn=ndi.gaussian_filter1d(Rn,6,mode='wrap'); r=np.random.default_rng(seed); wob=lambda k,s:sum(r.normal()*np.sin(Q*i+r.uniform(0,6))/i for i in range(1,k))*s
    U=np.linspace(0,1,64); ph=wob(5,.5); fr=np.clip(np.sin(Q),0,1); bk=np.clip(-np.sin(Q),0,1); hi=wob(4,.004); V=[]
    for u in U:
        w=2*np.pi*folds*u+ph*(.4+u); rad=Rn+h*fat*(.010+.050*u**.75+.0085*np.sin(w)*(.4+u)+.012*fr*u+.016*bk*u); y=nk[1]+h*(top-.108*u*fat+.0125*np.cos(w)*(.5+.5*u)+hi*1.-.030*fr*u**.7*fat+.022*bk*np.sin(np.pi*min(u*1.3,1))-.012*fr*(1-u)); V.append(np.stack([np.cos(Q)*rad,y,c[2]+np.sin(Q)*rad],1))
    V=np.array(V); m=grid(V); m=outward(m,np.array([0,nk[1]-.03,c[2]])); m.v+=m.normals()*(.0022*fbm(m.v,16,seed))[:,None]
    for u in over:
        un=u.normals(); t=cKDTree(u.v)
        for _ in range(3): g,j=t.query(m.v,k=4); bb=u.v[j].mean(1); nn=un[j].mean(1); nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-9; e=((m.v-bb)*nn).sum(1); k=(e<.004)&(g[:,0]<.05); m.v[k]+=nn[k]*(.004-e[k])[:,None]
        relax(m,1,.35)
    return thick(m,.0030)
def loop(P,ms,c,n,w=.034,off=.003,th=.0028):
    """a strap round the trunk in the plane through c with normal n; returns mesh and its middle line with outward normals"""
    n=np.asarray(n,float); n/=np.linalg.norm(n); x=np.cross([0,0,1.],n); x=x/np.linalg.norm(x); z=np.cross(n,x); V=np.concatenate([m.v for m in ms]); r=P.regt(V); V=V[r['arm']<.45]; q=V-c; k=np.abs(q@n)<.018; q=q[k]; a=np.arctan2(q@z,q@x); d=np.hypot(q@z,q@x); A=np.linspace(-np.pi,np.pi,220,endpoint=False); R=np.array([d[np.abs((a-s+np.pi)%(2*np.pi)-np.pi)<.07].max() if (np.abs((a-s+np.pi)%(2*np.pi)-np.pi)<.07).any() else np.nan for s in A]); b=np.isnan(R); R[b]=np.interp(A[b],A[~b],R[~b],period=2*np.pi); R=np.maximum(ndi.gaussian_filter1d(R,4,mode='wrap'),ndi.gaussian_filter1d(ndi.maximum_filter1d(R,5,mode='wrap'),3,mode='wrap'))+off; o=np.cos(A)[:,None]*x+np.sin(A)[:,None]*z; p=c+o*R[:,None]; T=np.roll(p,-1,0)-np.roll(p,1,0); T/=np.linalg.norm(T,axis=1,keepdims=True); N=np.cross(T,n); N*=np.sign((N*o).sum(1))[:,None]; N/=np.linalg.norm(N,axis=1,keepdims=True)
    G=np.stack([p+n*(v*w)+N*(-.0012*abs(v)*2) for v in(-.5,-.46,-.2,.2,.46,.5)]); m=outward(grid(G),c); return thick(m,th),p,N,T,n
def buckle(p,N,T,n,w=.034):
    x,y=T*.024,n*(w*.5+.006); q=np.array([p+N*.004+a*x+b*y for a,b in((-1,-1),(-1,1),(1,1),(1,-1))]); z=np.concatenate([np.linspace(q[i],q[(i+1)%4],6,endpoint=False) for i in range(4)]); return join([tube(z,.0027,8,True),tube(np.linspace(p+N*.006-x*.95,p+N*.007+x*1.05,5),.0019,6)])
def rbox(c,B,s,p=.32,n=26,k=16):
    a=np.linspace(-np.pi,np.pi,n,endpoint=False); b=np.linspace(-np.pi/2+.02,np.pi/2-.02,k); f=lambda x:np.sign(x)*np.abs(x)**p; V=np.array([[f(np.cos(v))*f(np.cos(u)),f(np.sin(v)),f(np.cos(v))*f(np.sin(u))] for v in b for u in a])*s; m=Mesh(c+V@np.asarray(B),[[i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j] for i in range(k-1) for j in range(n)]+[list(range(n)),[(k-1)*n+j for j in range(n)][::-1]]); return outward(m,c)
def pouch(p,N,down,s=(.040,.048,.021)):
    """belt pouch with a flap: hangs from point p on the belt, against direction N"""
    N=N/np.linalg.norm(N); up=-down/np.linalg.norm(down); x=np.cross(up,N); x/=np.linalg.norm(x); N=np.cross(x,up); B=np.stack([x,up,N]); c=p-up*(s[1]*.80)+N*(s[2]*.9); bag=rbox(c,B,np.array(s),.42); bag.v+=bag.normals()*(.0018*fbm(bag.v,22,5))[:,None]
    fl=rbox(c+up*.002+N*.001,B,np.array(s)*[1.07,1.05,1.14],.42); q=(fl.v-c)@B.T; e=-s[1]*.10-.010*np.cos(q[:,0]/s[0]*1.5); k=(q[:,1]>e)&((q[:,2]>-s[2]*.6)|(q[:,1]>s[1]*.8)); fl=Mesh(fl.v,[f for f in fl.f if all(k[i] for i in f)]); fl.compact(); st=tube(np.stack([c+up*y+N*(s[2]*1.22) for y in np.linspace(.01,-s[1]*.55,6)]),.0036,6); kn=dome(c-up*s[1]*.32+N*s[2]*1.16,N,.0062,.0045,14,5); return join([bag,thick(fl,.0024),st]),kn
def quiver(P,p,N,L=.46,n=9,seed=2):
    ax=np.array([-.10,-.86,-.50]); ax/=np.linalg.norm(ax); top=p+N*.050-ax*.13; e1=np.cross(ax,N); e1/=np.linalg.norm(e1); e2=np.cross(ax,e1); rr=lambda t:.043-.010*t; Q=np.linspace(0,2*np.pi,48,endpoint=False); T=np.linspace(0,1,24); V=np.array([[top+ax*L*t+(np.cos(q)*e1*.88+np.sin(q)*e2)*rr(t) for q in Q] for t in T]); body=[thick(outward(grid(V),np.repeat(top+ax*L*T[:,None],48,0)),.0032),dome(top+ax*L,ax,rr(1),.012,36,6)]
    for t in(0,.10,.62,.97): body.append(tube([top+ax*L*t+(np.cos(q)*e1*.88+np.sin(q)*e2)*(rr(t)+.0015) for q in Q],.0032 if t else .0042,6,True))
    sh=[];fe=[]; r=np.random.default_rng(seed)
    for i in range(n):
        a=r.uniform(0,6.28); o=(np.cos(a)*e1+np.sin(a)*e2)*r.uniform(.004,.029); o2=(np.cos(a)*e1+np.sin(a)*e2)*r.uniform(.0,.018); h=r.uniform(.125,.165); b=top+o-ax*h; sh.append(tube(np.linspace(top+ax*L*.9+o2,b,5),.0038,7)); d=(b-(top+o2)); d/=np.linalg.norm(d); f1=np.cross(d,[.3,.2,1.]); f1/=np.linalg.norm(f1); f2=np.cross(d,f1); q0=r.uniform(0,6)
        for k in range(3):
            g=np.cos(q0+k*2.09)*f1+np.sin(q0+k*2.09)*f2; s=np.linspace(0,1,9); y=b-d*(.012+.062*(1-s))[:,None]; w=.0125*np.interp(s,[0,.12,.75,1],[.05,.75,1,.55])*(1+.12*np.sin(s*40+i)); V=np.stack([y+g*.003,y+g*(.003+w)[:,None]],1); fe.append(thick(grid(V,False),.0006))
    return join(body),join(sh),join(fe)
def patch(P,m,c,dirn,rad,seed):
    n=m.normals(); d=np.linalg.norm((m.v-c),axis=1); k=(d<rad*(1+.16*fbm(m.v,20,seed)))&(n@np.asarray(dirn)>.25); q=Mesh(m.v+n*.0021,[f for f in m.f if all(k[i] for i in f)])
    if not q.f: return None
    nn=n; u=q.compact(); nn=n[u]; L=[l for l in q.loops() if len(l)>10]; st=[]
    if not L: return None
    l=max(L,key=len); p=q.v[l]; pn=nn[l]; ce=p.mean(0)
    for i in range(0,len(l),max(2,len(l)//22)): o=p[i]-ce; o-=pn[i]*(o@pn[i]); o/=np.linalg.norm(o)+1e-9; st.append(tube(np.array([p[i]-o*.006+pn[i]*.0012,p[i]+pn[i]*.0026,p[i]+o*.006+pn[i]*.0002]),.0010,5))
    relax_near(q,[l],3); return thick(q,.0014),join(st)
def underhem(m,drop,seed,inn=.012):
    """a hand's breadth of the shirt beneath, showing under the hem"""
    L=max([l for l in m.loops() if len(l)>20] or [[0]],key=len) if False else None; y=m.v[:,1]; y0=np.percentile(y,1.5); k=(y<y0+.07); p=m.v[k]; c=np.array([0,0,np.median(p[:,2])]); na=160; T=np.linspace(y0-.0,y0+.07,16); R=field(p,c,np.array([0,1.,0]),np.array([1.,0,0]),np.array([0,0,1.]),T,na,0); Q=np.linspace(-np.pi,np.pi,na,endpoint=False); V=[]
    for u in np.linspace(0,1,18): yy=y0+.055-(drop+.055)*u+.006*np.sin(Q*5+seed)*u; r=np.interp(yy,T,np.arange(16)); rr=R[np.clip(r.round().astype(int),0,15),np.arange(na)]-inn+.0045*np.sin(Q*13+2*np.sin(Q*3+seed))*u; V.append(np.stack([np.cos(Q)*rr,yy,c[2]+np.sin(Q)*rr],1))
    g=outward(grid(np.array(V)),c+[0,y0,0]); g=tear(g,.016,seed); return thick(g,.0018)
def cinch(P,m,a,b,t0,t1,off):
    """press loose cloth to the limb where something is bound over it"""
    f=P.fine(); d,j=cKDTree(f.v).query(m.v); t=limb(P,m.v,a,b); w=np.clip((t-t0)/.06,0,1)*np.clip((t1-t)/.06,0,1); g=((m.v-f.v[j])*f.nr[j]).sum(1); e=np.maximum(g-off,0)*w; m.v=m.v-f.nr[j]*e[:,None]
def dressup(n):
    P=Person(n,'L' if n=='guard' else None); D={k:(Mesh(v,f),t) for k,(v,f,t) in pickle.load(open(f'base_d_{n}.pkl','rb')).items()}; h=P.H/1.74; J=P.J; w=J['spine05'][2][1]; hip=J['upperleg01.L'][2][1]; X={}; g=lambda *k:[D[q][0] for q in k if q in D]
    def add(k,m,t):
        if m is not None: X[k]=(m,t)
    def baldric(side=1,wid=.036,low=.10,t='strap',b='steel'):     # over one shoulder to the other hip (side 1: over his right shoulder, x<0)
        a=np.array([-side*.075*h,J['neck01'][2][1]-.01*h,-.0]); q=np.array([side*.13*h,hip+low*h,0.]); c=(a+q)/2+[0,0,J['spine03'][2][2] if 'spine03' in J else 0]; d=q-a; nn=np.cross(d,[0,0,1.]); return loop(P,g('tunic','mail','tabard')+([X['cloak'][0]] if 'cloak' in X and False else []),c,nn,wid,.004)
    def belt(y,wid=.034,off=.003): return loop(P,g('tunic','dress','mail','tabard'),np.array([0,y,J['spine05'][2][2]]),[0.02,1.,.05],wid,off)
    at=lambda b,ang:int(np.argmin([abs((np.arctan2(b[2][i]@[0,0,1.],b[2][i]@[1.,0,0])-ang+np.pi)%(2*np.pi)-np.pi) for i in range(len(b[1]))]))
    if n in('hero','tamsin','dorran','hobb'):
        cinch(P,D['trousers'][0],'lowerleg01','foot',.10,.62,.007)
    if n=='hero':
        add('cloak',cloak(P,D,.225,4,.055,back=.05),'mantle'); add('cowl',cowl(P,D,[X['cloak'][0]]),'mantle'); add('legwraps',wraps(P,D,'lowerleg01','foot',.13,.60,6.2,.046,('trousers',),'shin'),'wraps'); br,lc=bracer(P,D,('tunic',)); add('bracers',br,'bracer'); add('laces',lc,'wraps')
        b=baldric(1); add('baldric',b[0],'strap'); i=at(b,1.35); add('buckle',buckle(b[1][i],b[2][i],b[3][i],b[4]),'steel_old'); lb=belt(w-.012); add('belt',lb[0],'strap'); i=at(lb,1.05); add('beltbuckle',buckle(lb[1][i],lb[2][i],lb[3][i],lb[4]),'steel_old')
        i=at(lb,.45); pa,ka=pouch(lb[1][i],lb[2][i],np.array([0,-1.,0])); i=at(lb,-.75); pb,kb=pouch(lb[1][i],lb[2][i],np.array([0,-1.,0]),(.052,.043,.026)); add('pouches',join([pa,pb]),'quiver'); add('studs',join([ka,kb]),'steel_old')
        i=at(lb,-2.55); q,a,f=quiver(P,lb[1][i],lb[2][i]); add('quiver',q,'quiver'); add('arrows',a,'wood'); add('fletching',f,'under'); add('shirt',underhem(D['tunic'][0],.050,3),'under')
        tr=D['trousers'][0]; kj=J['lowerleg01.L'][2]; r=patch(P,tr,kj+[0,.012,.06],(0,0,1),.052,3); 
        if r: add('patch',r[0],'patch'); add('stitch',r[1],'under')
        r=patch(P,D['tunic'][0],np.array([-.075,hip+.02,.12]),(0,0,1),.040,8)
        if r: add('patch2',r[0],'mantle'); X['stitch']=(join([X['stitch'][0],r[1]]),'under') if 'stitch' in X else (r[1],'under')
    if n=='tamsin':
        br,lc=bracer(P,D,('tunic',)); add('bracers',br,'bracer'); add('laces',lc,'wraps'); add('cowl',cowl(P,D,g('tunic'),5,.80,.040),'scarf_red'); b=baldric(1,.030); add('baldric',b[0],'strap'); i=at(b,1.35); add('buckle',buckle(b[1][i],b[2][i],b[3][i],b[4],.030),'steel_old'); lb=belt(w-.012,.030); add('belt',lb[0],'strap'); i=at(lb,-2.55); q,a,f=quiver(P,lb[1][i],lb[2][i],.44,8,5); add('quiver',q,'quiver'); add('arrows',a,'wood'); add('fletching',f,'under'); i=at(lb,.6); pa,ka=pouch(lb[1][i],lb[2][i],np.array([0,-1.,0]),(.036,.040,.019)); add('pouches',pa,'quiver'); add('studs',ka,'steel_old'); add('shirt',underhem(D['tunic'][0],.040,5),'under')
    if n=='dorran':
        br,lc=bracer(P,D,('tunic',),.10,.84); add('bracers',br,'bracer'); add('laces',lc,'wraps'); add('legwraps',wraps(P,D,'lowerleg01','foot',.13,.56,5.4,.05,('trousers',),'shin'),'wraps'); lb=belt(w+.028,.046,.004); add('belt',lb[0],'strap'); i=at(lb,.55); pa,ka=pouch(lb[1][i],lb[2][i],np.array([0,-1.,0]),(.046,.05,.024)); add('pouches',pa,'quiver'); add('studs',ka,'steel_old'); add('shirt',underhem(D['tunic'][0],.045,7),'under')
    if n=='hobb':
        add('cowl',cowl(P,D,g('tunic'),7,.85,.036),'wraps'); add('legwraps',wraps(P,D,'lowerleg01','foot',.13,.62,5.8,.05,('trousers',),'shin'),'wraps'); add('shirt',underhem(D['tunic'][0],.050,2),'under'); r=patch(P,D['trousers'][0],J['lowerleg01.R'][2]+[0,.02,.06],(0,0,1),.055,6)
        if r: add('patch',r[0],'mantle'); add('stitch',r[1],'under')
        r=patch(P,D['tunic'][0],np.array([.08,w+.17,.11]),(0,0,1),.040,9)
        if r: add('patch2',r[0],'patch'); X['stitch']=(join([X['stitch'][0],r[1]]) if 'stitch' in X else r[1],'under')
    if n=='lady':
        c=cloak(P,D,.285,6,.018,back=.10,fold=.006); add('cloak',c,'shawl'); r=patch(P,D['dress'][0],np.array([-.10,hip-.30,.17]),(0,0,1),.045,5)
        if r: add('patch',r[0],'patch'); add('stitch',r[1],'under')
    if n=='child':
        add('cowl',cowl(P,D,g('tunic'),9,.80,.040),'scarf_red'); add('shirt',underhem(D['tunic'][0],.035,4),'under'); r=patch(P,D['trousers'][0],J['lowerleg01.R'][2]+[0,.01,.05],(0,0,1),.040,4)
        if r: add('patch',r[0],'mantle'); add('stitch',r[1],'under')
    if n=='guard':
        lb=belt(w-.005,.044,.004); add('belt',lb[0],'strap'); i=at(lb,1.35); add('beltbuckle',buckle(lb[1][i],lb[2][i],lb[3][i],lb[4],.044),'steel_old'); i=at(lb,.5); pa,ka=pouch(lb[1][i],lb[2][i],np.array([0,-1.,0]),(.045,.05,.022)); add('pouches',pa,'quiver'); add('studs',ka,'steel_old')
    if n in('dead1','dead2'):
        add('cloak',cloak(P,D,.24 if n=='dead1' else .20,11 if n=='dead1' else 14,.10,back=.12,fold=.006),'rags_dark' if n=='dead1' else 'mantle'); add('forewraps',wraps(P,D,'lowerarm01','wrist',.25,.95,5.0,.030,('tunic',),'fore',seed=5,sides=('.R',) if n=='dead1' else ('.L',)),'wraps_foul'); add('legwraps',wraps(P,D,'lowerleg01','foot',.18,.80,5.0,.044,('trousers',),'shin',seed=8,sides=('.L',)),'wraps_foul')
        b=baldric(-1,.034); add('baldric',b[0],'strap'); i=at(b,1.6); add('buckle',buckle(b[1][i],b[2][i],b[3][i],b[4]),'steel_rust')
    if n=='dead3': add('cloak',cloak(P,D,.27,17,.12,back=.16,fold=.007),'rags_dark')
    if n=='warden': add('cloak',cloak(P,D,.30,21,.11,off=.045,back=.18,fold=.009),'rags_dark')
    D.update(X); pickle.dump({k:(m.v,m.f,t) for k,(m,t) in D.items()},open(f'd_{n}.pkl','wb')); print(n,{k:len(m.f) for k,(m,t) in X.items()},flush=True)
if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n in sys.argv[1].split(','): dressup(n)
