"""Sculpts the hen, dog and cat (blended capsules -> marching cubes), grows fur or feathers on them,
and writes assets/animals/*.glb with separate moving parts. Needs bpy, numpy, scipy, scikit-image."""
import bpy, numpy as np, sys, os
from skimage.measure import marching_cubes
from scipy.spatial import cKDTree
ROOT=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../..')); R=np.random.default_rng(4)
B2=lambda p: np.stack([p[...,0],-p[...,2],p[...,1]],-1)
def cap(p,a,b,ra,rb,sq=(1,1,1)):
    a,b,sq=map(np.array,(a,b,sq)); q=(p-a)/sq; d=(b-a)/sq; L=d@d+1e-9; h=np.clip((q@d)/L,0,1); return np.linalg.norm(q-h[...,None]*d,axis=-1)-(ra+(rb-ra)*h)
def smin(a,b,k): h=np.clip(.5+.5*(b-a)/k,0,1); return b*(1-h)+a*h-k*h*(1-h)
def sculpt(caps,k=.03,res=.006,cut=()):
    P=np.array([c[i] for c in caps for i in (0,1)],float); r=max(max(c[2],c[3])*max(c[4] if len(c)>4 else (1,1,1)) for c in caps)+k+.01; lo=P.min(0)-r; hi=P.max(0)+r
    g=[np.arange(lo[i],hi[i],res) for i in range(3)]; G=np.stack(np.meshgrid(*g,indexing='ij'),-1); d=None
    for c in caps: e=cap(G,*c); d=e if d is None else smin(d,e,c[5] if len(c)>5 else k)
    for c in cut: d=-smin(-d,cap(G,*c),.006)
    v,f,_,_=marching_cubes(d,0.,spacing=(res,)*3); v+=lo; f=f[:,::-1]
    for _ in range(3):   # settle the grid steps
        n=np.zeros((len(v),1)); s=np.zeros_like(v)
        for a,b in ((0,1),(1,2),(2,0)): np.add.at(s,f[:,a],v[f[:,b]]); np.add.at(n,f[:,a],1); np.add.at(s,f[:,b],v[f[:,a]]); np.add.at(n,f[:,b],1)
        v=v*.5+s/n*.5
    fn=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]); n=np.zeros_like(v)
    for i in range(3): np.add.at(n,f[:,i],fn)
    c=v.mean(0); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9
    if ((v-c)*n).sum()<0: f=f[:,::-1]; n=-n
    return v,f,n
def grow(v,f,n,cnt,L,W,flow,lift,col,K=4,leaf=False,keep=None,droop=.2):
    """ribbons (fur) or little leaves (feathers) lying along `flow`"""
    a=np.linalg.norm(np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]),axis=1); fi=R.choice(len(f),cnt,p=a/a.sum()); u=R.random((2,cnt)); u=np.where(u.sum(0)>1,1-u,u); w=np.stack([1-u.sum(0),u[0],u[1]],1); p=(v[f[fi]]*w[...,None]).sum(1); m=(n[f[fi]]*w[...,None]).sum(1); m/=np.linalg.norm(m,axis=1,keepdims=True)
    if keep is not None: k=keep(p); p,m=p[k],m[k]
    l=(L(p) if callable(L) else np.full(len(p),L))*R.uniform(.7,1.2,len(p)); d=flow(p)+R.normal(0,.16,p.shape); d-=m*(d*m).sum(1,keepdims=True); d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9; t=np.linspace(0,1,K); up=lift*np.sin(t*np.pi*.62)
    X=p[:,None]+d[:,None]*(l[:,None]*t)[...,None]+m[:,None]*(l[:,None]*up)[...,None]+np.array([0,-1,0])*(droop*l[:,None]*t**2)[...,None]; s=np.cross(d,m); s=s*np.cos(.5*R.normal(0,1,(len(p),1)))+m*np.sin(.35*R.normal(0,1,(len(p),1))); wd=W*R.uniform(.8,1.25,len(p))[:,None]*(np.interp(t,[0,.25,.7,1],[.55,1,.85,.12]) if leaf else np.interp(t,[0,.6,1],[1,.8,.1]))
    V=np.stack([X-s[:,None]*wd[...,None]/2,X+s[:,None]*wd[...,None]/2],2).reshape(-1,3); N=len(p); i=np.arange(N*K).reshape(N,K); q,b=i[:,:-1].ravel(),i[:,1:].ravel(); F=np.concatenate([np.stack([q*2,q*2+1,b*2+1],1),np.stack([q*2,b*2+1,b*2],1)]); c=col(p)*R.uniform(.72,1.22,(N,1)); C=np.repeat(c,K*2,0)*np.tile(np.repeat(np.interp(t,[0,1],[.62,1.08]),2),N)[:,None]; UV=np.stack([np.repeat(R.random(N),K*2),np.tile(np.repeat(1-t,2),N)],1)
    return V,F,np.repeat(m,K*2,0),C,UV
