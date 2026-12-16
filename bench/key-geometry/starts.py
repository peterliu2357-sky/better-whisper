"""starts.py make|show <name>  Where the borders are when a word has yet to begin: in an empty field and after a space.
Closed and upright. The prefix is typed in the middle of its keys, then one tap falls near the border."""
import sys,json
from cases import X
from taps import O
PAIRS=[a+b for r in ('qwertyuiop','asdfghjkl','zxcvbnm') for a,b in zip(r,r[1:])]; PRE=['a ','is ']
def probes(): return [(a,b,p,[(X[a][0]+X[b][0])/2+d,X[a][1]],d) for p in PRE for a,b in PAIRS for d in (-9,-6,-3,0,3,6,9)]
if __name__=='__main__':
    cmd,name=sys.argv[1:3]; P=probes(); at=lambda c:X['space' if c==' ' and 'space' in X else c]
    if cmd=='make':
        json.dump([{'points':[at(c) for c in p]+[q],'times':[i*.13 for i in range(len(p)+1)],'held':.12} for a,b,p,q,d in P],open(O+name+'-taps.json','w')); print(len(P),'probes')
    else:
        s=json.load(open(O+name+'-starts.json'))+[1e18]; log=[json.loads(l) for l in open(O+name+'.log')]; R={}
        for (a,b,p,q,d),t,u in zip(P,s,s[1:]):
            ev=[e['text'] for e in log if t<=e['t']<u and e['kind']=='insert' and len(e['text'])==1]
            R.setdefault((p,a+b),[]).append(ev[-1].lower() if len(ev)==len(p)+1 else '?')
        for p in PRE: print(repr(p),' '.join(f"{k[1]}{-10.5+3*r.count(k[1][0]):+.0f}{'' if set(r)<=set(k[1]) else '?'+''.join(r)}" for k,r in R.items() if k[0]==p))
