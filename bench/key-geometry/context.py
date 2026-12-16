"""context.py make|show <name>  Does what was typed before move a boundary? The prefix is typed by taps in the middle of keys,
then one tap falls near the boundary; the field is emptied after each."""
import sys,json
from cases import X
from taps import O
# boundary between two keys, probed after each of these prefixes
T=[('e','r',['th','fo','']),('w','e',['th','ho','']),('u','i',['q','th','']),('y','u',['q','the','']),('g','h',['t','n','']),('o','p',['t','hel','']),('a','s',['th','i','']),('n','m',['a','fro',''])]
V=[('e','d',['th','an','']),('g','b',['n','a',''])]
def probes():
    P=[]
    for a,b,ps in T:
        mid=(X[a][0]+X[b][0])/2
        for p in ps: P+=[(a,b,p,0,[mid+d,X[a][1]],d) for d in range(-18,19,3)]
    for a,b,ps in V:
        x=(X[a][0]+X[b][0])/2; mid=(X[a][1]+X[b][1])/2
        for p in ps: P+=[(a,b,p,1,[x,mid+d],d) for d in range(-18,19,3)]
    return P
if __name__=='__main__':
    cmd,name=sys.argv[1:3]; P=probes()
    if cmd=='make':
        json.dump([{'points':[X[c] for c in p]+[q],'times':[i*.13 for i in range(len(p)+1)],'held':.12} for a,b,p,_,q,d in P],open(O+name+'-taps.json','w')); print(len(P),'probes')
    else:
        s=json.load(open(O+name+'-starts.json'))+[1e18]; log=[json.loads(l) for l in open(O+name+'.log')]; R={}
        for (a,b,p,ax,q,d),t,u in zip(P,s,s[1:]):
            ev=[e['text'] for e in log if t<=e['t']<u and e['kind']=='insert' and len(e['text'])==1]
            R.setdefault((a,b,p),[]).append((d,ev[-1][-1:].lower() if len(ev)==len(p)+1 and ''.join(ev[:-1]).lower()==p else '?'))
        for (a,b,p),r in R.items():
            n=sum(1 for _,c in r if c==a); line=''.join(c for _,c in r)
            print(f'{a}|{b} after {p!r:6} {line}  boundary {-19.5+3*n:+.1f} pt from the middle')