class Out:
    def __init__(s): bpy.ops.wm.read_factory_settings(use_empty=True); s.m={}; s.o=[]
    def mat(s,n):
        if n not in s.m: s.m[n]=bpy.data.materials.new(n)
        return s.m[n]
    def add(s,name,pivot,parts):
        """parts: [(V,F,N,C,UV or None,material)], one object per part name"""
        e=bpy.data.objects.new(name,None); bpy.context.scene.collection.objects.link(e); e.location=B2(np.array(pivot,float)).tolist(); s.o.append(e)
        for i,(V,F,N,C,UV,mt) in enumerate(parts):
            me=bpy.data.meshes.new(f'{name}_{mt}{i}'); me.from_pydata(B2(V-np.array(pivot)).tolist(),[],np.asarray(F).tolist()); me.update(); me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); a=me.color_attributes.new('Col','FLOAT_COLOR','POINT'); a.data.foreach_set('color',np.c_[np.clip(C,0,1),np.ones(len(C))].astype(np.float32).ravel()); me.color_attributes.active_color=a
            l=me.uv_layers.new(name='UV'); uv=UV if UV is not None else V[:,[0,1]]*4; l.data.foreach_set('uv',uv[np.asarray(F).ravel()].astype(np.float32).ravel()); me.normals_split_custom_set_from_vertices(B2(N).tolist()); me.materials.append(s.mat(mt)); o=bpy.data.objects.new(me.name,me); bpy.context.scene.collection.objects.link(o); o.parent=e; s.o.append(o)
    def save(s,n):
        bpy.ops.object.select_all(action='SELECT'); p=f'{ROOT}/assets/animals/{n}.glb'; bpy.ops.export_scene.gltf(filepath=p,export_format='GLB',use_selection=True,export_yup=True,export_vertex_color='ACTIVE',export_image_format='NONE',export_animations=False,export_skins=False); print(n,sum(len(o.data.polygons) for o in s.o if o.type=='MESH'),'tris',os.path.getsize(p)//1024,'KB')
def ball(c,r,col,sq=(1,1,1)):
    v,f,n=sculpt([(c,np.array(c)+1e-4,r,r,sq)],.001,r/7); return v,f,n,np.repeat(np.array([col],float),len(v),0),None
def solid(s,col): v,f,n=s; return v,f,n,(col(v) if callable(col) else np.repeat(np.array([col],float),len(v),0)),None
def mid(a,b,t): return np.asarray(a)*(1-t)+np.asarray(b)*t
def dog():
    o=Out(); ta=np.array([.235,.140,.072]); cr=np.array([.62,.50,.36]); dk=np.array([.10,.055,.030])
    def col(p):
        n=.5+.5*np.sin(p[:,2]*17+np.sin(p[:,0]*23)*1.2); w=np.clip((.30-p[:,1])*9+ (p[:,2]-.22)*3,0,1)[:,None]; b=np.clip((p[:,1]-.40)*9,0,1)[:,None]*(.35+.4*n[:,None]); c=ta*(1-b)+dk*b; return c*(1-w)+cr*w
    body=sculpt([((0,.395,-.21),(0,.40,.02),.098,.105,(.86,1,1)),((0,.40,.02),(0,.385,.20),.105,.128,(.84,1,1)),((0,.385,.20),(0,.47,.29),.10,.072),((0,.47,.29),(0,.555,.345),.070,.062),((.062,.33,.20),(.07,.27,.205),.058,.042),((-.062,.33,.20),(-.07,.27,.205),.058,.042),((.062,.36,-.23),(.072,.27,-.235),.075,.048),((-.062,.36,-.23),(-.072,.27,-.235),.075,.048)],.05,.007)
    fl=lambda p: np.stack([p[:,0]*1.5,-.55+0*p[:,0],-1+0*p[:,0]],1)
    o.add('Body',(0,0,0),[(*solid(body,col)[:5],'fur'),(*grow(*body,15000,lambda p:.030+.028*np.clip((.33-p[:,1])*8,0,1)+.018*np.clip((p[:,2]-.18)*8,0,1),.0026,fl,.34,col),'strand')])
    hp=np.array([0,.555,.345]); hd=sculpt([((0,.60,.375),(0,.605,.40),.070,.066),((0,.585,.43),(0,.568,.505),.044,.030,(1,.92,1)),((0,.552,.42),(0,.540,.485),.030,.021),((.040,.59,.41),(-.040,.59,.41),.034,.034),((.048,.655,.365),(.066,.70,.345),.026,.010,(1,1,.55)),((-.048,.655,.365),(-.066,.70,.345),.026,.010,(1,1,.55)),((.066,.70,.345),(.084,.675,.362),.012,.007,(1,1,.6)),((-.066,.70,.345),(-.084,.675,.362),.012,.007,(1,1,.6)),((0,.60,.375),(0,.535,.335),.066,.066)],.026,.0045)
    hc=lambda p: (lambda w: ta*(1-w)+cr*w)(np.clip((p[:,2]-.435)*16+(.578-p[:,1])*12,0,1)[:,None])*(1-.55*np.clip((p[:,1]-.66)*18,0,1)[:,None]); hf=lambda p: np.stack([np.sign(p[:,0])*.45,-.25+0*p[:,0],-1+0*p[:,0]],1); far=lambda p:(np.hypot(np.abs(p[:,0])-.036,p[:,1]-.612)>.016)|(p[:,2]<.40)
    o.add('Head',hp,[(*solid(hd,hc)[:5],'fur'),(*grow(*hd,7000,lambda p:.012+.020*np.clip((.42-p[:,2])*10,0,1),.0018,hf,.25,hc,keep=lambda p:far(p)&((p[:,2]<.488))),'strand'),(*ball((0,.573,.532),.0135,(.012,.010,.010),(1.25,.9,.9)),'wet'),(*ball((.0385,.614,.434),.0125,(.035,.016,.006)),'wet'),(*ball((-.0385,.614,.434),.0125,(.035,.016,.006)),'wet')])
    tl=sculpt([((0,.445,-.27),(0,.50,-.36),.026,.022),((0,.50,-.36),(0,.60,-.40),.022,.018),((0,.60,-.40),(0,.675,-.365),.018,.010)],.02,.005); o.add('Tail',(0,.445,-.28),[(*solid(tl,col)[:5],'fur'),(*grow(*tl,3600,.060,.0024,lambda p:np.stack([p[:,0]*8,.5+0*p[:,0],-1+0*p[:,0]],1),.4,lambda p:ta*(1-np.clip((p[:,1]-.60)*12,0,1)[:,None])+cr*np.clip((p[:,1]-.60)*12,0,1)[:,None],droop=.45),'strand')])
    for i,(x,z,fr) in enumerate(((.07,.205,1),(-.07,.205,1),(.072,-.235,0),(-.072,-.235,0))):
        k=(x,.17,z+.012) if fr else (x,.175,z-.030); a=(x,.045,z+.004) if fr else (x,.055,z-.012); g=sculpt([((x,.30,z),k,.044 if fr else .052,.027),(k,a,.024,.0185),(a,(x,.022,z+.022),.0195,.021),((x-.010,.017,z+.040),(x-.010,.015,z+.052),.0125,.010),((x+.010,.017,z+.040),(x+.010,.015,z+.052),.0125,.010)],.018,.0042); lc=lambda p: (lambda w: ta*(1-w)+cr*w)(np.clip((.17-p[:,1])*9,0,1)[:,None])
        o.add(f'Leg{i}',(x,.29,z),[(*solid(g,lc)[:5],'fur'),(*grow(*g,2600,lambda p:.012+.018*np.clip((p[:,1]-.10)*6,0,1),.0019,lambda p:np.stack([0*p[:,0],-1+0*p[:,0],-.35+0*p[:,0]],1),.25,lc,keep=lambda p:p[:,1]>.03),'strand')])
    o.save('dog')
def cat():
    o=Out(); g1=np.array([.20,.17,.14]); g2=np.array([.045,.038,.032]); wh=np.array([.58,.54,.48])
    def col(p):
        s=np.clip(np.sin(p[:,2]*62+np.sin(p[:,1]*30)*1.1+3*np.abs(p[:,0])*8)*2.2,0,1)*np.clip((p[:,1]-.14)*14,0,1); w=np.clip((.165-p[:,1])*16,0,1)*np.clip((p[:,2]-.05)*9,0,1); c=g1*(1-s[:,None])+g2*s[:,None]; return c*(1-w[:,None])+wh*w[:,None]
    body=sculpt([((0,.235,-.135),(0,.240,.01),.062,.062,(.86,1,1)),((0,.24,.01),(0,.232,.105),.062,.060,(.84,1,1)),((0,.235,.11),(0,.29,.165),.050,.040),((.034,.21,.10),(.037,.16,.104),.032,.022),((-.034,.21,.10),(-.037,.16,.104),.032,.022),((.036,.215,-.13),(.042,.16,-.13),.045,.028),((-.036,.215,-.13),(-.042,.16,-.13),.045,.028)],.03,.0045); fl=lambda p: np.stack([p[:,0]*2,-.4+0*p[:,0],-1+0*p[:,0]],1)
    o.add('Body',(0,0,0),[(*solid(body,col)[:5],'fur'),(*grow(*body,12000,lambda p:.017+.008*np.clip((.2-p[:,1])*12,0,1),.0016,fl,.28,col),'strand')])
    hd=sculpt([((0,.335,.190),(0,.338,.196),.044,.044,(1.08,1,1)),((.017,.322,.226),(-.017,.322,.226),.0165,.0165),((0,.313,.222),(0,.312,.225),.013,.013),((.027,.368,.188),(.037,.402,.184),.020,.004,(1,1,.5)),((-.027,.368,.188),(-.037,.402,.184),.020,.004,(1,1,.5)),((0,.33,.18),(0,.29,.155),.038,.040)],.013,.003); hc=lambda p: (lambda w: col(p*[1,1,.8])*(1-w)+wh*w)(np.clip((.322-p[:,1])*40,0,1)[:,None]*np.clip((p[:,2]-.195)*30,0,1)[:,None])
    o.add('Head',(0,.29,.16),[(*solid(hd,hc)[:5],'fur'),(*grow(*hd,6500,lambda p:.009+.008*np.clip((.19-p[:,2])*20,0,1),.0012,lambda p:np.stack([np.sign(p[:,0])*.6,-.15+0*p[:,0],-1+0*p[:,0]],1),.22,hc,keep=lambda p:(np.hypot(np.abs(p[:,0])-.0185,p[:,1]-.343)>.0095)|(p[:,2]<.21)),'strand'),(*ball((0,.326,.2435),.0045,(.32,.14,.13),(1.3,.8,.8)),'wet'),(*ball((.0185,.343,.2235),.0088,(.40,.46,.10)),'wet'),(*ball((-.0185,.343,.2235),.0088,(.40,.46,.10)),'wet'),(*ball((.0190,.343,.2305),.0036,(.004,.004,.004),(.5,1.3,.8)),'wet'),(*ball((-.0190,.343,.2305),.0036,(.004,.004,.004),(.5,1.3,.8)),'wet')])
    tl=sculpt([((0,.26,-.185),(0,.29,-.27),.016,.014),((0,.29,-.27),(0,.38,-.32),.014,.013),((0,.38,-.32),(0,.46,-.30),.013,.009)],.012,.0035); tc=lambda p: g1*(np.sin(p[:,1]*85+p[:,2]*60)>.1)[:,None]+g2*(np.sin(p[:,1]*85+p[:,2]*60)<=.1)[:,None]; o.add('Tail',(0,.26,-.19),[(*solid(tl,tc)[:5],'fur'),(*grow(*tl,3400,.022,.0015,lambda p:np.stack([p[:,0]*20,.6+0*p[:,0],-1+0*p[:,0]],1),.4,tc),'strand')])
    for i,(x,z,fr) in enumerate(((.037,.104,1),(-.037,.104,1),(.042,-.13,0),(-.042,-.13,0))):
        k=(x,.095,z+.004) if fr else (x,.10,z-.022); a=(x,.025,z) if fr else (x,.032,z-.012); g=sculpt([((x,.17,z),k,.022 if fr else .030,.0145),(k,a,.0135,.0105),(a,(x,.0125,z+.018),.0112,.0125)],.010,.003); lc=lambda p: (lambda w: col(p)*(1-w)+wh*w)(np.clip((.045-p[:,1])*40,0,1)[:,None]*(1. if fr else .0)); o.add(f'Leg{i}',(x,.165,z),[(*solid(g,lc)[:5],'fur'),(*grow(*g,1700,.010,.0012,lambda p:np.stack([0*p[:,0],-1+0*p[:,0],-.3+0*p[:,0]],1),.22,lc),'strand')])
    o.save('cat')
def hen(name,a,b,tailc):
    o=Out(); a,b,tailc=map(np.array,(a,b,tailc)); red=(.42,.022,.018); yel=(.52,.33,.06)
    def col(p): s=(.5+.5*np.sin(p[:,2]*90+np.sin(p[:,1]*70)*2))[:,None]; w=np.clip((p[:,1]-.27)*10,0,1)[:,None]; return a*(1-.35*s*w)+b*.35*s*w
    body=sculpt([((0,.235,-.06),(0,.225,.055),.088,.095,(.88,1,1)),((0,.225,.055),(0,.30,.115),.075,.045),((0,.25,-.08),(0,.31,-.155),.066,.030),((0,.29,.11),(0,.345,.135),.045,.032),((.078,.245,.0),(.072,.25,-.09),.038,.020,(.5,1,1)),((-.078,.245,.0),(-.072,.25,-.09),.038,.020,(.5,1,1))],.032,.0055); fl=lambda p: np.stack([p[:,0]*.6,-.18+.25*(p[:,2]<-.09)-.75*(p[:,1]>.30),-1+.5*(p[:,1]>.30)],1)
    tf=[];n=13
    for i in range(n):
        t=i/(n-1)*2-1; h=.15*(1-.30*abs(t)); d=np.array([t*.42,1.05-.35*abs(t),-.72]); d/=np.linalg.norm(d); base=np.array([t*.020,.30,-.145]); sd=np.cross(d,[0,0,1.]); sd=sd/np.linalg.norm(sd); sd=sd*.35+np.array([0,.25,.9])*(-1 if t<0 else 1)*.9; sd-=d*(sd@d); sd/=np.linalg.norm(sd); K=9; tt=np.linspace(0,1,K); X=base+d*(h*tt)[:,None]+np.array([0,-.035,-.030])*(tt**2)[:,None]; w=.036*np.interp(tt,[0,.2,.7,1],[.4,.85,1,.25]); V=np.concatenate([X-sd*w[:,None]/2,X+sd*w[:,None]/2]); F=[[j,j+K,j+1+K] for j in range(K-1)]+[[j,j+1+K,j+1] for j in range(K-1)]; tf.append((V,np.array(F),np.repeat(np.cross(d,sd)[None],2*K,0),np.tile(tailc*(.7+.4*tt[:,None]),(2,1)),np.stack([np.repeat([0.,1.],K),np.tile(1-tt,2)],1)))
    V=[];F=[];N=[];C=[];U=[];k=0
    for v,f,m,c,u in tf: V.append(v);F.append(f+k);N.append(m);C.append(c);U.append(u);k+=len(v)
    o.add('Body',(0,0,0),[(*solid(body,col)[:5],'fur'),(*grow(*body,5200,lambda p:.036-.012*(p[:,1]>.29),.0125,fl,.20,col,5,True,droop=.05),'strand'),(*map(np.concatenate,(V,F,N,C,U)),'strand')])
    hd=sculpt([((0,.392,.150),(0,.398,.158),.0275,.027),((0,.385,.145),(0,.345,.135),.027,.032)],.012,.0032); cm=sculpt([((0,.418,.176),(0,.436,.178),.0075,.006,(.55,1,1)),((0,.420,.160),(0,.446,.158),.0075,.0065,(.55,1,1)),((0,.418,.143),(0,.440,.136),.0075,.006,(.55,1,1)),((0,.418,.18),(0,.417,.138),.008,.007,(.55,1,1))],.006,.0024); wt=sculpt([((.007,.374,.180),(.008,.352,.181),.0065,.0078,(.7,1,1)),((-.007,.374,.180),(-.008,.352,.181),.0065,.0078,(.7,1,1))],.003,.0022); fc=sculpt([((.017,.396,.170),(-.017,.396,.170),.0135,.0135)],.004,.0026); bk=sculpt([((0,.395,.180),(0,.386,.208),.0105,.0022,(.85,1,1)),((0,.387,.180),(0,.382,.198),.0075,.002,(.85,1,1))],.003,.0018)
    o.add('Head',(0,.345,.135),[(*solid(hd,a)[:5],'fur'),(*grow(*hd,1500,.020,.0062,lambda p:np.stack([p[:,0]*3,-.9+0*p[:,0],-.55+0*p[:,0]],1),.18,col,4,True,droop=.05),'strand'),(*solid(cm,red)[:5],'comb'),(*solid(wt,red)[:5],'comb'),(*solid(fc,red)[:5],'comb'),(*solid(bk,yel)[:5],'horn'),(*ball((.0238,.4005,.1705),.0050,(.35,.13,.02)),'wet'),(*ball((-.0238,.4005,.1705),.0050,(.35,.13,.02)),'wet'),(*ball((.0268,.4008,.1715),.0028,(.003,.003,.003)),'wet'),(*ball((-.0268,.4008,.1715),.0028,(.003,.003,.003)),'wet')])
    for i,x in enumerate((.042,-.042)):
        z=.012; g=sculpt([((x,.15,z),(x,.105,z-.004),.028,.012),((x,.105,z-.004),(x,.018,z),.0068,.0060)]+[((x,.013,z),(x+dx,.006,z+dz),.0058,.0032) for dx,dz in ((0,.050),(.026,.040),(-.026,.040),(0,-.026))],.004,.0028); o.add(f'Leg{i}',(x,.15,z),[(*solid(g,lambda p:np.where((p[:,1]>.112)[:,None],a,np.array(yel)))[:5],'horn'),(*grow(*g,260,.028,.010,lambda p:np.stack([0*p[:,0],-1+0*p[:,0],-.2+0*p[:,0]],1),.2,col,4,True,keep=lambda p:p[:,1]>.115),'strand')])
    o.save(name)
dog(); cat(); hen('hen_white',(.62,.58,.50),(.40,.36,.30),(.50,.47,.40)); hen('hen_brown',(.215,.088,.036),(.075,.032,.018),(.045,.032,.028))
