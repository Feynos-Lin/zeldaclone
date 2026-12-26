"""Builds a realistic body from the CC0 MakeHuman base mesh + morph targets (numpy only)."""
import json, itertools, os, numpy as np
T = os.environ.get('MAKEHUMAN_DATA','makehuman/makehuman/data').rstrip('/')+'/'
def load_base():
    v=[]; vt=[]; faces={}; g=None
    for l in open(T+'3dobjs/base.obj'):
        p=l.split()
        if not p: continue
        if p[0]=='v': v.append([float(a) for a in p[1:4]])
        elif p[0]=='vt': vt.append([float(a) for a in p[1:3]])
        elif p[0]=='g': g=p[1]
        elif p[0]=='f': faces.setdefault(g,[]).append([tuple(int(b) for b in a.split('/')[:2]) for a in p[1:]])
    return np.array(v), np.array(vt), {k:np.array(f)-1 for k,f in faces.items()}
_c={}
def target(name):
    if name not in _c:
        f=T+'targets/'+name+'.target'
        if not os.path.exists(f): raise FileNotFoundError(f)
        a=np.array([[float(x) for x in l.split()] for l in open(f) if l.strip() and l[0]!='#']).reshape(-1,4); _c[name]=(a[:,0].astype(int),a[:,1:4])
    return _c[name]
def add(v,name,w):
    i,d=target(name); np.add.at(v,i,d*w)
def shape(v0, gender, ages, muscle, weight, height, prop, details, race=None):
    """ages: {'child':.3,'young':.7}; muscle/weight/height/prop: -1..1; details: {'nose/nose-hump-incr':.5}"""
    v=v0.copy(); 
    three=lambda x,lo,mid,hi: {k:w for k,w in ((mid,1-abs(x)),(hi,max(x,0)),(lo,max(-x,0))) if w>1e-4}
    M=three(muscle,'minmuscle','averagemuscle','maxmuscle'); W=three(weight,'minweight','averageweight','maxweight')
    for g,gw in gender.items():
        for a,aw in ages.items():
            for r,rw in (race or {'caucasian':1.}).items(): add(v,f'macrodetails/{r}-{g}-{a}',gw*aw*rw)
            for (m,mw),(w,ww) in itertools.product(M.items(),W.items()):
                k=gw*aw*mw*ww; add(v,f'macrodetails/universal-{g}-{a}-{m}-{w}',k)
                if height: add(v,f"macrodetails/height/{g}-{a}-{m}-{w}-{'max' if height>0 else 'min'}height",k*abs(height))
                if prop: add(v,f"macrodetails/proportions/{g}-{a}-{m}-{w}-{'ideal' if prop>0 else 'uncommon'}proportions",k*abs(prop))
    for n,w in details.items():
        if '/*' in n:
            for s in 'lr': add(v,n.replace('*',s),w)
        else: add(v,n,w)
    return v
