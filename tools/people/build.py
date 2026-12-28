import sys,os,pickle; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); os.chdir(HERE)
from head import *; import view, dress, body
from mathutils import Vector
A=os.path.abspath; os.makedirs('out',exist_ok=True); os.makedirs('glb',exist_ok=True)
# garment -> (fabric, tile metres, sRGB colour, roughness offset, relief)
G=dict(trousers=('linen',.17,(.47,.42,.37)),tunic=('wool',.15,(.385,.25,.165)),boots=('leather',.30,(.33,.225,.15)),soles=('leather',.2,(.17,.12,.085)),rope=('fibre',.10,(.70,.58,.40)),dress=('wool',.15,(.265,.315,.215)),apron=('linen',.17,(.70,.61,.47)),
 hose=('linen',.12,(.20,.18,.165)),mail=('mail',.30,(.62,.62,.64)),tabard=('wool',.13,(.275,.175,.315)),gold=('fibre',.06,(.66,.49,.20)),steel=('steel',.6,(.62,.62,.64)),glove=('leather',.16,(.26,.18,.125)),wood=('wood',.35,(.44,.29,.17)),leather=('leather',.3,(.27,.18,.12)),
 shieldwood=('wood',.5,(.36,.24,.15)),trim_hero=('wool',.12,(.25,.155,.095)),trim_child=('wool',.12,(.33,.33,.18)),trim_lady=('wool',.12,(.22,.30,.17)),trim_guard=('wool',.12,(.58,.45,.23)),tunic_child=('wool',.15,(.385,.375,.25)),tunic_moss=('wool',.15,(.33,.36,.25)),tunic_tan=('wool',.15,(.52,.44,.31)),tunic_green=('wool',.14,(.24,.31,.19)),trousers_brown=('linen',.17,(.33,.25,.18)),nightdress=('linen',.17,(.74,.70,.62)),rags=('linen',.19,(.36,.30,.23)),rags_dark=('linen',.19,(.21,.185,.16)),rags_grey=('linen',.19,(.29,.29,.27)),shroud=('linen',.19,(.42,.39,.33)),tabard_dead=('wool',.17,(.20,.13,.15)),steel_rust=('rust',.55,(1,1,1)),mail_rust=('mail',.34,(.30,.22,.17)),straw=('fibre',.16,(.70,.56,.33)),trousers_child=('linen',.17,(.40,.29,.19)),
 mantle=('wool',.13,(.235,.225,.19)),shawl=('wool',.10,(.40,.33,.30)),scarf_red=('wool',.11,(.33,.155,.125)),under=('linen',.15,(.60,.55,.45)),wraps=('linen',.13,(.44,.385,.31)),wraps_foul=('linen',.13,(.27,.235,.18)),patch=('linen',.14,(.30,.29,.26)),strap=('leather',.22,(.205,.135,.09)),bracer=('leather',.26,(.27,.17,.105)),quiver=('leather',.28,(.25,.155,.10)),steel_old=('steel',.4,(.40,.385,.36)))
def texset(k):
    if os.path.exists(f'out/{k}_a.jpg') and '--tex' not in sys.argv: return
    fab,_,c=G[k]; d=np.load(f'tex/{fab}.npz'); a=np.clip(np.power(np.array(c),2.2)*(d['shade']/d['shade'].mean())[...,None],0,1)**(1/2.2) if 'col' not in d else d['col']**(1/2.2); cv2.imwrite(f'out/{k}_a.jpg',(a[...,::-1]*255).astype(np.uint8),[1,93]); cv2.imwrite(f'out/{fab}_n.jpg',(np.clip(d['nrm'][...,::-1],0,1)*255).astype(np.uint8),[1,94]); r=np.clip(d['rough'],.12 if fab=='steel' else .3,1); R=(r*255).astype(np.uint8); cv2.imwrite(f'out/{fab}_r.jpg',cv2.merge([(np.broadcast_to(d['metal'],R.shape)*255).astype(np.uint8),R,np.full_like(R,255)]),[1,93])
