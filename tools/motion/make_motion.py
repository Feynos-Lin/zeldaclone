"""usage: make_motion.py <cmu-mocap checkout>   (git clone https://github.com/una-dinosauria/cmu-mocap)
Writes assets/motion/motion.json: strides closed into loops, starting as the left foot lands, and long idles."""
import sys, os, json; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from mocap import *
root=sys.argv[1]; M=64
# name: clip, search window (frames at 60 Hz), stride length range (s), contact speed, facing
G=dict(walk=('07_01',20,125,1.0,1.25,.55,'travel'), stroll=('91_29',300,480,1.1,1.45,.55,'travel'), brisk=('08_02',0,150,.85,1.1,.6,'travel'), jog=('104_04',0,99,.5,.85,2.0,'travel'), stride=('127_08',0,70,.5,.8,2.6,'travel'), run=('102_10',0,49,.5,.8,2.6,'travel'),
  back=('09_12',720,880,.95,1.25,.8,'h'), side=('69_42',1360,1500,.9,1.1,.8,'h'), old=('91_10',1290,1420,1.6,1.95,.5,'travel'), limp=('91_21',1380,1610,1.6,2.0,.5,'travel'), drag=('91_25',520,700,1.25,1.5,.5,'travel'), hurt=('91_24',525,790,1.8,2.1,.5,'travel'), stern=('104_28',60,195,.9,1.1,.7,'travel'))
def best(c,lo,hi,t0,t1):
    J=['LeftFoot','RightFoot','LeftLeg','RightLeg','LeftHand','RightHand','LeftForeArm','RightForeArm','Head','LeftToeBase','RightToeBase']; h=c.heading(20); Ri=rot(1,h).transpose(0,2,1); X=np.concatenate([(Ri@(c.p[j]-c.p['Hips'])[...,None])[...,0] for j in J],1); X=np.concatenate([X,c.p['Hips'][:,1:2]*2],1); V=np.gradient(X,c.dt,axis=0)*.06; X=np.concatenate([X,V],1); e=(9,)
    for a in range(lo+1,hi):
        for b in range(a+int(t0/c.dt),min(a+int(t1/c.dt),c.N-2,hi)):
            q=np.linalg.norm(X[a]-X[b]); e=min(e,(q,a,b))
    return e
out={'keys':KEYS,'gaits':{},'idles':{}}
for n,(f,lo,hi,t0,t1,vm,fc) in G.items():
    c=Clip(find(root,f)); c.vm=vm; q,a,b=best(c,lo,min(hi,c.N-2),t0,t1); R,ct,T,V,err=loop(c,a,b,M,fc)
    if fc=='h':      # speed along and across where they face
        yaw=c.heading(40)[a:b].mean(); d=(c.p['Hips'][b]-c.p['Hips'][a])[[0,2]]/T; V=float(d@[np.sin(yaw),np.cos(yaw)]); S=float(d@[-np.cos(yaw),np.sin(yaw)])
    else: S=0.
    # one clean contact span per foot
    for k in(0,1):
        s=np.convolve(np.r_[ct[:,k],ct[:,k],ct[:,k]].astype(float),np.ones(5)/5,'same')[M:2*M]>.5; ct[:,k]=s
    on=[i for i in range(M) if ct[i,0] and not ct[i-1,0]]; r=max(on,key=lambda i:next((j for j in range(M) if not ct[(i+j)%M,0]),M)) if on else 0; R=np.roll(R,-r,0); ct=np.roll(ct,-r,0)
    from scipy.ndimage import gaussian_filter1d as g1; R=g1(R,.7,axis=0,mode='wrap')
    print(n,f,'T%.2f V%.2f S%.2f match %.2f'%(T,V,S,q),'contact L',''.join('#' if x else '.' for x in ct[::2,0]),'R',''.join('#' if x else '.' for x in ct[::2,1]),'py %.3f'%R[:,1].mean(),'foot y min',R[:,I['lfy']].min().round(3),R[:,I['rfy']].min().round(3),'sp %.2f pp %.2f'%(R[:,6].mean(),R[:,3].mean()))
    out['gaits'][n]=dict(T=round(T,4),V=round(V,4),S=round(S,4),cl=ct[:,0].astype(int).tolist(),cr=ct[:,1].astype(int).tolist(),d=np.round(R,4).ravel().tolist())
for n,(f,a,b) in dict(wait=('40_10',5,51.5),still=('82_08',.3,8.3)).items():
    c=Clip(find(root,f),4); a,b=int(a/c.dt),int(b/c.dt); O=c.pose(c.heading(200)[a:b].mean(),np.broadcast_to(np.array([gf(c.p['Hips'][:,k],60)[a:b].mean() for k in(0,2)]),(c.N,2)))[a:b]; h=c.p['Hips'][a:b]; print(n,'wander',np.ptp(h,axis=0).round(2),'yaw',np.ptp(c.heading()[a:b]).round(2),'hands y',O[:,I['ry']].mean().round(2),np.ptp(O[:,I['ry']]).round(2)); out['idles'][n]=dict(dt=round(c.dt*2,4),d=np.round(gf(O,1.5,axis=0)[::2],4).ravel().tolist())
p=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/motion/motion.json'); json.dump(out,open(p,'w'),separators=(',',':')); print(os.path.getsize(p)//1024,'KB')
