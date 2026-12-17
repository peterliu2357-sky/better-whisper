"""thumbs.py make|show <name>  Whole sentences typed by a thumb that lands off the middle of the keys, the same way on both keyboards.
Every letter is shifted by the same distance, or by a random one. Counts the words and letters that come out right.
Play with PAUSE=1.2 hid/play.sh <name> <keyboard> BENCH_IDLE=0.8 BENCH_TEXTS=1 (BENCH_PLAIN=1 for a field that lets the keyboard correct)."""
import sys,json,random,difflib
from cases import X
O='build/out/'
TEXT=['i think there is still something off','i just type as usual on the original keyboard','lets try to match the original one','there is something that is missing here']
# A cell of the plain grid reaches 23 pt to each side, so anything less is typed right without any help.
SHIFTS=(-30,-26,-22,22,26,30)
def probes():
    """The text, what is done to it, and for each letter where the finger lands and how far it rolls before it lifts."""
    P=[]; off=lambda c,dx,dy=0: [X[c][0]+dx,X[c][1]+dy] if c!=' ' else X[c]
    for roll in (0,-8):
        for dx in SHIFTS: P+=[(t,f'{dx:+d}, rolls {roll}',[(off(c,dx),roll) for c in t]) for t in TEXT]
    r=random.Random(7)
    for s,bias,roll in ((11,0,0),(10,-12,0),(10,12,0),(8,-6,-8),(8,0,-12),(10,-12,-8)):
        for k in range(3): P+=[(t,f'random {s}, {bias:+d}, rolls {roll}',[(off(c,r.gauss(bias,s),r.gauss(0,s*.8)),roll*r.uniform(.5,1.5)) for c in t]) for t in TEXT]
    return P
STEP,HELD=.14,.085
def touch(p,roll,at):
    """Down, still for a moment, then a roll while lifting."""
    return dict(pts=[[*p,at]] if not roll else [[*p,at],[*p,at+HELD*.4],[p[0]+roll,p[1],at+HELD*.95]],up=at+HELD)
def right(t,got):
    m=difflib.SequenceMatcher(None,t,got,autojunk=False); return sum(b.size for b in m.get_matching_blocks())
if __name__=='__main__':
    cmd,name=sys.argv[1:3]; P=probes()
    # Names that begin with roll play only the thumbs that roll.
    if name.startswith('roll'): P=[p for p in P if 'rolls -' in p[1] and ('random' in p[1] or '22' in p[1])]
    if cmd=='make':
        json.dump([dict(w=466,h=678,touches=[touch(p,roll,i*STEP) for i,(p,roll) in enumerate(q)]) for _,_,q in P],open(O+name+'-touches.json','w')); print(len(P),'sentences')
    else:
        s=[p['begin'] for p in json.load(open(O+name+'-played.json'))]+[1e18]; log=[json.loads(l) for l in open(O+name+'.log')]; R={}
        for (t,k,_),a,b in zip(P,s,s[1:]):
            got=[e['text'] for e in log if a<=e['t']<b and e['kind']=='text' and e['text']]; got=got[-1].strip().lower().replace('’',"'") if got else ''
            r=R.setdefault(k,[0,0,0,0,[]]); r[0]+=right(t,got); r[1]+=len(t); r[2]+=sum(x==y for x,y in zip(t.split(),got.split())); r[3]+=len(t.split()); r[4].append(got)
        for k,(a,n,w,m,g) in R.items(): print(f'{k:22} letters wrong {n-a:3} of {n}, words right {w:3} of {m}   {g[0]}' + ('' if len(sys.argv)<4 else '\n'+'\n'.join('    '+x for x in g)))
