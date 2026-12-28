
import sys; sys.path.insert(0,__import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from outfit import *
def make(name):
    """returns Person, {part: (Mesh, material)}, covered-body rule"""
    if name in('guard','warden'): return guard(name)
    if name not in('hero','child','lady'): return villager(name)
    P=Person(name); J=P.J; hip=J['upperleg01.L'][2][1]; w=J['spine05'][2][1]; H=P.H; k=H/1.74; D={}
    if name=='hero':
        tr=trousers(P,w+.02,1.60,.026); tu=tunic(P,hip+.035,w+.05,1.88,.20,.10,.072,.085,extra=(tr,),sl_off=.011,torso_off=.010)
        bt,so=boots(P,.52); D=dict(trousers=(tr,'trousers'),tunic=(tu,'tunic'),boots=(bt,'boots'),soles=(so,'soles'),rope=(rope_belt(tu,w+.05),'rope')); s=1.80
    if name=='child':
        tr=trousers(P,w+.015,1.62,.024); tu=tunic(P,hip+.03,w+.04,.93,.135,.07,.058,.055,extra=(tr,),sl_off=.011,torso_off=.009)
        bt,so=boots(P,.60,off=.006); D=dict(trousers=(tr,'trousers'),tunic=(tu,'tunic'),boots=(bt,'boots'),soles=(so,'soles'),rope=(rope_belt(tu,w+.04,.0052,.0,(.10,.15)),'rope')); s=.80
        for l in tu.L:                                  # rolled cuffs
            c=tu.v[l].mean(0)
            if abs(c[0])>.08: pass
    if name=='lady':
        bt,so=boots(P,.55); dr=tunic(P,hip+.05,w+.075,1.90,.69,.23,.080,.035,frames=34,sl_off=.011,torso_off=.010,extra=(bt,))
        ap=apron(dr,w+.070,.36,.125,.20); D=dict(dress=(dr,'dress'),apron=(thick(ap,.0018),'apron'),boots=(bt,'boots'),soles=(so,'soles'),rope=(rope_belt(dr,w+.078,.0056,.015,(.15,.12)),'rope')); s=1.80
        tu=dr
    for q in ('tunic','dress'):
        if q in D:
            b=bands(tu,.0036 if name!='child' else .003); D[q]=(thick(tu,.0026),D[q][1])
            if b: D['trim']=(join(b),'trim_'+name)
    P.sleeve=s; P.nk=J['neck01'][2]; return P,D
def bands(m,r,cond=None):
    out=[]
    for l in m.loops():
        if len(l)<30: continue
        p=m.v[l].copy()
        for _ in range(10): p=p*.5+(np.roll(p,1,0)+np.roll(p,-1,0))*.25
        if cond is None or cond(p.mean(0),p): out.append(tube(p-[0,r*.4,0] if False else p,r,8,True))
    return out
def memo(k,fn):
    import pickle,os
    p=f'cache_{k}.pkl'
    if os.path.exists(p): return pickle.load(open(p,'rb'))
    m=fn(); pickle.dump(m,open(p,'wb')); return m
def limb(P,v,a,b): 
    t=np.zeros(len(v))
    for s in ('.L','.R'): t=np.where((v[:,0]>0)==(s=='.L'),P.along(v,a+s,b+s),t)
    return t
def plate(P,a,b,t0,t1,off,region,th=.0020,rim=.0024,cond=None,mn=.5):
    """steel shell following the limb between two joints, with rolled edges"""
    f=P.fine(); t=limb(P,f.v,a,b); k=(t>t0)&(t<t1)&(f.r[region]>mn)
    if cond is not None: k&=cond(f.v,f.nr,t)
    m=P.cut(k); d,j=cKDTree(f.v).query(m.v); o=off(t[j],m) if callable(off) else off; m.v=m.v+m.nr*np.broadcast_to(o,len(m.v))[:,None]; L=[l for l in m.loops() if len(l)>8]
    for l in L: smooth_loop(m,l,40)
    relax_near(m,L,8); relax(m,2,.5); r=[thick(m,th)]+[tube(m.v[l],rim,6,True) for l in L]; return join(r)
def shell(P,a,b,t0,t1,off,region,nt=44,na=56,th=.0022,rim=.0026,mn=.3):
    """clean lathe-like plate fitted round a limb (both sides)"""
    out=[]; f=P.fine()
    for s in ('.L','.R'):
        A=P.J[a+s][2]; B=P.J[b+s][2]; d=B-A; ln=np.linalg.norm(d); d/=ln; e1=np.cross(d,[1,0,0]) if abs(d[0])<.8 else np.cross(d,[0,0,1]); e1/=np.linalg.norm(e1); e2=np.cross(d,e1)
        k=((f.v[:,0]>0)==(s=='.L'))&(f.r[region]>mn); p=f.v[k]-A; t=p@d/ln; k=(t>t0-.2)&(t<t1+.2); p=p[k]; t=t[k]; x,y=p@e1,p@e2
        T=np.linspace(t0,t1,nt); cx=np.array([[np.median(q[np.abs(t-u)<.07]) if (np.abs(t-u)<.07).any() else np.nan for u in T] for q in (x,y)])
        for q in cx: bad=np.isnan(q); q[bad]=np.interp(np.flatnonzero(bad),np.flatnonzero(~bad),q[~bad])
        cx=ndi.gaussian_filter1d(cx,5,axis=1,mode='nearest'); X=x-np.interp(t,T,cx[0]); Y=y-np.interp(t,T,cx[1]); r=np.hypot(X,Y); q=np.arctan2(Y,X); Q=np.linspace(-np.pi,np.pi,na,endpoint=False)
        w=np.exp(-((t[None]-T[:,None])/.035)**2)[:,None]*np.exp(-(((q[None]-Q[:,None]+np.pi)%(2*np.pi)-np.pi)/.22)**2)[None]+1e-12; R=(w*r).sum(2)/w.sum(2); R=ndi.gaussian_filter(R,(2,1.5),mode=('nearest','wrap')); u=(T-t0)/(t1-t0); R=R+np.asarray(off(u))[:,None]
        V=(A+d*(T*ln)[:,None]+cx[0][:,None]*e1+cx[1][:,None]*e2)[:,None]+R[...,None]*(np.cos(Q)[None,:,None]*e1+np.sin(Q)[None,:,None]*e2); V=V.reshape(-1,3)
        F=[[j*na+i,j*na+(i+1)%na,(j+1)*na+(i+1)%na,(j+1)*na+i] for j in range(nt-1) for i in range(na)]; m=Mesh(V,F); c=np.repeat(V.reshape(nt,na,3).mean(1),na,0)
        if (m.normals()*(V-c)).sum()<0: m.f=[z[::-1] for z in m.f]
        out+=[thick(m,th),tube(V[:na],rim,6,True),tube(V[-na:],rim,6,True)]
        # raised bands and a strap buckle row
        for bu in (.18,.82): j=int(bu*(nt-1)); out.append(tube(V[j*na:(j+1)*na]+0,.0021,6,True))
    return join(out)
def dome(c,ax,rad,h,n=28,k=12,ex=1.):
    ax=ax/np.linalg.norm(ax); e1=np.cross(ax,[0,1,0]); e1/=np.linalg.norm(e1); e2=np.cross(ax,e1); V=[];F=[]
    for j in range(k+1):
        r=j/k; z=h*np.sqrt(max(0,1-r*r*.97))
        for i in range(n): q=2*np.pi*i/n; V.append(c+ax*z+(e1*np.cos(q)+e2*np.sin(q)*ex)*rad*r)
    F=[[j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i] for j in range(k) for i in range(n)]; m=Mesh(V,F)
    if ((m.normals()*ax).sum()<0): m.f=[x[::-1] for x in m.f]
    return join([m,tube(np.array(V[-n:]),.0026,6,True)])
def lathe(prof,n=40,c=(0,0,0),flat=1.):
    V=[];F=[]
    for r,y in prof: V+=[[c[0]+r*np.cos(q),c[1]+y,c[2]+r*np.sin(q)*flat] for q in np.linspace(0,2*np.pi,n,endpoint=False)]
    for k in range(len(prof)-1): F+=[[k*n+(i+1)%n,k*n+i,(k+1)*n+i,(k+1)*n+(i+1)%n] for i in range(n)]
    m=Mesh(V,F); return m
def helmet(P):
    b=P.V[P.bodyi][P.R['neck'][P.bodyi]>.9]; J=P.J; ey=(P.V[np.unique(P.h['F']['helper-l-eye'][...,0])]).mean(0); top=b[:,1].max(); hd=b[b[:,1]>ey[1]]; c=np.array([0,ey[1]+.018,(hd[:,2].max()+hd[:,2].min())/2-.002]); rx=np.abs(hd[np.abs(hd[:,1]-ey[1])<.05][:,0]).max()+.012; rz=(hd[:,2].max()-hd[:,2].min())/2+.016; ry=top-c[1]+.020
    na,ne=180,90; A=np.linspace(-np.pi,np.pi,na,endpoint=False); T=np.linspace(0,1,ne)
    def pt(a,t,o=0.):   # t 0 at crown .. .5 equator .. 1 bottom edge
        fr=np.cos(a); e=min(t/.5,1)*np.pi/2; s=np.sin(e); y=np.cos(e)*(ry+o); dn=max(0,(t-.5)/.5); L=.135; fl=1-.10*dn+.0*dn; back=np.clip(-fr,0,1); fl+=back*.30*dn**2.4; x=np.sin(a)*(rx+o)*s*fl; z=fr*(rz+o)*s*fl; 
        comb=.010*np.exp(-(np.sin(a)*s*(rx)/.010)**2)*np.clip(1.15-t*1.6,0,1)
        return c+np.array([x,y-L*dn*(1+.10*back),z])+np.array([0,1,0])*comb*np.cos(e)+np.array([0,0,np.sign(fr)])*comb*s
    V=np.array([pt(a,t) for t in T for a in A]); F=[]; deg=np.degrees(np.abs(A)); 
    def op(i,t): w=np.interp(t,[.36,.40,.62,.86,1.],[0,46,50,40,33]); return deg[i]<w and t>.37
    for j in range(ne-1):
        for i in range(na):
            if not (op(i,T[j]) and op((i+1)%na,T[j+1])): F.append([j*na+(i+1)%na,j*na+i,(j+1)*na+i,(j+1)*na+(i+1)%na])
    m=Mesh(V,F); m.compact(); 
    if ((m.normals()*(m.v-c)).sum()<0): m.f=[x[::-1] for x in m.f]
    L=[l for l in m.loops() if len(l)>8 and m.v[l][:,1].max()<c[1]+ry*.9]
    for l in L: smooth_loop(m,l,18)
    relax_near(m,L,5); out=[thick(m,.0026)]+[tube(m.v[l],.0032,6,True) for l in L]
    # raised visor with breaths, pivoted at the temples
    nu,nw=120,26; U=np.linspace(-1.42,1.42,nu); W=np.linspace(0,1,nw); V=[]
    for w in W:
        for a in U: 
            t=np.interp(w,[0,1],[.17,.40]); q=pt(a,t,.0085); q=q+np.array([np.sin(a)*.0,0,np.cos(a)])*(.030*w**1.6)*np.clip(np.cos(a),0,1)+np.array([0,.010,0])*w*np.clip(np.cos(a),0,1); V.append(q)
    F=[]
    for j in range(nw-1):
        for i in range(nu-1):
            slot=(5<=j<=15) and abs(U[i])<.85 and (i%12) in (5,6)
            if not slot: F.append([j*nu+i,j*nu+i+1,(j+1)*nu+i+1,(j+1)*nu+i])
    v=Mesh(V,F); 
    if ((v.normals()*(v.v-c)).sum()<0): v.f=[x[::-1] for x in v.f]
    L=[l for l in v.loops()]; out+=[thick(v,.0024)]+[tube(v.v[l],.0030 if len(l)>60 else .0012,6,True) for l in L]
    for s in (1,-1): p=pt(s*1.40,.37,.013); out.append(dome(p,np.array([s,0,.1]),.013,.007,16,6))
    for a in np.linspace(-2.9,2.9,17):
        if abs(a)>.9: p=pt(a,.93,.002); out.append(dome(p,p-c-[0,(p-c)[1],0],.0038,.0028,10,4))
    return join(out)
def hose(P,top):
    f=P.fine(); m=P.cut((f.v[:,1]<top)&(f.r['arm']<.3)); m.v=m.v+m.nr*.004; return m
def guard(who='guard'):
    boss=who=='warden'; P=Person(who,None if boss else 'L'); J=P.J; nk_y=J['neck01'][2][1]; hip=J['upperleg01.L'][2][1]; w=J['spine05'][2][1]; f=P.fine(); D={}
    D['trousers']=(hose(P,w+.02),'hose')
    ml=memo('gm'+who,lambda:tunic(P,hip+.03,w+.05,1.12,.20,.07,.070,.03,sl_off=.012,torso_off=.010,frames=20)); D['mail']=(thick(ml,.003),'mail')
    # tabard: sleeveless, open sides below the belt
    sv=f.r['arm'].copy(); f.r['arm']=np.where(sv>.30,1.,sv); tb=memo('gb'+who,lambda:tunic(P,hip+.04,w+.055,-1.,.33,.115,.088,.02,frames=26,torso_off=.024,cinch=.016,extra=(ml,))); f.r['arm']=sv
    pushsheet(tb,ml,.007); g_=lambda u,c,w: np.exp(-((u-c)/w)**2); cu=shell(P,'upperleg01','lowerleg01',.25,.93,lambda u:.014+0*u,'leg'); pushsheet(tb,cu,.012,10,.11); relax(tb,3,.4); pushsheet(tb,cu,.010,5,.11); D['trim']=(join(bands(tb,.0034)),'trim_guard'); 
    if boss: D.pop('trim'); tb0=tear(tb,.16,3); D['tabard']=(thick(tb0,.003),'tabard_dead')
    else: D['tabard']=(thick(tb,.003),'tabard')
    # embroidered diamond
    t=cKDTree(tb.v[tb.v[:,2]>.0][:,:2]); q=tb.v[tb.v[:,2]>.0]; cy=J['spine02'][2][1]+.02 if 'spine02' in J else 1.3; n=26; V=[];F=[]
    ring=[np.array([[0,.098],[.066,0],[0,-.098],[-.066,0]])*k for k in (1.,.62)]
    for k in range(4):
        for i in range(n):
            s=i/n
            for r in np.linspace(0,1,7): a=ring[0][k]*(1-s)+ring[0][(k+1)%4]*s; b=ring[1][k]*(1-s)+ring[1][(k+1)%4]*s; p=a*(1-r)+b*r; d,j=t.query([p[0],cy+p[1]],k=5); V.append([p[0],cy+p[1],q[j][:,2].mean()+.0036+.0016*np.sin(np.pi*r)])
    N=4*n; F=[[((i+1)%N)*7+r,i*7+r,i*7+r+1,((i+1)%N)*7+r+1] for i in range(N) for r in range(6)]; D['emblem']=(Mesh(V,F),'gold')
    D['rope']=(rope_belt(tb,w+.058,.0066,.02,(.17,.20)),'rope')
    S=[]
    step=lambda n,h: (lambda t,m: h*(1-((t*n)%1)))
    g_=lambda u,c,w: np.exp(-((u-c)/w)**2)
    S.append(shell(P,'lowerleg01','foot',.10,.96,lambda u:.010+.010*g_(u,1,.10)+.006*g_(u,0,.10),'leg'))
    cu=shell(P,'upperleg01','lowerleg01',.66,.93,lambda u:.010+.006*g_(u,1,.12),'leg'); S.append(cu)
    S.append(shell(P,'lowerarm01','wrist',.14,.97,lambda u:.009+.013*g_(u,0,.16)+.012*g_(u,1,.13),'arm'))
    S.append(shell(P,'upperarm01','lowerarm01',.46,.90,lambda u:.015+.004*g_(u,1,.15),'arm'))
    # pauldrons: overlapping lames down the shoulder
    for i,(a,b,o) in enumerate(((-.36,.10,.036),(.02,.22,.033),(.14,.34,.030),(.26,.46,.027))):
        S.append(plate(P,'upperarm01','lowerarm01',a,b,lambda t,m,a=a,b=b,o=o:o+.007*np.clip((t-a)/(b-a),0,1),'arm' if i else 'arm',mn=.2 if i==0 else .36,cond=(lambda v,n,t: (n[:,1]*.5+np.sign(v[:,0])*n[:,0]>.05)&(np.abs(v[:,0])>.10)) if i==0 else (lambda v,n,t: (np.sign(v[:,0])*n[:,0]>-.45)&(np.abs(v[:,0])>.12))))
    S.append(plate(P,'upperleg01','lowerleg01',.0,.0001,.01,'leg')) if False else None
    for s,sx in (('.L',1),('.R',-1)):
        k=J['lowerleg01'+s][2]; S.append(dome(k+[0,.004,.030],np.array([sx*.12,.05,1.]),.062,.052,ex=1.15)); S.append(dome(k+[sx*.050,.0,.006],np.array([sx,0,.15]),.040,.018))
        e=J['lowerarm01'+s][2]; d=J['upperarm01'+s][2]-e; g=J['wrist'+s][2]-e; ax=-(d/np.linalg.norm(d)+g/np.linalg.norm(g)); ax=ax/np.linalg.norm(ax) if np.linalg.norm(ax)>.25 else np.array([sx*.3,0,-1.]); S.append(dome(e+ax*.012,ax,.052,.044))
    bt,so=boots(P,.16,off=.007) if True else 0
    n=bt.normals(); z=bt.v[:,2]; bt.v=bt.v+n*(.0042*(1-((z*30)%1))*np.clip((z-P.J['foot.L'][2][2]-.01)/.03,0,1))[:,None]; S.append(bt); D['soles']=(so,'leather')
    # gorget
    nk=J['neck01'][2]; fk=(f.v[:,1]>nk[1]-.035)&(f.v[:,1]<nk[1]+.055)&(f.r['arm']<.2)&(np.hypot(f.v[:,0],f.v[:,2]-nk[2])<.115); m=P.cut(fk); u=np.clip((m.v[:,1]-nk[1]+.035)/.09,0,1); m.v+=m.nr*(.030-.012*u)[:,None]; L=[l for l in m.loops() if len(l)>8]
    for l in L: smooth_loop(m,l,50)
    relax_near(m,L,8); relax(m,6,.5); S.append(join([thick(m,.0022)]+[tube(m.v[l],.0028,6,True) for l in L])); S.append(helmet(P)); D['armour']=(join([x for x in S if x]),'steel')
    # gloves with steel backs
    b=P.piece('body'); b.f=[a for a in b.f if min(b.reg['hand'][i] for i in a)>.12]; u=b.compact(); b.subdiv(1); n=b.normals(); b.v=b.v+n*.0022; D['gloves']=(b,'glove')
    G=[]
    for s in ('.L','.R'):
        wr=J['wrist'+s][2]; mid=J['finger3-1'+s][2]; ax=(mid-wr)/np.linalg.norm(mid-wr); ac=J['finger2-1'+s][2]-J['finger5-1'+s][2]; dn=np.cross(ax,ac); dn/=np.linalg.norm(dn); tip=J['finger3-2'+s][2]-mid; dn=dn if dn@tip<0 else -dn
        a=((b.v-wr)@ax)/np.linalg.norm(mid-wr); k=((b.v[:,0]>0)==(s=='.L'))&(a>-.05)&(a<1.12)&((n@dn)>.15); q=Mesh(b.v,[x for x in b.f if all(k[i] for i in x)])
        if len(q.f)>30: q.compact(); q.v=q.v+dn*.004+q.normals()*.002; relax(q,4,.5); G.append(thick(q,.002)); G+= [tube(q.v[l],.002,6,True) for l in q.loops() if len(l)>8]
        for fi in range(2,6):
            for g_ in (1,2,3):
                bn=J[f'finger{fi}-{g_}'+s]; c=(bn[2]+bn[3])/2; ln=np.linalg.norm(bn[3]-bn[2]); fa=(bn[3]-bn[2])/ln; o=dn-fa*(dn@fa); o/=np.linalg.norm(o)+1e-9; G.append(dome(c+o*.0055,o,ln*.50,.0052,12,5,.62) if False else dome(c+o*.004,o,.0088,.0065,12,5))
    D['gauntlets']=(join(G),'steel')
    if boss:
        D.pop('emblem'); D={k:(m,{'steel':'steel_rust','mail':'mail_rust'}.get(t,t)) for k,(m,t) in D.items()}; P.sleeve=9; P.nk=nk; return P,D
    # spear through the left fist
    pts=np.array([J[f'finger{i}-2.L'][2] for i in range(2,6)]+[J[f'finger{i}-3.L'][3] for i in range(2,6)]); g=pts.mean(0)+(J['metacarpal2.L'][2]-pts.mean(0))*0.10 if 'metacarpal2.L' in J else pts.mean(0); r=.0135; tilt=np.array([.05,1,.02]); tilt/=np.linalg.norm(tilt); y0,y1=.01,2.02
    path=np.array([g+tilt*(y-g[1])/tilt[1] for y in np.linspace(y0,y1,60)]); D['shaft']=(tube(path,r*(1+.03*np.sin(np.linspace(0,40,60))),14),'wood'); e=path[-1]; R=body.rot(np.array([0,1.,0]),tilt)
    bl=lathe([(.0165,-.10),(.0175,-.095),(.0165,-.02),(.012,.0),(.010,.03),(.036,.085),(.034,.12),(.020,.21),(.0004,.31)],4,flat=.30); bl=bl; bl.v=bl.v@R.T+e; so=lathe([(.0165,-.11),(.018,-.105),(.0168,-.03),(.010,.03)],20); so.v=so.v@R.T+e; bt=lathe([(.0004,-.03),(.010,-.01),(.0155,.0),(.0155,.05)],16); bt.v=bt.v@R.T+path[0]; D['spearhead']=(join([bl,so,bt]),'steel')
    # heater shield slung on the back
    nx,ny=40,52; X=np.linspace(-1,1,nx); Y=np.linspace(0,1,ny); hw=.235; hh=.60; zb=tb.v[tb.torso&(tb.v[:,1]>nk_y-.40)&(tb.v[:,1]<nk_y-.05)][:,2].min()-.030; V=[]
    for yy in Y:
        wd=hw*(1 if yy<.38 else np.sqrt(max(0,1-((yy-.38)/.62)**2.0))*1.0); 
        for xx in X: V.append([xx*max(wd,.004),nk_y-.02-yy*hh,zb+.055*(xx*wd/hw)**2-.012])
    F=[[j*nx+i,j*nx+i+1,(j+1)*nx+i+1,(j+1)*nx+i] for j in range(ny-1) for i in range(nx-1)]; m=Mesh(V,F)
    if m.normals()[:,2].mean()>0: m.f=[x[::-1] for x in m.f]
    lp=max(m.loops(),key=len); D['shieldrim']=(join([tube(m.v[lp],.008,8,True),dome(np.array([0,nk_y-.24,zb-.016]),np.array([0,0,-1.]),.062,.040)]+[dome(m.v[i]*[.93,1,1]+[0,0,-.004],np.array([0,0,-1.]),.007,.005,10,4) for i in lp[::9]]),'steel'); D['shield']=(thick(m,.012),'shieldwood')
    # sword in its scabbard on the left hip
    h=np.array([tb.v[tb.torso&(np.abs(tb.v[:,1]-w)<.02)][:,0].max()+.018,w+.02,.03]); d=np.array([.16,-1,-.42]); d/=np.linalg.norm(d); R=body.rot(np.array([0,-1.,0]),d); sc=lathe([(.027,-.0),(.027,-.05),(.024,-.4),(.019,-.70),(.003,-.735)],24,flat=.36); sc.v=sc.v@R.T+h; D['scabbard']=(sc,'leather')
    hl=join([lathe([(.0125,.022),(.0145,.07),(.0125,.12)],16),lathe([(.003,.115),(.020,.125),(.024,.142),(.018,.158),(.003,.165)],18)]); cg=tube(np.array([[-.085,.004,0],[-.05,.012,0],[0,.014,0],[.05,.012,0],[.085,.004,0]]),[.006,.0075,.010,.0075,.006],10); 
    hl.v=hl.v@R.T+h; cg.v=cg.v@R.T+h; D['hilt']=(join([hl,cg]),'steel')
    P.sleeve=9; P.nk=nk; return P,D
def tear(m,amt,seed=1,holes=.0):
    """rag the edges of a garment, and wear a few holes in it"""
    L=[l for l in m.loops() if len(l)>12]; n=fbm(m.v,9,seed)+.5*fbm(m.v,26,seed+5); kill=np.zeros(len(m.v),bool); nk=max(L,key=lambda l:m.v[l][:,1].mean())
    for l in L:
        a=amt*(.18 if l is nk else 1.); d,_=cKDTree(m.v[l]).query(m.v); kill|=d<a*np.clip(.35+.9*n,0,1.4)
    if holes: kill|=(fbm(m.v,7,seed+9)>1-holes)&(m.v[:,1]<m.v[:,1].max()-.12)
    q=Mesh(m.v.copy(),[f for f in m.f if not any(kill[i] for i in f)])
    if hasattr(m,'torso'): q.torso=m.torso.copy()
    par=np.arange(len(q.v))
    def find(a):
        while par[a]!=a: par[a]=par[par[a]]; a=par[a]
        return a
    for f in q.f:
        for i in f[1:]: par[find(i)]=find(f[0])
    r=np.array([find(i) for i in range(len(q.v))]); c=np.bincount(r,minlength=len(q.v)); q.f=[f for f in q.f if c[r[f[0]]]>400]; t=getattr(q,'torso',None); u=q.compact()
    if t is not None: q.torso=t[u]
    L=[l for l in q.loops() if len(l)>8]; relax_near(q,L,7); return q
def hat(P,kind):
    b=P.V[P.bodyi][P.R['neck'][P.bodyi]>.9]; ey=(P.V[np.unique(P.h['F']['helper-l-eye'][...,0])]).mean(0); top=b[:,1].max(); hd=b[b[:,1]>ey[1]+.03]; cz=(hd[:,2].max()+hd[:,2].min())/2; rx=np.abs(hd[:,0]).max()+.012; rz=(hd[:,2].max()-hd[:,2].min())/2+.012; y0=ey[1]+.058; h=top-y0+.022; na,nr=96,46; V=[];F=[]
    brim=.115 if kind=='straw' else .085
    prof=[(np.sin(t*np.pi/2)**.8,np.cos(t*np.pi/2)**.55*h) for t in np.linspace(0,1,24)]+[(1+brim/rx*u,-.012*np.sin(u*np.pi)+(.020 if kind=='straw' else .012)*u*u) for u in np.linspace(.04,1,22)]
    for r,y in prof:
        for a in np.linspace(-np.pi,np.pi,na,endpoint=False):
            w=max(0,r-1); dent=-.022*np.exp(-((r-.25)/.3)**2)*(1 if kind!='straw' else .3) if r<1 else 0; V.append([np.sin(a)*rx*min(r,1)+np.sin(a)*rx*w,y0+y+dent+w*(.05*np.sin(2*a+.6)+.02*np.sin(3*a+1))*rx*1.0,cz+np.cos(a)*(rz*min(r,1)+rx*w)])
    F=[[j*na+(i+1)%na,j*na+i,(j+1)*na+i,(j+1)*na+(i+1)%na] for j in range(len(prof)-1) for i in range(na)]; m=Mesh(V,F)
    if m.normals()[:na*8,1].mean()<0: m.f=[f[::-1] for f in m.f]
    e=np.array(V[-na:]); bd=np.array(V[24*na:25*na])+[0,.012,0]; return join([thick(m,.004),tube(e,.004,6,True)]),tube(bd*[1.0,1,1],.008,8,True)
def villager(name):
    P=Person(name); J=P.J; hip=J['upperleg01.L'][2][1]; w=J['spine05'][2][1]; H=P.H; D={}; s=1.80
    if name=='dorran':
        tr=trousers(P,w+.02,1.62,.022); tu=tunic(P,hip+.03,w+.05,1.86,.24,.09,.074,.080,extra=(tr,),sl_off=.012,torso_off=.012); bt,so=boots(P,.50); ap=apron(tu,w+.045,hip-.20,.13,.17)
        D=dict(trousers=(tr,'trousers_brown'),tunic=(tu,'tunic_moss'),boots=(bt,'boots'),soles=(so,'soles'),apron=(thick(ap,.0018),'apron'),rope=(rope_belt(tu,w+.052,.0056,.02),'rope')); h,b=hat(P,'felt'); D['hat']=(h,'leather'); D['hatband']=(b,'trim_hero')
    if name=='hobb':
        tr=trousers(P,w+.02,1.60,.028); tu=tunic(P,hip+.03,w+.05,1.80,.20,.09,.074,.080,extra=(tr,),sl_off=.014,torso_off=.012); bt,so=boots(P,.55)
        D=dict(trousers=(tr,'trousers'),tunic=(tu,'tunic_tan'),boots=(bt,'boots'),soles=(so,'soles'),rope=(rope_belt(tu,w+.05),'rope')); h,b=hat(P,'straw'); D['hat']=(h,'straw'); D['hatband']=(b,'trim_hero')
    if name=='tamsin':
        tr=trousers(P,w+.02,1.70,.010); tu=tunic(P,hip+.03,w+.05,1.88,.17,.07,.070,.090,extra=(tr,),sl_off=.007,torso_off=.007); bt,so=boots(P,.26)
        D=dict(trousers=(tr,'trousers_brown'),tunic=(tu,'tunic_green'),boots=(bt,'boots'),soles=(so,'soles'),rope=(rope_belt(tu,w+.05,.0050,-.04),'rope'))
    if name=='wenna':
        tu=tunic(P,hip+.05,w+.075,1.90,.62,.16,.078,.045,frames=24,sl_off=.011,torso_off=.010); D=dict(dress=(tu,'nightdress'))
    if name in('dead1','dead2'):
        g=name=='dead2'; tr=trousers(P,w+.02,1.55,.022); tu=tunic(P,hip+.035,w+.05,1.45 if not g else 1.8,.20,.09,.080,.110,extra=(tr,),sl_off=.012,torso_off=.010)
        tu=tear(tu,.10,2+g,.13); tr=tear(tr,.12,7+g,.10); D=dict(trousers=(tr,'rags_dark'),tunic=(tu,'rags' if not g else 'rags_grey')); s=.95 if not g else 1.4
        if g: bt,so=boots(P,.55); D.update(boots=(bt,'boots'),soles=(so,'soles'))
        D['rope']=(rope_belt(tu,w+.05,.0055,.03),'rope')
    if name=='dead3':
        tu=tunic(P,hip+.05,w+.075,1.6,.62,.20,.082,.06,frames=26,sl_off=.011,torso_off=.010); tu=tear(tu,.17,4,.12); D=dict(dress=(tu,'shroud')); s=1.0
    if name in('dorran','hobb','tamsin','wenna'):
        q='dress' if 'dress' in D else 'tunic'; b=bands(tu,.0036)
        if b: D['trim']=(join(b),'trim_hero' if name!='wenna' else 'apron')
    for q in ('tunic','dress'):
        if q in D: D[q]=(thick(D[q][0],.0026),D[q][1])
    P.sleeve=s; P.nk=J['neck01'][2]; return P,D
def visible_body(P):
    """body faces that show: head, neck, neckline, hands, bare forearms"""
    b=P.piece('body'); r=b.reg; t=np.zeros(len(b.v))
    for s in ('.L','.R'):
        side=(b.v[:,0]>0)==(s=='.L'); t=np.where(side,np.clip(P.along(b.v,'upperarm01'+s,'lowerarm01'+s),0,1)+np.clip(P.along(b.v,'lowerarm01'+s,'wrist'+s),0,1),t)
    k=((r['arm']>.5)&(t>P.sleeve-.22))|(r['hand']>.3)|(r['neck']>.25)|((b.v[:,1]>P.nk[1]-.13*P.H/1.74)&(np.hypot(b.v[:,0],b.v[:,2]-P.nk[2])<.125*P.H/1.74)&(r['arm']<.3))
    if P.n.startswith('dead'): k|=(r['foot']>.3)|((r['leg']>.5)&(b.v[:,1]<.50*P.H/1.74))
    if P.n.startswith('dead'): k|=(b.v[:,1]>P.nk[1]-.45*P.H/1.74)&(r['leg']<.3)     # holes show skin
    if P.n=='wenna': k|=(r['foot']>.3)|((r['leg']>.5)&(b.v[:,1]<.42))
    return k
if __name__=='__main__':
    import pickle; bpy.ops.wm.read_factory_settings(use_empty=True); P,D=make(sys.argv[1]); pickle.dump({k:(m.v,m.f,t) for k,(m,t) in D.items()},open(f'base_d_{sys.argv[1]}.pkl','wb'))