def material(name,a,n=None,r=None,rough=.6,ns=1.,vc=True,sss=0,sp=.5):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; b=nt.nodes['Principled BSDF']; N=nt.nodes.new; T=lambda f,nc=False:(lambda t:(setattr(t,'image',bpy.data.images.load(A(f),check_existing=True)),setattr(t.image.colorspace_settings,'name','Non-Color') if nc else None,t)[2])(N('ShaderNodeTexImage'))
    t=T(a); o=t.outputs[0]
    if vc: v=N('ShaderNodeVertexColor'); v.layer_name='Col'; x=N('ShaderNodeMix'); x.data_type='RGBA'; x.blend_type='MULTIPLY'; x.inputs[0].default_value=1; nt.links.new(o,x.inputs[6]); nt.links.new(v.outputs[0],x.inputs[7]); o=x.outputs[2]
    nt.links.new(o,b.inputs['Base Color']); b.inputs['Roughness'].default_value=rough; b.inputs['Specular IOR Level'].default_value=sp
    if n: q=N('ShaderNodeNormalMap'); q.inputs[0].default_value=ns; nt.links.new(T(n,1).outputs[0],q.inputs['Color']); nt.links.new(q.outputs[0],b.inputs['Normal'])
    if r: s=N('ShaderNodeSeparateColor'); nt.links.new(T(r,1).outputs[0],s.inputs[0]); nt.links.new(s.outputs[1],b.inputs['Roughness']); nt.links.new(s.outputs[2],b.inputs['Metallic'])
    if sss: b.inputs['Subsurface Weight'].default_value=sss; b.inputs['Subsurface Radius'].default_value=(1,.35,.2); b.inputs['Subsurface Scale'].default_value=.006
    return m
def boxuv(m,tile):
    f=m.f; L=[];
    n4=np.array([a if len(a)==4 else [a[0],a[1],a[2],a[2]] for a in f if len(a)<5]); 
    for a in f:
        p=m.v[a]; n=np.abs(np.cross(p[1]-p[0],p[2]-p[0])) if len(a)<4 else np.abs(np.cross(p[2]-p[0],p[3]-p[1])); k=int(np.argmax(n*[1,.8,1.15])); L.append(p[:,[2,1]] if k==0 else p[:,[0,2]] if k==1 else p[:,[0,1]])
    return np.concatenate(L)/tile
def shade(m,P,kind):
    """grime and wear: darker in folds, dusty lower down"""
    n=m.normals(); s=np.zeros(len(m.v)); c=np.zeros(len(m.v)); E=np.concatenate([np.stack([a,a[1:]+a[:1]],1) for a in m.f]); lap=np.zeros_like(m.v); np.add.at(lap,E[:,0],m.v[E[:,1]]); np.add.at(c,E[:,0],1); lap=lap/np.maximum(c,1)[:,None]-m.v; k=(lap*n).sum(1)
    t=cKDTree(m.v[::2]); 
    k=ndi_smooth(m,k,E,10); k=k/(np.percentile(np.abs(k),92)+1e-9); o=1-.30*np.clip(k,0,1.2)+.08*np.clip(-k,0,1); o*=1+.10*fbm(m.v,2.2,4); g=np.clip(1-m.v[:,1]/.42,0,1)**1.5
    if kind in('steel',): o=1-.35*np.clip(k,0,1)-.25*np.clip(fbm(m.v,5,4)-.1,0,1)-.12*np.clip(fbm(m.v,22,9),0,1)
    col=np.repeat(o[:,None],3,1); d=np.array([.62,.53,.43]); w=(.55*g*(.7+.5*fbm(m.v,7,8)))[:,None]; return np.clip(col*(1-w)+d*w*o[:,None],.08,1)
def bends(P,m,part):
    """cloth creases most at elbows, armpits, waist, crotch and knees"""
    J=P.J; h=P.H/1.74; b=np.full(len(m.v),.22)
    if part in('armour','rope','arrows','quiver','studs','buckle','beltbuckle','scabbard','hilt','shaft','spearhead','shield','shieldrim','soles'): return b*0
    for j,r,a in(('lowerarm01',.085,.9),('upperarm01',.10,.8),('upperleg01',.12,.6),('lowerleg01',.10,.9),('foot',.07,.8)):
        for q in('.L','.R'): b=np.maximum(b,a*np.exp(-(np.linalg.norm(m.v-J[j+q][2],axis=1)/(r*h))**2))
    b=np.maximum(b,.75*np.exp(-((m.v[:,1]-J['spine05'][2][1])/(.065*h))**2)*(P.regt(m.v)['arm']<.4)); return b
