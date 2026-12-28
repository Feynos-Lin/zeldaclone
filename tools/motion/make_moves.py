"""usage: make_moves.py <cmu-mocap checkout>. Sword cuts, heavy blows and the roll from real recordings
(CMU subjects 2, 79, 90, 124), retimed: `t` maps seconds in the game to seconds in the recording.
Adds them to assets/motion/motion.json (run make_motion.py first)."""
import sys, os, json; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from mocap import *
from scipy.interpolate import PchipInterpolator as PC
root=sys.argv[1]; HERE=os.path.dirname(os.path.abspath(__file__)); P=HERE+'/../../assets/motion/motion.json'
# name: clip, [(game s, clip s)], (from,to) clip seconds whose average heading is "forward", heading nudge, whip
MV=dict(
 cut=('02_08',[(0,5.72),(.20,6.02),(.38,6.45),(.47,6.80),(.56,7.12),(.72,7.42),(.95,7.62),(1.2,7.8)],(6.2,7.2),0.,1.),
 back=('02_09',[(0,1.05),(.18,1.45),(.34,1.80),(.43,2.02),(.52,2.22),(.68,2.45),(.95,2.62),(1.2,2.7)],(1.4,2.3),0.,1.),
 chop=('79_01',[(0,.42),(.22,.62),(.44,.90),(.53,1.00),(.60,1.09),(.80,1.25),(1.05,1.45),(1.4,1.7)],(.6,1.2),0.,.9),
 heavy=('124_07',[(0,1.9),(.30,2.30),(.55,2.62),(.66,2.76),(.74,2.86),(.84,2.98),(1.05,3.20),(1.35,3.40),(1.7,3.55)],(2.3,2.9),0.,1.),
 smash=('79_01',[(0,2.05),(.5,2.42),(.88,2.72),(1.0,2.86),(1.10,2.96),(1.4,3.2),(1.8,3.5),(2.2,3.8)],(2.4,3.0),0.,.9),
 roll=('90_34',[(0,2.55),(.10,2.95),(.30,3.35),(.50,3.75),(.66,4.05),(.80,4.30),(.95,4.6)],(2.0,2.6),0.,0.))
SINK=dict(cut=(.52,.05,.10,.10),back=(.43,.08,.14,.12),chop=(.57,.12,.20,.14),heavy=(.74,.05,.08,.12),smash=(1.02,.12,.22,.14))
j=json.load(open(P)); j['moves']={}; dbg={}
for n,(f,t,hd,nud,whip) in MV.items():
    c=Clip(find(root,f),1); h=c.heading(50 if n!='roll' else 4); a,b=(int(x/c.dt) for x in hd); yaw=h[a:b].mean()+nud
    path=c.p['Hips'][:,[0,2]]; sm=gf(path,int(.18/c.dt),axis=0); O=c.pose(yaw,sm); blade(c,O,yaw)
    T=np.array(t); u=np.arange(0,T[-1,0]+1e-6,1/60); w=np.clip(PC(T[:,0],T[:,1])(u),0,(c.N-2)*c.dt)/c.dt; i=w.astype(int); fr=(w-i)[:,None]; o0=O.copy()
    for k in(4,7,10,I['lfw'],I['rfw']): O[:,k]=np.unwrap(O[:,k])
    if n=='roll': O[:,3]=np.unwrap(O[:,3]); 
    R=O[i]*(1-fr)+O[i+1]*fr; path=sm[i]*(1-fr)+sm[i+1]*fr; d=path-path[0]; s,co=np.sin(yaw),np.cos(yaw); fwd=d@[s,co]; side=d@[-co,s]
    # the blade whips straight as the arm comes through, instead of staying cocked at the wrist
    hand=R[:,12:15]; v=np.gradient(gf(hand,1,axis=0),1/60,axis=0); q=R[:,I['qrx']:I['qrx']+3]; sp=np.linalg.norm(v,axis=1); arm=hand/np.linalg.norm(hand,axis=1,keepdims=True); B=R[:,15:18]/np.linalg.norm(R[:,15:18],axis=1,keepdims=True)
    k=whip*gf(np.clip((sp-2.2)/3.5,0,1),2)[:,None]; lead=arm+.35*np.divide(v,np.maximum(sp,1)[:,None]); lead/=np.linalg.norm(lead,axis=1,keepdims=True); B=B*(1-k)+lead*k; B/=np.linalg.norm(B,axis=1,keepdims=True); R[:,15:18]=gf(B,1.2,axis=0)
    pk=SINK.get(n)
    if pk:           # drop the weight into the blow and lean after it
        t0,dy,sp_,pz=pk; e=np.where(u<t0,np.exp(-((u-t0)/.13)**2),np.exp(-((u-t0)/.34)**2)); R[:,1]-=dy*(.35+.65*e); R[:,6]+=sp_*e; R[:,2]+=pz*e
    if n in('chop','smash'):
        t0=pk[0]; e=(np.clip((u-t0)/.07,0,1)*(1-np.clip((u-t0-.42)/.4,0,1)))[:,None]*.85; dn=np.array([[-.05,-.50,.86]]); B=R[:,15:18]*(1-e)+dn*e; R[:,15:18]=B/np.linalg.norm(B,axis=1,keepdims=True)
    R=gf(R,.8,axis=0); R[:,I['gr']]=1; R[:,I['gl']]=.9; tip=R[:,12:15]+R[:,15:18]*.85; Y=R[:,4]+R[:,7]; wx=tip[:,0]*np.cos(Y)+tip[:,2]*np.sin(Y); wz=-tip[:,0]*np.sin(Y)+tip[:,2]*np.cos(Y); tv=np.linalg.norm(np.gradient(np.stack([wx,tip[:,1],wz],1),1/60,axis=0),axis=1)
    print(n,'len %.2f peak tip %.1f m/s at %.2f; >55%% from %.2f to %.2f; root fwd %.2f side %.2f; pelvis yaw %.2f..%.2f'%(u[-1],tv.max(),u[tv.argmax()],*u[np.flatnonzero(tv>.55*tv.max())[[0,-1]]],fwd[-1],side[-1],R[:,4].min(),R[:,4].max()), 'pitch end %.2f'%R[-1,3])
    j['moves'][n]=dict(d=np.round(R,4).ravel().tolist(),fwd=np.round(fwd,4).tolist()); t2=np.linspace(0,len(R)-1,14).astype(int); dbg[n]=R[t2]
json.dump(j,open(P,'w'),separators=(',',':')); json.dump([dict(name=n,rows=np.round(r,4).tolist()) for n,r in dbg.items()],open('/tmp/clip.json','w'))