E='eyes/*-eye-'; 
CHARS={
 # the hero: a lean lad with a strong brow, straight nose and firm mouth
 'hero': dict(gender={'male':1},ages={'child':.16,'young':.84},muscle=-.18,weight=-.42,height=.0,prop=.8,m=1.74,details={
   'head/head-oval':.35,'torso/torso-scale-horiz-decr':.35,'chin/chin-width-decr':.25,'chin/chin-prominent-incr':.2,'eyebrows/eyebrows-trans-down':.45,'eyebrows/eyebrows-angle-down':.5,'nose/nose-scale-vert-decr':.15,'nose/nose-point-width-decr':.3,
   'mouth/mouth-scale-horiz-decr':.15,'mouth/mouth-angles-down':.25,E+'scale-incr':.35,'cheek/*-cheek-bones-incr':.3,'ears/*-ear-shape-pointed':.35,'cheek/*-cheek-volume-decr':.15}),
 # the gate guard: heavy, square, deeply lined old soldier
 'guard': dict(gender={'male':1},ages={'young':.12,'old':.88},muscle=.55,weight=.3,height=.15,prop=.3,m=1.80,details={
   'head/head-square':.55,'head/head-scale-horiz-incr':.15,'chin/chin-width-incr':.5,'chin/chin-prominent-incr':.3,'chin/chin-bones-incr':.4,'eyebrows/eyebrows-trans-down':.75,'eyebrows/eyebrows-angle-down':.7,'nose/nose-hump-incr':.5,'nose/nose-scale-horiz-incr':.45,'nose/nose-volume-incr':.45,
   'mouth/mouth-angles-down':.7,'mouth/mouth-laugh-lines-in':.6,'mouth/mouth-upperlip-volume-decr':.5,E+'bag-incr':.8,E+'scale-decr':.25,'cheek/*-cheek-volume-decr':.35,'forehead/forehead-temple-decr':.3}),
 # Grandmother Ysel: small, slight, warm smile
 'lady': dict(gender={'female':1},ages={'old':1.},muscle=-.35,weight=-.05,height=-.25,prop=.2,m=1.56,details={
   'head/head-oval':.4,'mouth/mouth-angles-up':.75,'mouth/mouth-laugh-lines-in':.75,'mouth/mouth-dimples-in':.4,'mouth/mouth-scale-horiz-incr':.35,'nose/nose-scale-horiz-incr':.25,'nose/nose-point-down':.35,E+'bag-incr':.55,'cheek/*-cheek-volume-incr':.45,'cheek/*-cheek-bones-incr':.4,E+'height2-decr':.3,'chin/chin-width-decr':.2}),
 # Pip: a cheerful village kid
 'child': dict(gender={'male':1},ages={'child':1.},muscle=-.1,weight=.05,height=.1,prop=.2,m=1.24,details={
   'head/head-round':.55,'mouth/mouth-angles-up':.8,'mouth/mouth-scale-horiz-incr':.4,'mouth/mouth-dimples-in':.5,'cheek/*-cheek-volume-incr':.6,'nose/nose-point-up':.35,'nose/nose-scale-vert-decr':.2,'ears/*-ear-wing-incr':.4,E+'scale-incr':.2}),
 # Dorran the trader: broad, dark-haired, easy-going
 'dorran': dict(gender={'male':1},ages={'young':.62,'old':.38},race={'african':.38,'caucasian':.62},muscle=.15,weight=.45,height=.0,prop=.3,m=1.76,details={
   'head/head-square':.25,'chin/chin-width-incr':.3,'nose/nose-scale-horiz-incr':.3,'nose/nose-volume-incr':.25,'mouth/mouth-angles-up':.4,'cheek/*-cheek-volume-incr':.3,'eyebrows/eyebrows-trans-down':.3}),
 # Farmer Hobb: stout, weathered, white-bearded
 'hobb': dict(gender={'male':1},ages={'young':.1,'old':.9},muscle=.05,weight=.55,height=-.1,prop=.1,m=1.70,details={
   'head/head-round':.45,'nose/nose-volume-incr':.6,'nose/nose-scale-horiz-incr':.4,E+'bag-incr':.6,'cheek/*-cheek-volume-incr':.4,'ears/*-ear-scale-incr':.35,'mouth/mouth-laugh-lines-in':.5}),
 # Tamsin the hunter: lean and sharp
 'tamsin': dict(gender={'female':1},ages={'young':1.},muscle=.3,weight=-.35,height=.1,prop=.6,m=1.70,details={
   'head/head-oval':.4,'chin/chin-prominent-incr':.15,'cheek/*-cheek-bones-incr':.5,'eyebrows/eyebrows-angle-up':.2,'nose/nose-scale-vert-decr':.1,'mouth/mouth-scale-horiz-incr':.1}),
 # Wenna: young, worn thin by fever
 'wenna': dict(gender={'female':1},ages={'young':1.},muscle=-.4,weight=-.4,height=-.1,prop=.5,m=1.64,details={
   'head/head-oval':.5,'cheek/*-cheek-volume-decr':.3,E+'bag-incr':.45,'chin/chin-width-decr':.2}),
 # the dead: starved, sunken
 'dead1': dict(gender={'male':1},ages={'young':.55,'old':.45},muscle=-.35,weight=-.95,height=.05,prop=.2,m=1.77,details={
   'cheek/*-cheek-volume-decr':1.0,'cheek/*-cheek-bones-incr':.8,E+'bag-incr':1.0,E+'push1-in':.6,'nose/nose-volume-decr':.7,'forehead/forehead-temple-decr':1.,'mouth/mouth-angles-down':.6,'mouth/mouth-upperlip-volume-decr':.8,'mouth/mouth-lowerlip-volume-decr':.8,'neck/neck-scale-horiz-decr':.5}),
 'dead2': dict(gender={'male':1},ages={'young':.35,'old':.65},muscle=.35,weight=-.25,height=.25,prop=-.1,m=1.88,details={
   'head/head-square':.4,'cheek/*-cheek-volume-decr':.9,E+'bag-incr':1.0,E+'push1-in':.5,'nose/nose-hump-incr':.6,'forehead/forehead-temple-decr':.8,'mouth/mouth-angles-down':.9,'mouth/mouth-upperlip-volume-decr':.8,'chin/chin-prominent-incr':.5}),
 'dead3': dict(gender={'female':1},ages={'young':.5,'old':.5},muscle=-.4,weight=-.95,height=.0,prop=.2,m=1.66,details={
   'cheek/*-cheek-volume-decr':1.0,'cheek/*-cheek-bones-incr':.6,E+'bag-incr':1.0,E+'push1-in':.6,'nose/nose-volume-decr':.6,'forehead/forehead-temple-decr':.9,'mouth/mouth-angles-down':.7,'mouth/mouth-lowerlip-volume-decr':.7}),
 # the Bellwarden: a giant in rusted plate
 'warden': dict(gender={'male':1},ages={'young':.3,'old':.7},muscle=.9,weight=.2,height=.6,prop=-.2,m=2.42,details={
   'head/head-square':.6,'cheek/*-cheek-volume-decr':1.0,E+'bag-incr':1.0,E+'push1-in':.7,'nose/nose-volume-decr':.8,'forehead/forehead-temple-decr':1.,'mouth/mouth-angles-down':1.,'chin/chin-prominent-incr':.5,'mouth/mouth-upperlip-volume-decr':.9}),
}
X='expression/units/caucasian/'
EXPR=dict(hero={'eyebrows-left-inner-up':.45,'eyebrows-right-inner-up':.45,'mouth-depression':.25,'eye-left-opened-up':.25,'eye-right-opened-up':.25},
 guard={'eyebrows-left-down':.5,'eyebrows-right-down':.5,'mouth-depression':.4},
 lady={'mouth-corner-puller':.75,'eye-left-slit':.12,'eye-right-slit':.12},
 child={'mouth-corner-puller':1.15,'mouth-retraction':.25,'eye-left-slit':.15,'eye-right-slit':.15,'eyebrows-left-up':.3,'eyebrows-right-up':.3})