def ndi_smooth(m,k,E,it):
    from scipy.sparse import coo_matrix
    n=len(k); W=coo_matrix((np.ones(len(E)),(E[:,0],E[:,1])),(n,n)).tocsr(); d=np.asarray(W.sum(1)).ravel()+1e-9
    for _ in range(it): k=.5*k+.5*(W@k)/d
    return k
def put(m,name,mt,uv,W,arm,bn,col=None,corner=True):
    o=m.obj(name); me=o.data; l=me.uv_layers.new(name='UV'); f=np.concatenate([np.asarray(a) for a in m.f]); uv=uv if corner else uv[f]; l.data.foreach_set('uv',uv.astype(np.float32).ravel())
    if col is not None: a=me.color_attributes.new('Col','BYTE_COLOR','POINT'); a.data.foreach_set('color',np.c_[col,np.ones(len(col))].astype(np.float32).ravel()); me.color_attributes.active_color=a
    if col is not None and hasattr(m,'bend'):       # second UVs carry: how much this spot creases, and its height above the ground
        l2=me.uv_layers.new(name='UV2'); l2.data.foreach_set('uv',np.stack([m.bend,m.v[:,1]],1)[f].astype(np.float32).ravel()); me.uv_layers.active=me.uv_layers['UV']
    if hasattr(m,'nr'): me.normals_split_custom_set_from_vertices(B2(m.nr).tolist())
    me.materials.append(mt); skinw(o,W,bn); return o
def skinw(o,W,bn):
    W=np.where(W<.01,0,W); top=np.sort(W,1)[:,-4][:,None]; W=np.where(W<top,0,W); W/=W.sum(1,keepdims=True)+1e-9
    for j,b in enumerate(bn):
        i=np.flatnonzero(W[:,j]>.004)
        if len(i)==0: continue
        g=o.vertex_groups.new(name=b); q=(W[i,j]*50).round().astype(int)
        for v in np.unique(q):
            if v: g.add(i[q==v].tolist(),v/50,'REPLACE')
LITE_N=dict(cloak=5000,cowl=5000,legwraps=4200,forewraps=2400,bracers=5000,laces=1400,quiver=2600,arrows=700,fletching=1500,pouches=2200,stitch=1200,shirt=2200,armour=26000,mail=5000,tunic=6000,dress=7000,tabard=5000,trousers=4500,gauntlets=3500,rope=1500,boots=2600,gloves=2600)
def decimate(m,n):
    o=m.obj('d'); d=o.modifiers.new('d','DECIMATE'); d.ratio=n/max(1,sum(len(f)-2 for f in m.f)); r=ev(o); bpy.data.objects.remove(o); return r
def noarm(P,m,W,part):
    """arms hang beside the hips, so cloth and plates of the trunk and legs must not take weight from them"""
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
    J=P.J; bn=P.bn; h=P.H/1.75; top=J['upperarm01.L'][2][1]-.13*h; arm=[i for i,b in enumerate(bn) if any(k in b for k in('upperarm','lowerarm','wrist','finger','metacarpal'))]; low=m.v[:,1]<top
    E=np.array([(a,b) for f in m.f for a,b in zip(f,list(f[1:])+[f[0]])]); E=E[low[E].all(1)]; n=len(m.v); _,c=connected_components(coo_matrix((np.ones(len(E)),(E[:,0],E[:,1])),(n,n)),False)
    mx=np.full(c.max()+1,9.); np.minimum.at(mx,c,np.where(low,np.abs(m.v[:,0]),9.)); aw=np.zeros(c.max()+1); np.add.at(aw,c,W[:,arm].sum(1)); aw/=np.bincount(c)
    k=low&((mx[c]<.10*h) if part in('tunic','mail','tabard','dress','apron') else (aw[c]<.60) if part=='armour' else True)
    f=(np.clip((top-m.v[:,1])/(.05*h),0,1)*k)[:,None]; W=W.copy(); W[:,arm]*=1-f; o=np.setdiff1d(np.arange(len(bn)),arm); g=low&~k&(part in('tunic','mail','armour')); u=np.flatnonzero(g&(W[:,arm].sum(1)>.02)); W[np.ix_(u,o)]=0; bad=W.sum(1)<.02; W[bad,bn.index('root')]=1; return W/W.sum(1,keepdims=True)
