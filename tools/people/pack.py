"""copies finished characters + textures into the game and writes import settings"""
import os,shutil,glob,cv2,sys,json
P=os.path.dirname(os.path.abspath(__file__))+'/'; R=os.path.abspath(P+'../..')+'/'; A=R+'assets/people/'
sys.path.insert(0,P); 
for d in('full','lite','tex'): os.makedirs(A+d,exist_ok=True)
who=sys.argv[1].split(',')
def cp(a,b):
    if os.path.exists(a) and (not os.path.exists(b) or os.path.getmtime(a)>os.path.getmtime(b)): shutil.copy(a,b)
def imp(f,normal=False,limit=0):
    if os.path.exists(f+'.import'): return
    res='res://'+f[len(R):]
    open(f+'.import','w').write(f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="{res}"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/lossy_quality=0.7\ncompress/normal_map={1 if normal else 0}\nmipmaps/generate=true\nroughness/mode=0\nprocess/size_limit={limit}\ndetect_3d/compress_to=0\n')
FULL=('hero','guard','lady','child','warden')
for n in who:
    if n in FULL: cp(P+f'glb/{n}.glb',A+f'full/{n}.glb')
    cp(P+f'glb/{n}_lite.glb',A+f'lite/{n}.glb')
    for t in 'anr':
        s=P+f'out/{n}_skin_{t}.jpg'
        if not os.path.exists(s): continue
        if n in FULL: cp(s,A+f'full/{n}_skin_{t}.jpg'); imp(A+f'full/{n}_skin_{t}.jpg',t=='n')
        o=A+f'lite/{n}_skin_{t}.jpg'
        if not os.path.exists(o) or os.path.getmtime(s)>os.path.getmtime(o): im=cv2.imread(s); cv2.imwrite(o,cv2.resize(im,(1024,1024) if n in FULL else (2048,2048),interpolation=cv2.INTER_AREA),[1,90])
        imp(o,t=='n')
    for f in glob.glob(P+f'out/{n}_*.png'): cp(f,A+'tex/'+os.path.basename(f)); imp(A+'tex/'+os.path.basename(f))
G=json.load(open(P+'glb/materials.json')); cp(P+'glb/materials.json',A+'materials.json'); cp(P+'glb/tiles.json',A+'tiles.json')
for q in('wear.png','crease_n.png','pores_n.jpg'): cp(P+'out/'+q,A+'tex/'+q); imp(A+'tex/'+q)
for k in G: 
    if os.path.exists(P+f'out/{k}_a.jpg'): cp(P+f'out/{k}_a.jpg',A+f'tex/{k}_a.jpg'); imp(A+f'tex/{k}_a.jpg')
for f in set(G.values()):
    for t in 'nr':
        if os.path.exists(P+f'out/{f}_{t}.jpg'): cp(P+f'out/{f}_{t}.jpg',A+f'tex/{f}_{t}.jpg'); imp(A+f'tex/{f}_{t}.jpg',t=='n')
for f in glob.glob(R+'assets/materials/*.*'):
    if not f.endswith('.import'): imp(f,'_n.' in f)
for f in glob.glob(A+'*/*.glb'):
    if not os.path.exists(f+'.import'):
        open(f+'.import','w').write(f'[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="res://{f[len(R):]}"\n\n[params]\n\nnodes/root_type=""\nnodes/apply_root_scale=true\nmeshes/ensure_tangents=true\nmeshes/generate_lods={"false" if "/full/" in f else "true"}\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=0\nskins/use_named_skins=true\nanimation/import=false\n')
