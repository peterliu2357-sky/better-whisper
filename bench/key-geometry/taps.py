"""Taps for KeyBench.testTaps and what they typed.
The player leaves out the pauses between touches, so its pace is set by how long each is held, and only roughly.
Every batch therefore begins and ends with two taps on a key that surely types, and the rest are placed between them."""
import json
O='build/out/'
def write(name,points,anchor,held=0.09,size=56):
    batches=[]
    for i in range(0,len(points),size):
        p=[anchor,anchor]+points[i:i+size]+[anchor,anchor]
        batches.append({'points':p,'times':[round(j*(held+.01),3) for j in range(len(p))],'held':held})
    json.dump(batches,open(O+name+'-taps.json','w'))
def read(name):
    """[(point, [texts])], and the largest distance of a text from its tap in taps (below 0.5 is unambiguous)."""
    batches=json.load(open(O+name+'-taps.json')); starts=json.load(open(O+name+'-starts.json'))+[1e18]
    log=[json.loads(l) for l in open(O+name+'.log')]
    out=[];worst=0;full=0
    for b,s,end in zip(batches,starts,starts[1:]):
        ev=[(e['t'],'del' if e['kind']=='delete' else e['text']) for e in log if s<=e['t']<end]; n=len(b['points'])
        if len(ev)==n: full+=1; got=[[t] for _,t in ev]
        else:
            got=[[] for _ in range(n)]
            if len(ev)>3:
                a,z=ev[0][0],ev[-1][0]; drift=0.0
                for t,x in ev:
                    q=(t-a)/(z-a)*(n-1)-drift; i=max(0,min(n-1,round(q))); worst=max(worst,abs(q-i)); drift+=.4*(q-i); got[i].append(x)
            else: got=[['?'] for _ in range(n)]
        out+=list(zip(b['points'],got))[2:-2]
    return out,worst,full,len(batches)
def flips(line,axis):
    """Where along a line of taps the typed key changes: (at, before, after)."""
    r=[]
    for (p,a),(q,b) in zip(line,line[1:]):
        a,b=''.join(a).lower(),''.join(b).lower()
        if a!=b: r.append(((p[axis]+q[axis])/2,a,b))
    return r