def near(v,W,q):
    _,j=cKDTree(v).query(q); return W[j]
def person(n,S=4096,skinmaps=True,lite=False):
    import head; head.LITE=lite
    P=Person(n,'L' if n=='guard' else None); P.sleeve=dict(child=.8,guard=9,warden=9,dead1=.95,dead2=1.4,dead3=1.0).get(n,1.8); P.nk=P.J['neck01'][2]; bn=P.bn; O=[]
    ad=bpy.data.armatures.new('Rig'); arm=bpy.data.objects.new('Rig',ad); bpy.context.scene.collection.objects.link(arm); bpy.context.view_layer.objects.active=arm; bpy.ops.object.mode_set(mode='EDIT'); eb={}
    for b,p,h,t in P.h['bones']:
        e=ad.edit_bones.new(b); e.head=B2(h); e.tail=B2(t if np.linalg.norm(t-h)>.004 else h+[0,.01,0]); eb[b]=e
    for b,p,h,t in P.h['bones']:
        if p: eb[b].parent=eb[p]
    bpy.ops.object.mode_set(mode='OBJECT')
    if skinmaps or not os.path.exists(f'out/{n}_skin_a.jpg'): skin(P,S); eyetex(n)
    one=lambda b,k: np.eye(len(bn))[bn.index(b)][None].repeat(k,0)
    F=P.h['F']['body']; k=np.zeros(len(P.V),bool); b=P.piece('body'); u=np.unique(F[...,0]); k[u]=dress.visible_body(P)
    if n in('guard','warden'): k&=(P.R['hand']<.3)&(P.R['arm']<.3)
    F=F[k[F[...,0]].any(1)]; u,inv=np.unique(F[...,0],return_inverse=True); m=Mesh(P.V[u],inv.reshape(-1,4)); o=put(m,'Skin',material('skin',f'out/{n}_skin_a.jpg',f'out/{n}_skin_n.jpg',f'out/{n}_skin_r.jpg',vc=False,sss=.12),P.h['vt'][F[...,1].ravel()],P.W[u],arm,bn); s=o.modifiers.new('s','SUBSURF'); s.levels=s.render_levels=1 if lite else 2; bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier='s'); O.append(o)
    em=material('eye',f'out/{n}_eye_a.png',rough=.06,vc=False); hb='head'
    e=merge([eyeball(P,'l'),eyeball(P,'r')]); O.append(put(e,'Eyes',em,e.uv,one(hb,len(e.v)),arm,bn,corner=False))
    br,la=brows_lashes(P); hairtex(n+'_brow',SKIN[n]['brow'],.8,1.1,.3); hairtex(n+'_lash',C(.09,.06,.045) if n!='lady' else C(.3,.27,.24),1,1,.1); O.append(put(br,'Brows',material('brow',f'out/{n}_brow.png',rough=.6,vc=False,sp=.2),br.uv,one(hb,len(br.v)),arm,bn,corner=False))
    if la: O.append(put(la,'Lashes',material('lash',f'out/{n}_lash.png',rough=.6,vc=False,sp=.2),la.uv,one(hb,len(la.v)),arm,bn,corner=False))
    if n in('dorran','hobb'): bd=beard(P); hairtex(n+'_beard',HAIRC[n]); O.append(put(bd,'Beard',material('beard',f'out/{n}_beard.png',rough=.62,vc=False,sp=.22),bd.uv,one(hb,len(bd.v)),arm,bn,corner=False))
    if n not in('guard','warden'): h=hair(P); hairtex(n+'_hair',HAIRC[n]); O.append(put(h,'Hair',material('hair',f'out/{n}_hair.png',rough=.62,vc=False,sp=.22),h.uv,one(hb,len(h.v)),arm,bn,corner=False))
    hp='wrist.L'
    for part,(v,f,t) in pickle.load(open(f'd_{n}.pkl','rb')).items():
        if n=='child' and t in('tunic','trousers'): t+='_child'
        m=Mesh(v,f); texset(t); fab,tile,_=G[t]; W=P.weights(m.v)
        if part in('gloves','gauntlets'):   # from the bare hand itself: the nearest point of the suit may be a thigh
            u=np.unique(P.h['F']['body'][...,0]); u=u[(P.R['hand'][u]>.02)|(P.R['arm'][u]>.6)]; d,j=cKDTree(P.V[u]).query(m.v,k=5); w=1/(d+2e-3)**2; w/=w.sum(1,keepdims=True); W=(P.W[u][j]*w[...,None]).sum(1)
        else: W=noarm(P,m,W,part)
        if part in('quiver','arrows','fletching','pouches','studs'): W=one('root',len(m.v))
        if part in('shaft','spearhead'): W=one(hp,len(m.v))
        if part in('scabbard','hilt'): W=one('root',len(m.v))
        if part in('shield','shieldrim'): W=one('spine02' if 'spine02' in bn else 'spine03',len(m.v))
        if part in('dress','apron','tabard','tunic','mail','trim'):   # skirts hang from the hips more than the legs
            y0=P.J['upperleg01.L'][2][1]; q=np.clip((y0-m.v[:,1])/.10,0,1)[:,None]*(.32 if part in('dress','apron') else .14); W=W*(1-q)+one('root',1)*q
        if part=='armour': c=P.V[P.bodyi]; hd=(m.v[:,1]>P.nk[1]+.055)&(np.abs(m.v[:,0])<.16); W[hd]=one('head',1)
        if lite and len(f)>LITE_N.get(part,2600): m=decimate(m,LITE_N.get(part,2600)); W=near(v,W,m.v)
        m.bend=bends(P,m,part)
        O.append(put(m,part.capitalize(),material(t,f'out/{t}_a.jpg',f'out/{fab}_n.jpg',f'out/{fab}_r.jpg',ns=.8),boxuv(m,tile),W,arm,bn,shade(m,P,t)))
    for o in O: o.parent=arm; d=o.modifiers.new('Armature','ARMATURE'); d.object=arm
    return P,arm,O
