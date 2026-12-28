import sys; sys.path.insert(0,__import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from outfit import *
import ctypes, cv2
L=ctypes.CDLL(__import__('os').path.join(__import__('os').path.dirname(__import__('os').path.abspath(__file__)),'ras.so')); fp=lambda a:a.ctypes.data_as(ctypes.c_void_p)
def C(*c): c=np.array(c,float); return np.where(c>.04045,((c+.055)/1.055)**2.4,c/12.92).astype(np.float32)   # sRGB -> linear
SKIN=dict(hero=dict(base=C(.80,.60,.49),red=.55,age=.0,freck=.35,stub=0.,brow=C(.27,.165,.09),iris=C(.23,.13,.065)),
          guard=dict(base=C(.74,.54,.44),red=.9,age=1.,freck=.5,stub=.85,brow=C(.46,.43,.40),iris=C(.36,.24,.13)),
          lady=dict(base=C(.83,.67,.575),red=.6,age=.85,freck=.55,stub=0.,brow=C(.58,.56,.53),iris=C(.33,.22,.12)),
          child=dict(base=C(.86,.68,.575),red=.75,age=0.,freck=.5,stub=0.,brow=C(.24,.15,.085),iris=C(.26,.16,.08)))
SKIN.update(dorran=dict(base=C(.62,.44,.33),red=.45,age=.35,freck=.2,stub=.5,brow=C(.10,.07,.05),iris=C(.17,.10,.05)),
 hobb=dict(base=C(.78,.57,.46),red=1.05,age=1.,freck=.6,stub=0.,brow=C(.72,.70,.66),iris=C(.30,.30,.28)),
 tamsin=dict(base=C(.82,.62,.51),red=.55,age=.05,freck=1.1,stub=0.,brow=C(.40,.20,.10),iris=C(.22,.30,.16)),
 wenna=dict(base=C(.84,.70,.62),red=.8,age=.1,freck=.4,stub=0.,brow=C(.33,.20,.12),iris=C(.24,.26,.14)),
 dead1=dict(base=C(.52,.52,.43),red=.25,age=.9,freck=.8,stub=0.,brow=C(.25,.24,.21),iris=C(.62,.64,.55),dead=1.),
 dead2=dict(base=C(.47,.48,.44),red=.25,age=1.,freck=.8,stub=.5,brow=C(.25,.24,.21),iris=C(.62,.64,.55),dead=1.),
 dead3=dict(base=C(.56,.55,.48),red=.2,age=.8,freck=.7,stub=0.,brow=C(.3,.28,.25),iris=C(.62,.64,.55),dead=1.),
 warden=dict(base=C(.42,.43,.39),red=.2,age=1.,freck=.9,stub=.6,brow=C(.3,.29,.27),iris=C(.75,.55,.25),dead=1.2))
def mask(P,*names):
    o=np.zeros(len(P.V))
    for n in names:
        for s in ('l','r') if '*' in n else ('',):
            i,d=human.target(n.replace('*',s)); o[i]=np.maximum(o[i],np.linalg.norm(d,axis=1)/np.linalg.norm(d,axis=1).max())
    return o
def eye(P,s):
    p=P.V[np.unique(P.h['F'][f'helper-{s}-eye'][...,0])]; c=(p.max(0)+p.min(0))/2; return c,(p.max(0)-p.min(0))[1]/2
def skin(P,S=4096):
    n=P.n; K=SKIN[n]; F=P.h['F']['body']; k=P.H/1.74; tri=np.concatenate([F[:,[0,1,2]],F[:,[0,2,3]]]); eL,r=eye(P,'l'); eR,_=eye(P,'r'); hw=eL[0]
    A={'lip':mask(P,'mouth/mouth-lowerlip-volume-incr','mouth/mouth-upperlip-volume-incr'),'nose':mask(P,'nose/nose-volume-incr'),'cheek':mask(P,'cheek/*-cheek-volume-incr'),'ear':mask(P,'ears/*-ear-scale-incr'),'bag':mask(P,'eyes/*-eye-bag-incr'),'neck':P.R['neck'],'hand':P.R['hand']}
    names=list(A); at=np.concatenate([P.V]+[A[q][:,None] for q in names],1).astype(np.float32).copy(); na=at.shape[1]
    img=np.zeros((S*S,na),np.float32); cov=np.zeros(S*S,np.uint8); uv=P.h['vt'].astype(np.float32).copy()
    ti=tri[...,1].astype(np.int32).ravel().copy(); vi=tri[...,0].astype(np.int32).ravel().copy(); L.raster(S,len(tri),fp(uv),fp(ti),fp(vi),na,fp(at),fp(img),fp(cov))
    show=((img[:,3+names.index('neck')]>.02)|(img[:,3+names.index('hand')]>.02)|(P.n=='child')|(img[:,1]>P.J['neck01'][2][1]-.2)).astype(np.uint8)*(cov>0); show=show.astype(np.uint8).copy()
    p=img[:,:3].copy()/k; a={q:np.clip(img[:,3+i],0,1).copy() for i,q in enumerate(names)}; del img
    def fb(f,o=4,g=.5,s=0): r_=np.zeros(S*S,np.float32); L.fbm(ctypes.c_long(S*S),fp(p),fp(show),ctypes.c_float(f),o,ctypes.c_float(g),s,fp(r_)); return r_
    def ce(f,s): r_=np.zeros(S*S,np.float32); q=np.zeros(S*S,np.float32); L.cell(ctypes.c_long(S*S),fp(p),fp(show),ctypes.c_float(f),s,fp(r_),fp(q)); return r_,q
    e=eL/k; er=eR/k; x,y,z=p.T; ax=np.abs(x); sm=lambda v,l,h: np.clip((v-l)/(h-l),0,1)
    face=sm(z,e[2]-.055,e[2]-.02)*(a['neck']>.5); big=fb(28,4,.55,1); mid=fb(140,4,.6,5); fine=fb(900,3,.7,9)
    c=np.repeat(K['base'][None],S*S,0); c*=(1+.10*big+.07*mid+.05*fine)[:,None]
    red=np.clip(.75*a['nose']*sm(z,e[2],e[2]+.02)+.55*a['cheek']**1.2+.8*a['ear']+.25*a['bag']+.22*np.clip(big,0,1)+.5*a['hand']*np.clip(fb(60,3,.5,30)+.35,0,1),0,1.3)*K['red']
    c*=1-red[:,None]*np.array([.06,.30,.27],np.float32)
    ch=sm(-(y-(e[1]-.075)),0,.02)*face; c*=1-(.10*ch)[:,None]*np.array([.4,.8,.9],np.float32)
    lip=sm(a['lip'],.50,.80)*face*sm(ax,.040,.026); lc=K['base']*np.array([.80,.46,.44]); 
    if K['age']>.5: lc=K['base']*np.array([.80,.58,.55])
    c=c*(1-lip[:,None]*.85)+lc*(1+.12*mid+.1*fine)[:,None]*lip[:,None]*.85
    d,i=ce(330,40); fk=sm(d,.42,.18)*(i>.35)*np.clip(a['cheek']+a['nose']+.25*face,0,1)*(1 if n in('hero','child') else .5); c*=1-(fk*K['freck']*.45)[:,None]*np.array([.45,.75,.9],np.float32)
    if K['age']>.5:                                   # age spots, broken veins, darker creases
        d,i=ce(95,50); sp=sm(d+.12*mid,.40,.22)*(i>.62)*np.clip(face+a['hand'],0,1); c*=1-(sp*.35)[:,None]*np.array([.5,.8,.95],np.float32)
        v=sm(np.abs(fb(170,3,.5,60)),.05,.0)*np.clip(a['cheek']+a['nose'],0,1)*.35*K['red']; c*=1-v[:,None]*np.array([.12,.6,.55],np.float32)
    sock=np.exp(-(((ax-e[0])/.022)**2+((y-e[1]+.004)/.015)**2))*face; c*=1-(sock*(.16+.16*K['age']))[:,None]*np.array([.7,1.,.85],np.float32)
    # ---- relief (metres-ish units of 0.1 mm)
    d,i=ce(1050,70); pore=-sm(d,.45,.1)*(.5+.5*i)*(.35+.9*a['nose']+.6*a['cheek'])*face; h=pore*1.0+fb(1500,2,.6,75)*.35+mid*.5
    ln=fb(420,3,.6,80); h+=(-.7*np.exp(-(ln/.10)**2))*(.35+.65*K['age']+.5*a['hand'])
    h+=lip*(-1.6*np.exp(-((np.sin(x*1500+mid*1.5))/.35)**2)); 
    if K['age']>.3:
        w=0
        for j,dy in enumerate((.036,.045,.055,.064)): w=w+np.exp(-((y-e[1]-dy-.0035*np.sin(ax*60+j)-.0014*mid-.0022*big)/.0011)**2)*sm(ax,.062,.030)*(.7+.3*np.sin(x*90+j*2))
        h-=7*w*face; 
        th=np.arctan2(y-e[1]+.002,ax-e[0]-.017); rr=np.hypot(y-e[1]+.002,ax-e[0]-.017); cf=np.exp(-((np.sin(th*7.5+mid*.6))/.28)**2)*sm(rr,.002,.008)*sm(rr,.034,.016)*(np.abs(th)<1.2); h-=4.5*cf*face
        ub=np.exp(-((np.sin((np.hypot(ax-e[0],(y-e[1]+.002)*1.35))*900+mid))/.4)**2)*sock; h-=2.2*ub
        gl=np.exp(-((ax-.007-.0008*mid)/.0011)**2)*np.exp(-((y-e[1]-.018)/.010)**2); h-=8*gl*face*(1. if n=='guard' else .5)
        vl=np.exp(-((np.sin(x*1100+big))/.3)**2)*np.exp(-((y-(e[1]-.068))/.013)**2)*sm(ax,.028,.02); h-=2.*vl*face*(1.4 if n=='lady' else .5)
        nl=np.exp(-((np.sin(y*330+big*1.2+x*9))/.16)**2)*(a['neck']>.3)*sm(y,e[1]-.115,e[1]-.13); h-=2.6*nl; c*=1-(np.clip(w*face,0,1)*.16+.10*cf*face+.12*np.clip(nl,0,1))[:,None]*np.array([.7,1.,1.],np.float32)
    if K['stub']:
        jaw=np.clip(sm(y,e[1]-.046,e[1]-.060)*sm(y,e[1]-.150,e[1]-.125)+sm(y,e[1]-.02,e[1]-.05)*sm(ax,.05,.062),0,1)*(1-lip)*sm(z,e[2]-.085,e[2]-.06)*(a['neck']>.4); d,i=ce(1250,90); s_=sm(d,.42,.2)*(i>-.55)*jaw; g=np.where(i>.2,.62,.16)[:,None]
        c=c*(1-(.16*jaw)[:,None])*(1-s_[:,None]*K['stub']*.6)+g*s_[:,None]*K['stub']*.32; h+=2.2*s_
    if n in HAIRC:                                   # hair-coloured scalp under the strands
        sc=scalp(P,p*k)[0]; sc=np.clip(sc/.006+.5+.5*mid,0,1)*(a['ear']<.25)*(a['neck']>.5); c=c*(1-.86*sc[:,None])+HAIRC[n]*.55*.86*sc[:,None]
    if K.get('dead'):
        q=K['dead']; bl=np.clip(fb(34,4,.6,120)-.15,0,1)*q; vn=sm(np.abs(fb(95,4,.55,130)),.045,.0)*np.clip(.4+big,0,1); c*=1-(bl*.62)[:,None]*np.array([.75,1.,.85],np.float32); c*=1-(vn*.42*q)[:,None]*np.array([1.,.8,.55],np.float32)
        d,i=ce(42,140); wd=sm(d+.18*mid,.33,.20)*(i>.72); c=c*(1-wd[:,None]*.9)+np.array([.075,.012,.010],np.float32)*(1+.5*mid)[:,None]*wd[:,None]*.9; h-=5*wd*(1+.6*fine)
        sk=np.exp(-(((ax-e[0])/.026)**2+((y-e[1])/.019)**2))*face; c*=1-(sk*.62)[:,None]; mth=np.exp(-((ax/.030)**2+((y-e[1]+.068)/.012)**2))*face; c*=1-(mth*.55)[:,None]*np.array([.7,1.,1.],np.float32); c*=1-(np.clip(a['hand'],0,1)*.35)[:,None]; c*=(1+.25*fb(9,3,.5,150))[:,None]
    ro=np.clip(.52-.10*a['nose']*face-.05*sm(ax,.02,.0)*face-.16*lip+.05*mid+.04*fine+.05*K['age']+.08*(1-face),.25,.8)
    s3=lambda q: q.reshape(S,S,-1); H=s3(h)[...,0]; M=(show.reshape(S,S)>0)
    H=cv2.GaussianBlur(H.astype(np.float32),(0,0),.7); kx=.42; gx=cv2.Sobel(H,cv2.CV_32F,1,0,scale=.125*kx); gy=cv2.Sobel(H,cv2.CV_32F,0,1,scale=.125*kx); z_=1/np.sqrt(gx*gx+gy*gy+1); N=np.dstack([-gx*z_,gy*z_,z_])*.5+.5; N[~M]=(.5,.5,1)
    c=np.clip(c,0,1); srgb=np.where(c>.0031308,1.055*np.maximum(c,1e-6)**(1/2.4)-.055,c*12.92); cc=s3(srgb); cc[~M]=cc[M].mean(0) if M.any() else .6
    cv2.imwrite(f'out/{n}_skin_a.jpg',(cc[...,::-1]*255).astype(np.uint8),[1,94]); cv2.imwrite(f'out/{n}_skin_n.jpg',(np.clip(N[...,::-1],0,1)*255).astype(np.uint8),[1,95]); R=(s3(ro)[...,0]*255).astype(np.uint8); cv2.imwrite(f'out/{n}_skin_r.jpg',cv2.merge([np.zeros_like(R),R,np.full_like(R,255)]),[1,92])
# ------------------------------------------------------------------ eyes
def eyeball(P,s):
    c,r=eye(P,s); r*=.985; nu,nv=48,32; V=[];F=[];U=[]
    for j in range(nv+1):
        th=np.pi*j/nv; th=th**1.0; rr=r*(1+.055*max(0,1-(th/.52)**2)**1.)
        for i in range(nu): a=2*np.pi*i/nu; V.append(c+rr*np.array([np.sin(th)*np.cos(a),np.sin(th)*np.sin(a),np.cos(th)])); q=.5*th/np.pi; U.append([.5+q*np.cos(a),.5+q*np.sin(a)])
    for j in range(nv):
        for i in range(nu): a,b=j*nu+i,j*nu+(i+1)%nu; F.append([a,a+nu,b+nu,b])
    m=Mesh(V,F); m.uv=np.array(U); return m
def eyetex(n,S=1024):
    y,x=np.mgrid[0:S,0:S]; x=(x+.5)/S*2-1; y=1-(y+.5)/S*2; th=np.hypot(x,y)*np.pi; a=np.arctan2(y,x); r=np.random.default_rng(1); q=th/.505
    fib=sum(np.sin(a*k+r.uniform(0,6)+q*r.uniform(-2,2))/k**.45 for k in (17,29,41,59,83,113,151)); fib/=np.abs(fib).max(); ir=SKIN[n]['iris']
    col=ir[None,None]*(1.15+.75*fib+.5*np.exp(-((q-.52)/.13)**2))[...,None]*np.array([1,1,1])+ir*np.array([.55,.35,.1])*np.exp(-((q-.5)/.12)**2)[...,None]; col*=(1-.75*np.clip((q-.80)/.2,0,1)**1.5)[...,None]; col*=np.clip((q-.36)/.05,0,1)[...,None]
    sw=np.array([.72,.66,.62])*(1-.25*np.clip((th-.6)/1.0,0,1))[...,None]*np.array([1,.94,.92]); vein=np.zeros((S,S),np.float32)
    for _ in range(46):
        t=r.uniform(0,6.28); R=1.25
        while R>.75: p=[int((.5+.5*R/np.pi*np.cos(t))*S),int((.5-.5*R/np.pi*np.sin(t))*S)]; R-=.05; t+=r.normal(0,.05); cv2.line(vein,p,[int((.5+.5*R/np.pi*np.cos(t))*S),int((.5-.5*R/np.pi*np.sin(t))*S)],float(.6*(R-.65)),1,cv2.LINE_AA)
    sw=sw*(1-vein[...,None]*np.array([.15,.75,.7])); e=np.clip((q-.95)/.10,0,1)[...,None]; o=col*(1-e)+sw*e; o=np.clip(o,0,1)**(1/2.2); cv2.imwrite(f'out/{n}_eye_a.png',(o[...,::-1]*255).astype(np.uint8))
# ------------------------------------------------------------------ hair
HAIRC=dict(hero=C(.50,.305,.165),lady=C(.70,.69,.67),child=C(.44,.29,.175),guard=C(.45,.44,.42),dorran=C(.13,.095,.07),hobb=C(.74,.72,.68),tamsin=C(.55,.24,.11),wenna=C(.42,.26,.16),dead1=C(.24,.22,.19),dead2=C(.3,.29,.27),dead3=C(.33,.31,.27),warden=C(.3,.29,.27))
LITE=False
def scalp(P,p):
    """signed 'inside the hairline' distance for points p"""
    k=P.H/1.74; eL,_=eye(P,'l'); ear=P.V[np.nonzero(mask(P,'ears/*-ear-scale-incr')>.5)[0]]; ec=ear.mean(0); hk=(P.V[P.bodyi][:,1].max()-eL[1])/.115; cz=ec[2]+.0*k; az=np.abs(np.degrees(np.arctan2(np.abs(p[:,0]),p[:,2]-cz))); eb=ear[:,1].min(); et=ear[:,1].max()
    fr={'hero':.060,'child':.058,'lady':.062,'guard':.066,'dead1':.075,'dead2':.085}.get(P.n,.060)*hk
    Y=np.interp(az,[0,25,42,52,62,75,90,104,125,180],[eL[1]+fr,eL[1]+fr*.97,eL[1]+fr*.80,eL[1]+fr*.45,eL[1]+.018*hk,eL[1]-.012*hk,et+.002,et-.012*hk,eb+.004*hk,eb-.012*hk]); return p[:,1]-Y,az
def ribbons(X,w,out,seed=0,roll=.5):
    if LITE: w=w*3.2
    """X [N,K,3] strands -> flat ribbons; w [N,K] widths; out [N,K,3] facing"""
    r=np.random.default_rng(seed); N,K,_=X.shape; T=np.gradient(X,axis=1); T/=np.linalg.norm(T,axis=2,keepdims=True)+1e-9; S=np.cross(T,out); S/=np.linalg.norm(S,axis=2,keepdims=True)+1e-9; B=np.cross(S,T); a=r.normal(0,roll,(N,1,1)); S=S*np.cos(a)+B*np.sin(a)
    V=np.stack([X-S*w[...,None]/2,X+S*w[...,None]/2],2).reshape(-1,3); i=np.arange(N*K).reshape(N,K); a,b=i[:,:-1].ravel(),i[:,1:].ravel(); F=np.stack([a*2,a*2+1,b*2+1,b*2],1); u=np.repeat(r.random(N),K*2); v=np.tile(np.repeat(np.linspace(0,1,K),2),N); m=Mesh.__new__(Mesh); m.v=V; m.f=F.tolist(); m.uv=np.stack([.02+.96*u,1-v],1); nn=np.repeat((out*.75+B*.25)[:,:,None],2,2).reshape(-1,3); m.nr=nn/(np.linalg.norm(nn,axis=1,keepdims=True)+1e-9); return m
class Scalp:
    def __init__(s,P):
        b=P.piece('body'); b.f=[a for a in b.f if min(b.reg['neck'][i] for i in a)>.5]; b.compact(); b.subdiv(2); s.m=b; s.nr=b.normals(); s.t=cKDTree(b.v); s.P=P; s.c=np.array([0,eye(P,'l')[0][1]+.02,b.v[:,2].mean()]); s.d,s.az=scalp(P,b.v); ear=P.V[np.nonzero(mask(P,'ears/*-ear-scale-incr')>.35)[0]]; s.ear=cKDTree(ear)
    def roots(s,n,margin=0.,seed=1):
        r=np.random.default_rng(seed); f=np.array(s.m.f); d=s.d[f].min(1); near,_=s.ear.query(s.m.v[f].mean(1)); f=f[(d>margin)&(near>.006)]; p=s.m.v[f]; ar=np.linalg.norm(np.cross(p[:,2]-p[:,0],p[:,3]-p[:,1]),axis=1); i=r.choice(len(f),n,p=ar/ar.sum()); a,b=r.random((2,n,1)); q=p[i]; X=(q[:,0]*(1-a)+q[:,1]*a)*(1-b)+(q[:,3]*(1-a)+q[:,2]*a)*b; return X,s.nrm(X)
    def nrm(s,X): d,j=s.t.query(X,k=4); n=s.nr[j].mean(1); return n/np.linalg.norm(n,axis=1,keepdims=True)
    def lift(s,X,h):
        """push points to at least h above the skin"""
        q=X.reshape(-1,3); h=np.broadcast_to(h,X.shape[:2]).ravel(); d,j=s.t.query(q); g=((q-s.m.v[j])*s.nr[j]).sum(1); k=(g<h)&(d<.05); q=q.copy(); q[k]+=s.nr[j][k]*(h-g)[k][:,None]; return q.reshape(X.shape),s.nr[j].reshape(X.shape)
    def surf(s,X,h): d,j=s.t.query(X,k=3); w=1/(d+1e-4); w/=w.sum(1,keepdims=True); n=(s.nr[j]*w[...,None]).sum(1); n/=np.linalg.norm(n,axis=1,keepdims=True); b=(s.m.v[j]*w[...,None]).sum(1); g=((X-b)*n).sum(1); return X+n*(np.asarray(h)-g)[:,None],n
def tidy(X,it=1):
    for _ in range(it): X[:,1:-1]=X[:,1:-1]*.5+(X[:,:-2]+X[:,2:])*.25
    return X
def hair(P,n=24000):
    if P.n not in('hero','lady','child'): return hair2(P)
    if LITE: n=int(n*(.21 if P.n=='hero' else .13))
    s=Scalp(P); r=np.random.default_rng(5); k=P.H/1.74 if P.n!='child' else .92; X,N=s.roots(n); _,az=scalp(P,X); top=np.clip((X[:,1]-s.c[1]-.035)/.05,0,1); K=8; t=np.linspace(0,1,K)[None,:,None]
    if P.n=='hero':      # thick, layered, lying down: swept across the brow, locks before the ears, down to the nape
        K=14; t=np.linspace(0,1,K); nc=300; f=P.fine(); bt=P.piece('body'); bn=bt.normals(); bv=np.concatenate([bt.v,f.v]); nn=np.concatenate([bn,f.nr]); tr=cKDTree(bv); e0=eye(P,'l')[0]; ey=s.ear.data.mean(0); topy=s.m.v[:,1].max(); crown=s.surf(np.array([[-.010,topy,s.c[2]-.038]]),.0)[0][0]
        Cn,_=s.roots(nc,seed=9); _,j2=cKDTree(Cn).query(X,k=3); j=j2[np.arange(n),np.where(r.random(n)<.9,0,r.integers(0,3,n))]
        def length(q):
            _,a=scalp(P,q); up=np.clip((q[:,1]-(e0[1]+.052*k))/(.045*k),0,1); return k*(np.interp(a,[0,35,58,72,88,110,140,180],[.086,.090,.094,.080,.060,.058,.052,.044])*(1-up)+np.interp(a,[0,50,90,180],[.108,.108,.100,.104])*up)
        def trace(p,l,h1,cv):
            q=s.surf(p,.0008)[0]; o=[q]; ns=[s.nrm(p)]; _,a0=scalp(P,p); fr=np.clip((66-a0)/22,0,1)[:,None]; bk_=np.clip((a0-100)/35,0,1)[:,None]; sx=np.sign(p[:,0]+1e-6)[:,None]; low=np.clip((ey[1]+.025*k-p[:,1])/(.05*k),0,1)[:,None]
            for i in range(1,K):
                u=i/(K-1); st=(l/(K-1))[:,None]; rad=q-crown; rad=rad/(np.linalg.norm(rad,axis=1,keepdims=True)+1e-6); g=np.array([[0,-1.,0]]); hi=np.clip((q[:,1]-ey[1]-.012*k)/(.075*k),0,1)[:,None]
                sweep=np.concatenate([.95+0*sx,-.12-.75*u+0*sx,.55-.55*u+0*sx],1)            # fringe: forward off the parting, then over to his left and down
                side=np.concatenate([sx*.18,-1+0*sx,(.16-.22*np.clip((a0-70)/30,0,1))[:,None]],1); rear=np.concatenate([.10*sx,-1+0*sx,-.10-.55*np.clip(u-.62,0,1)*2.2+0*sx],1)
                fall=side*(1-bk_)+rear*bk_; d=(rad*.75+g*.35)*hi+fall*(1-hi); d=d*(1-fr)+(sweep*(.55+.45*hi)+fall*.35*(1-hi))*fr
                d=d+np.stack([cv[:,0]*np.sin(u*3.2+cv[:,1]*3),0*cv[:,0],cv[:,1]*np.cos(u*2.7+cv[:,0]*3)],1)*.26; nr=ns[-1]; d=d-nr*np.minimum((d*nr).sum(1,keepdims=True),0); d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9; q=q+d*st
                dd,jj=tr.query(q,k=3); w=1/(dd+1e-4); w/=w.sum(1,keepdims=True); b=(bv[jj]*w[...,None]).sum(1); m=(nn[jj]*w[...,None]).sum(1); m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9; gg=((q-b)*m).sum(1)
                h=k*(np.sin(np.pi*min(u*1.15,1)**.7*.62)*(.007+.017*h1)*(.55+.45*hi[:,0]+.25*fr[:,0])*(1-.45*low[:,0])+.0015); k_=gg<h; q[k_]+=m[k_]*(h-gg)[k_][:,None]; far=gg>h+.004; q[far]-=m[far]*((gg-h-.004)*.30*hi[:,0])[far][:,None]; near=np.clip(1-(gg-h)/.03,0,1)[:,None]; o.append(q.copy()); ns.append(m*near+nr*(1-near))
            return np.stack(o,1),np.stack(ns,1)
        lc=length(Cn)*r.uniform(.80,1.16,nc); hc=r.random(nc); cw=r.normal(0,.55,(nc,2)); CC,_=trace(Cn,lc,hc,cw); h1=np.clip(hc[j]*.65+r.random(n)*.35,0,1); Z,O=trace(X,lc[j]*r.uniform(.72,1.03,n),h1,cw[j]+r.normal(0,.10,(n,2)))
        w=(t**1.25*.86)[None,:,None]; Z=Z*(1-w)+CC[j]*w; Z+=r.normal(0,.0011,(n,1,3))*t[None,:,None]; loose=r.random(n)<.05; Z[loose]+=(r.normal(0,.010,(n,1,3))*t[None,:,None]**1.4)[loose]
        # keep it out of his eyes: a strand that would cross them is cut shorter
        x=Z[...,0]; bad=(np.abs(x)<.052*k)&(Z[...,1]<e0[1]+(.016*k)+np.clip(.020*k-np.abs(x)*.35,0,1))&(Z[...,2]>e0[2]-.03*k); first=np.where(bad.any(1),bad.argmax(1),K).astype(float); fr_=np.clip((first-1)/(K-1),.15,1)*np.where(bad.any(1),r.uniform(.86,1,n),1); ti=t[None]*fr_[:,None]*(K-1); i0=np.minimum(ti.astype(int),K-2); fz=(ti-i0)[...,None]; ar=np.arange(n)[:,None]; Z=Z[ar,i0]*(1-fz)+Z[ar,i0+1]*fz; O=O[ar,i0]
        Z=tidy(Z,5); O=O/(np.linalg.norm(O,axis=2,keepdims=True)+1e-9); wd=np.interp(t,[0,.6,1],[.00095,.00085,.00018])[None]*r.uniform(.75,1.25,(n,1)); return ribbons(Z,wd,O,2,.42)
    if P.n=='child':
        crown=s.surf(np.array([[.012,s.m.v[:,1].max(),s.c[2]-.035]]),.0)[0][0]; nc=420; Cn,_=s.roots(nc,seed=4); _,j=cKDTree(Cn).query(X); K=9; _,ca=scalp(P,Cn); LL=np.interp(ca,[0,30,55,90,180],[.036,.037,.040,.036,.026])*r.uniform(.8,1.12,nc)
        def flow(p):
            d=p-crown; d-=0; a=np.array([.12,0,0]); d=d+np.cross(d,[0,.25,0]); d[:,1]-=.02; return d/np.linalg.norm(d,axis=1,keepdims=True)
        def trace(p,l,K,h0,h1):
            o=[s.surf(p,.001)[0]]; ns=[s.nrm(p)]
            for i in range(1,K):
                q=o[-1]; n_=ns[-1]; d=flow(q); d-=n_*(d*n_).sum(1,keepdims=True); d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9; q=q+d*(l/(K-1))[:,None]; h=h0+(h1-h0)*i/(K-1); under=scalp(P,q)[0]<0; q2,n_=s.surf(q,np.broadcast_to(h,len(q)).copy()); q2=np.where(under[:,None],q+[0,-.002,0]+n_*.0,q2); o.append(q2); ns.append(n_)
            return np.stack(o,1),np.stack(ns,1)
        CC,_=trace(Cn,LL,K,.004,.009); l=LL[j]*r.uniform(.8,1.05,len(X)); Z,O=trace(X,l,K,.003,.008+.004*r.random(len(X))); w=np.linspace(0,1,K)[None,:,None]**1.3*.78; Z=Z*(1-w)+CC[j]*w; Z+=r.normal(0,.0012,(len(X),1,3))*np.linspace(0,1,K)[None,:,None]; Z,O=s.lift(Z,.0025); Z=tidy(Z,1)
        wd=np.interp(np.linspace(0,1,K),[0,.6,1],[.0009,.0008,.00018])[None]*r.uniform(.75,1.25,(len(X),1)); return ribbons(Z,wd,O,2,.45)
    if P.n=='lady':
        bun=s.surf(np.array([[0,s.m.v[:,1].max()-.004,s.c[2]-.058]]),.0)[0][0]; K=13; o=[]; ns=[]; p=X.copy(); target=bun+r.normal(0,.010,(len(X),3))*[1,.4,1]; t=np.linspace(0,1,K); strand=r.random(len(X)); part=np.sign(X[:,0]+r.normal(0,.002,len(X)))
        for i in range(K):
            q=X*(1-t[i])+target*t[i]; q[:,0]+=part*np.sin(np.pi*t[i])*.012*np.clip(1-az/70,0,1); q[:,1]-=np.sin(np.pi*t[i])*.006*np.clip(1-az/70,0,1); h=.001+.0065*np.sin(np.pi*min(t[i]*1.0,1)*.8)*(.35+.65*strand)+.0011*np.sin(az*1.3+4*strand); q,n_=s.surf(s.surf(q,h)[0],h); o.append(q); ns.append(n_)
        Z=tidy(np.stack(o,1),2); O=np.stack(ns,1); wd=np.interp(t,[0,.9,1],[.0007,.0008,.0005])[None]*r.uniform(.75,1.25,(len(X),1)); A=ribbons(Z,wd,O,2,.4)
        c=bun+s.nrm(bun[None])[0]*.020; M=7000 if not LITE else 900; ax=s.nrm(bun[None])[0]; e1=np.cross(ax,[1,0,0]); e1/=np.linalg.norm(e1); e2=np.cross(ax,e1); a0=r.uniform(0,2*np.pi,M); le=r.uniform(1.2,2.6,M); la=np.arcsin(r.uniform(-.35,.96,M)); dl=r.normal(.28,.12,M); tt=np.linspace(0,1,9)[None]; a=a0[:,None]+le[:,None]*tt; b=np.clip(la[:,None]+dl[:,None]*(tt-.5)*2,-1.2,1.5); R=.030*(1+.05*np.sin(a*3+b*5))+r.normal(0,.0009,(M,1)); O2=(np.cos(b)*np.cos(a))[...,None]*e1+(np.cos(b)*np.sin(a))[...,None]*e2+(np.sin(b)*.78)[...,None]*ax; Bn=ribbons(c+O2*R[...,None],np.full((M,9),.0009),O2,3,.3)
        fl=r.integers(0,len(X),110); q=X[fl]; g=np.linspace(0,1,8)[None,:,None]; wis=q[:,None]+s.nrm(q)[:,None]*(.004+.007*g)+r.normal(0,.35,(110,1,3))*g*.03+np.array([0,.012,-.02])*g; W=ribbons(wis,np.full((110,8),.0004),np.repeat(s.nrm(q)[:,None],8,1),4)
        return merge([A,Bn,W])
def hair2(P):
    """long hair hanging over the shoulders, short cropped hair, or the thin strands left on the dead"""
    s=Scalp(P); r=np.random.default_rng(11); long=P.n in('tamsin','wenna','dead1','dead3'); dead=P.n.startswith('dead') or P.n=='warden'
    n=int(dict(dorran=15000,hobb=8000,tamsin=11000,wenna=11000,dead1=1500,dead2=500,dead3=2600,warden=400)[P.n]*(.16 if LITE else 1)); X,N=s.roots(n,seed=2); _,az=scalp(P,X); k=P.H/1.74; crown=s.surf(np.array([[.004,s.m.v[:,1].max(),s.c[2]-.030]]),.0)[0][0]
    if long:
        L=dict(tamsin=.40,wenna=.44,dead1=.20,dead3=.34)[P.n]*k; K=16; f=P.fine(); bt=P.piece('body'); bn=bt.normals(); bv=np.concatenate([bt.v,f.v]); nn=np.concatenate([bn,f.nr]); tr=cKDTree(bv); nc=int(320 if not dead else 70); ear=s.ear.data.mean(0); ey=ear[1]
        Cn,_=s.roots(nc,seed=4); _,j=cKDTree(Cn).query(X); lc=L*r.uniform(.82,1.1,nc); cw=r.uniform(-1,1,(nc,2))
        def trace(p,l,h1,side,cv):
            q=s.surf(p,.001)[0]; o=[q]; ns=[s.nrm(p)]; sx=np.where(np.abs(p[:,0])<.004,np.where(side>0,1,-1),np.sign(p[:,0]))
            for i in range(1,K):
                st=(l/(K-1))[:,None]*(1. if i>1 else .6); off_=np.clip(tr.query(q)[0]/.022,0,1)[:,None]; hi=np.clip((q[:,1]-ey-.01)/.06,0,1)[:,None]*(1-off_*.85); d=np.stack([sx*.48,-.80+0*sx,-.50+0*sx],1)*hi+np.stack([cv[:,0]*.10*np.sin(i*.8),-1+0*sx,-.05+cv[:,1]*.10*np.cos(i*.7)],1)*(1-hi); nr=ns[-1]; d=d-nr*np.minimum((d*nr).sum(1,keepdims=True),0); d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9; q=q+d*st
                dd,jj=tr.query(q,k=3); w=1/(dd+1e-4); w/=w.sum(1,keepdims=True); b=(bv[jj]*w[...,None]).sum(1); m=(nn[jj]*w[...,None]).sum(1); m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9; g=((q-b)*m).sum(1); h=np.where(hi[:,0]>.5,.004+.004*h1,.010+.012*h1); k_=(g<h); q[k_]+=m[k_]*(h-g)[k_][:,None]; near=np.clip(1-(g-h)/.03,0,1)[:,None]; o.append(q.copy()); ns.append(m*near+np.array([0,0,-1.])*(1-near))
            return np.stack(o,1),np.stack(ns,1)
        CC,_=trace(Cn,lc,np.full(nc,.6),r.uniform(-1,1,nc),cw); Z,O=trace(X,lc[j]*r.uniform(.8,1.05,n),r.random(n),r.uniform(-1,1,n),cw[j]); t=np.linspace(0,1,K); w=(t**1.4*.62)[None,:,None]; Z=Z*(1-w)+CC[j]*w; Z+=r.normal(0,.0016 if not dead else .004,(n,1,3))*t[None,:,None]; Z=tidy(Z,2); O=O/(np.linalg.norm(O,axis=2,keepdims=True)+1e-9)
        e0=eye(P,'l')[0]; fc=(np.abs(Z[...,0])<.050*k)&(Z[...,1]<e0[1]+.035*k)&(Z[...,2]>e0[2]-.035*k); ok=~fc.any(1) if not dead else r.random(n)>.6*fc.any(1); Z=Z[ok]; O=O[ok]; n=len(Z)
        wd=np.interp(t,[0,.7,1],[.0011,.0011,.0003])[None]*r.uniform(.75,1.3,(n,1)); return ribbons(Z,wd,O,2,.45)
    K=7; L=dict(dorran=.034,hobb=.030,dead2=.030,warden=.03)[P.n]*k; nc=300; Cn,_=s.roots(nc,seed=4); _,j=cKDTree(Cn).query(X); l=L*r.uniform(.7,1.15,n)
    q=s.surf(X,.001)[0]; o=[q]; ns=[N]
    for i in range(1,K):
        d=q-crown; d[:,1]-=.03; d/=np.linalg.norm(d,axis=1,keepdims=True); d+=.35*np.stack([np.sin(j*1.7),np.cos(j*2.9),np.sin(j*.7)],1); nr=ns[-1]; d-=nr*(d*nr).sum(1,keepdims=True); d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9; q=q+d*(l/(K-1))[:,None]; q,m=s.surf(q,.0015+.009*(i/(K-1))**.8*(.5+r.random(n)*.6)); o.append(q); ns.append(m)
    Z=np.stack(o,1); O=np.stack(ns,1); wd=np.interp(np.linspace(0,1,K),[0,.6,1],[.0009,.0008,.0002])[None]*r.uniform(.75,1.25,(n,1)); return ribbons(tidy(Z,1),wd,O,2,.45)
def beard(P):
    s=Scalp(P); r=np.random.default_rng(21); k=(P.V[P.bodyi][:,1].max()-eye(P,'l')[0][1])/.115; e=eye(P,'l')[0]; f=np.array(s.m.f); c=s.m.v[f].mean(1); ax=np.abs(c[:,0]); y=(c[:,1]-e[1])/k; axx=ax/k; z=(c[:,2]-e[2])/k
    lip=mask(P,'mouth/mouth-lowerlip-volume-incr','mouth/mouth-upperlip-volume-incr'); lp=P.V[lip>.55]; d,_=cKDTree(lp).query(c)
    g=(y<-.052+np.clip(axx-.030,0,1)*1.35)&(y>-.150)&(z>-.095)&(d>.0035*k); f=f[g]; p=s.m.v[f]; ar=np.linalg.norm(np.cross(p[:,2]-p[:,0],p[:,3]-p[:,1]),axis=1); n=int(dict(dorran=9000,hobb=9000)[P.n]*(.16 if LITE else 1)); i=r.choice(len(f),n,p=ar/ar.sum()); a,b=r.random((2,n,1)); q=p[i]; X=(q[:,0]*(1-a)+q[:,1]*a)*(1-b)+(q[:,3]*(1-a)+q[:,2]*a)*b; N=s.nrm(X)
    yy=(X[:,1]-e[1])/k; L=dict(dorran=.020,hobb=.058)[P.n]*k*np.interp(yy,[-.15,-.11,-.08,-.05,0],[.75,1.,.8,.45,.25])*r.uniform(.7,1.15,n); K=7; t=np.linspace(0,1,K)[None,:,None]; nc=160; j0=r.choice(n,nc); _,j=cKDTree(X[j0]).query(X); D=N*.55+np.stack([-X[:,0]*4.,-1.0+0*yy,.12+0*yy],1); D/=np.linalg.norm(D,axis=1,keepdims=True); Z=X[:,None]+D[:,None]*L[:,None,None]*t; cl=X[j0][j][:,None]+D[j0][j][:,None]*L[j0][j][:,None,None]*t; w=t**1.3*.6; Z=Z*(1-w)+cl*w; Z+=N[:,None]*np.sin(t*np.pi)*.12*L[:,None,None]; Z[...,1]-=.15*L[:,None]*t[...,0]**2; Z,O=s.lift(Z,.0015+.004*t[...,0]); wd=np.interp(t[...,0],[0,.6,1],[.0007,.0007,.0002])*r.uniform(.75,1.25,(n,1)); return ribbons(tidy(Z,1),wd,O,2,.6)
def merge(ms):
    m=join(ms); m.uv=np.concatenate([q.uv for q in ms]); 
    if all(hasattr(q,'nr') for q in ms): m.nr=np.concatenate([q.nr for q in ms])
    return m
def brows_lashes(P):
    s=Scalp(P); r=np.random.default_rng(8); out=[]; k=(P.V[P.bodyi][:,1].max()-eye(P,'l')[0][1])/.115; old=P.n in('guard','lady'); thick_=dict(dorran=1.3,hobb=1.5,tamsin=.75,wenna=.75,dead1=1.,dead2=1.,dead3=.8,warden=1.,hero=.95,guard=1.35,lady=.7,child=.7)[P.n]; Lb=dict(dorran=.010,hobb=.015,tamsin=.0085,wenna=.0085,dead1=.009,dead2=.009,dead3=.008,warden=.009,hero=.0095,guard=.014,lady=.0085,child=.0075)[P.n]*k; n=int((.45 if LITE else 1)*dict(dorran=520,hobb=520,tamsin=360,wenna=340,dead1=140,dead2=120,dead3=100,warden=120,hero=430,guard=520,lady=300,child=420)[P.n])
    for q,sx in (('l',1),('r',-1)):
        c,R=eye(P,q); u=r.beta(1.1,1.25,n); wv=r.normal(0,1,n)*.42; hb=dict(dorran=.0175,hobb=.0180,tamsin=.0195,wenna=.0200,dead1=.0180,dead2=.0170,dead3=.0190,warden=.0170,hero=.0165,guard=.0165,lady=.0205,child=.0195)[P.n]*k; ang=dict(dorran=.002,hobb=.001,tamsin=.004,wenna=-.001,dead1=-.001,dead2=.002,dead3=-.001,warden=.004,hero=.0030,guard=.0058,lady=.001,child=.0005)[P.n]*k
        x=sx*(abs(c[0])-.0165*k+u*.042*k); y=c[1]+hb+ang*(u*2-1)+.0052*k*np.sin(np.clip(u*1.25,0,1)*np.pi*.92)*(.7 if not old else 1)+wv*.0062*k*thick_*np.interp(u,[0,.15,.6,1],[.55,1,.8,.18]); X=np.stack([x,y,np.full(n,c[2]+.05)],1)
        # project along -z onto the face
        v=s.m.v; tt=cKDTree(v[v[:,2]>c[2]-.02][:,:2]); vv=v[v[:,2]>c[2]-.02]; nn=s.nr[v[:,2]>c[2]-.02]; d,j=tt.query(X[:,:2],k=4); w=1/(d+1e-4); w/=w.sum(1,keepdims=True); X[:,2]=(vv[j][...,2]*w).sum(1); N=(nn[j]*w[...,None]).sum(1); N/=np.linalg.norm(N,axis=1,keepdims=True)
        D=np.stack([sx*np.interp(u,[0,.25,1],[.35,.9,1.]),np.interp(u,[0,.25,.6,1],[1.,.45,.05,-.35])-wv*.5,np.zeros(n)],1)+r.normal(0,.16+.1*old,(n,3)); D-=N*(D*N).sum(1,keepdims=True); D/=np.linalg.norm(D,axis=1,keepdims=True); t=np.linspace(0,1,5)[None,:,None]; l=(Lb*r.uniform(.6,1.15,n)*np.interp(u,[0,.2,1],[.75,1,.8]))[:,None,None]; Z=X[:,None]+D[:,None]*l*t+N[:,None]*(.0002+.10*l*t*(1.6-t)*(2.0 if P.n=='guard' else 1)); out.append(ribbons(Z,np.interp(t[...,0],[0,.5,1],[.00026,.00024,.00006])*np.ones((n,1))*k,np.repeat(N[:,None],5,1),1,.5))
        for grp,ln,cv,cnt in ((1,.0082,.55,150),(2,.0048,-.35,90)):
            g=P.h['F'].get(f'helper-{q}-eyelashes-{grp}'); 
            if g is None: continue
            f=g[...,0]; p=P.V; roots=[]
            for a in f:
                d=np.linalg.norm(p[a]-c,axis=1); o=np.argsort(d); 
                if d[o[1]]<R*1.12: roots.append(p[a[o[:2]]])
            if not roots: continue
            roots=np.array(roots); i=r.integers(0,len(roots),cnt); a=r.random((cnt,1)); X=roots[i,0]*(1-a)+roots[i,1]*a; Nn=(X-c)/np.linalg.norm(X-c,axis=1,keepdims=True); up=np.array([0,1.,0]) if grp==1 else np.array([0,-1.,0]); D=Nn*.9+np.array([0,0,.55])+up*(.12 if grp==1 else .3); D[:,0]+=sx*.45*(X[:,0]-c[0])*sx/R; D+=r.normal(0,.09,D.shape); D/=np.linalg.norm(D,axis=1,keepdims=True); l=ln*k*r.uniform(.6,1.1,(cnt,1,1))*(1 if P.n!='guard' else .65); t=np.linspace(0,1,5)[None,:,None]; Z=X[:,None]+D[:,None]*l*t+up*l*cv*(1 if grp==1 else -1)*t**2*.8; out.append(ribbons(Z,np.interp(t[...,0],[0,1],[.00022,.00004])*np.ones((cnt,1))*k,np.repeat(up[None,None],cnt,0).repeat(5,1),1,.3)); out[-1].lash=True
    b=[m for m in out if not hasattr(m,'lash')]; l=[m for m in out if hasattr(m,'lash')]; return merge(b),(merge(l) if l else None)
def hairtex(name,col,root=.55,tip=1.3,var=.35,seed=3):
    r=np.random.default_rng(seed); t=np.linspace(1,0,128)[:,None]; g=(root+(tip-root)*t**.7); u=1+var*(cv2.GaussianBlur(r.normal(0,1,(1,256)).astype(np.float32),(0,0),.6))*1.2; c=np.clip(col[None,None]*(g*u)[...,None],0,1); cv2.imwrite(f'out/{name}.png',(c[...,::-1]**(1/2.2)*255).astype(np.uint8))
