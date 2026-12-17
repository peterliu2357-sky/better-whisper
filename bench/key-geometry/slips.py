"""slips.py make|show <name>  A finger that slips while it taps: lands on one key, lifts over another. Which one is typed?
Play with hid/play.sh, which keeps the timing."""
import sys,json
from cases import X
O='build/out/'
def case(a,b,before,after,held,via='early'):
    """Lands `before` pt short of the border between a and b and lifts `after` pt past it."""
    (x0,y0),(x1,y1)=X[a],X[b]; across=abs(y1-y0)<1
    if across: s=1 if x1>x0 else -1; m=(x0+x1)/2; p=[m-s*before,y0]; q=[m+s*after,y0]
    else: s=1 if y1>y0 else -1; m=(y0+y1)/2+(4.5 if min(y0,y1)<450 else .5); x=(x0+x1)/2; p=[x,m-s*before]; q=[x,m+s*after]
    return dict(a=a,b=b,before=before,after=after,held=held,touch=dict(pts=[[*p,0],[*p,held*.25],[*q,held*.8]],up=held))
def cases():
    C=[]
    for a,b in ('gh','hg','er','re'): C+=[case(a,b,s,m-s,.08) for s in (2,8,14) for m in (6,12,16,18,20,22,26) if m>s]
    C+=[case(a,b,s,m-s,.08) for a,b in ('tg','gt') for s in (2,8) for m in (6,12,16,18,20,22,26) if m>s]
    C+=[case('g','h',8,m-8,h) for h in (.04,.06,.15,.3) for m in (12,16,18,20,22,26)]
    return C
if __name__=='__main__':
    cmd,name=sys.argv[1:3]; C=cases()
    if cmd=='make': json.dump([dict(w=466,h=678,touches=[c['touch']]) for c in C],open(O+name+'-touches.json','w')); print(len(C),'slips')
    else:
        s=[p['begin'] for p in json.load(open(O+name+'-played.json'))]+[1e18]; log=[json.loads(l) for l in open(O+name+'.log')]; R={}
        for c,t,u in zip(C,s,s[1:]):
            got=''.join(e['text'].lower() for e in log if t<=e['t']<u and e['kind']=='insert')
            R.setdefault((c['a'],c['b'],c['held'],c['before']),[]).append((c['before']+c['after'],got or '-'))
        for (a,b,h,s0),r in R.items(): print(f'{a} to {b}, held {int(h*1000):3} ms, lands {s0:2} pt before the border; by how far it slips: '+' '.join(f'{m}:{g}' for m,g in r))