def export(n,lite=False):
    bpy.ops.object.select_all(action='SELECT'); p=A(f"glb/{n}{'_lite' if lite else ''}.glb"); bpy.ops.export_scene.gltf(filepath=p,export_format='GLB',use_selection=True,export_yup=True,export_vertex_color='ACTIVE',export_image_format='NONE',export_texcoords=True,export_normals=True,export_tangents=False,export_animations=False,export_skins=True,export_def_bones=False); return os.path.getsize(p)//2**20
if __name__=='__main__':
    import json; json.dump({k:g[0] for k,g in G.items()},open('glb/materials.json','w')); json.dump({k:g[1] for k,g in G.items()},open('glb/tiles.json','w'))
    for n in sys.argv[1].split(','):
        for lite in (False,True):
            if lite and '--nolite' in sys.argv or not lite and '--liteonly' in sys.argv: continue
            bpy.ops.wm.read_factory_settings(use_empty=True); P,arm,O=person(n,int(sys.argv[2]),not lite and '--noskin' not in sys.argv,lite); H=P.H; mb=export(n,lite)
            print(n,'lite' if lite else 'full','tris',sum(len(p.vertices)-2 for o in O for p in o.data.polygons),mb,'MB',flush=True)
            if '--look' in sys.argv and not lite:
                view.stage(20); R=np.hstack([view.shot('/tmp/b.png',a,H*.72,H*2.35,(0,0,H*(.56 if n=='guard' else .5)),30,430,820) for a in (.3,2.9)]+[view.shot('/tmp/b.png',.38,H*.93,H*.78 if n!='child' else .75,(0,0,H*.86),30,560,820)]); cv2.imwrite(f'b_{n}.jpg',R,[1,92])