DEAD={'eyebrows-left-inner-up':.5,'eyebrows-right-inner-up':.5,'mouth-open':.45,'mouth-depression':.5,'eye-left-slit':.1,'eye-right-slit':.1}
EXPR.update(dorran={'mouth-corner-puller':.45},hobb={'mouth-corner-puller':.35,'eyebrows-left-up':.3,'eyebrows-right-up':.3},tamsin={'eyebrows-left-down':.25,'eyebrows-right-down':.25},wenna={'eyebrows-left-inner-up':.5,'eyebrows-right-inner-up':.5,'eye-left-slit':.2,'eye-right-slit':.2},dead1=DEAD,dead2=DEAD,dead3=DEAD,warden=DEAD)
def build(name):
    v0,vt,F=load_base(); c=CHARS[name]; v=shape(v0,c['gender'],c['ages'],c['muscle'],c['weight'],c['height'],c['prop'],c['details'],c.get('race'))
    for k,w in EXPR[name].items(): add(v,X+k,w)
    b=np.unique(F['body'][...,0]); lo=v[b,1].min(); s=c['m']/np.ptp(v[b,1]); v=(v-[0,lo,0])*s
    rig=json.load(open(T+'rigs/default.mhskel')); wj=json.load(open(T+'rigs/default_weights.mhw'))['weights']
    J={k:v[i].mean(0) for k,i in rig['joints'].items()}
    bones=[(k,bb['parent'],J[bb['head']],J[bb['tail']]) for k,bb in rig['bones'].items()]
    return dict(v=v,vt=vt,F=F,bones=bones,weights=wj,joints=J,scale=s,c=c)
if __name__=='__main__':
    for n in CHARS:
        h=build(n); v=h['v']; J=h['joints']; print(n,'rig bones',len(h['bones']),'tights',v[np.unique(h['F']['helper-tights'][...,0])].min(0).round(2),v[np.unique(h['F']['helper-tights'][...,0])].max(0).round(2),'skirt y',v[np.unique(h['F']['helper-skirt'][...,0])][:,1].min().round(2))
