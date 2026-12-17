"""slips2.py make|show <name>  More about slips: the exact distance, diagonals, going out and back, and what counts after that.
Play with hid/play.sh."""
import sys,json,math
from cases import X,SPACE,DEL,SHIFT,NUM
O='build/out/'; g=X['g']; B=(X['g'][0]+X['h'][0])/2
C=[]
def add(group,label,pts,up): C.append((group,label,dict(pts=pts,up=up)))
def slip(p,v,held=.1): return [[*p,0],[*p,.025],[p[0]+v[0],p[1]+v[1],held*.8]]
for m in (16,16.5,17,17.5,18,18.5): add('g to h, exact',m,slip([B-4,g[1]],(m,0)),.1)
for m in (16,16.5,17,17.5,18,18.5): add('g to b, down, exact',m,slip([X['b'][0]-12,g[1]+25],(0,m)),.1)
for m in (14,16,17,18,20): add('diagonal g towards n',m,slip([B-4,g[1]+22],(m*.7071,m*.7071)),.1)
p=[B-4,g[1]]
add('out 30 and back to g','',[[*p,0],[p[0]+30,p[1],.05],[*p,.1]],.12)
add('out 12 towards h and back','',[[*p,0],[p[0]+12,p[1],.05],[*p,.1]],.12)
add('round a 10 pt circle in h','',[[*p,0]]+[[p[0]+10-10*math.cos(a),p[1]+10*math.sin(a),.02+a*.02] for a in [i*.5 for i in range(1,26)]]+[[p[0]+12,p[1],.3]],.32)
for m in (6,12,16,18,24): add('g to h by 30, then on into j',m,[[*p,0],[p[0]+30,p[1],.05],[(X['h'][0]+X['j'][0])/2+m,p[1],.12]],.15)
for m in (6,12,16,18,24): add('m to delete',m,slip([398-4,560],(m,0)),.1)
for m in (6,12,16,18,24,40): add('c down to space',m,slip([X['c'][0],583],(0,m)),.1)
for m in (6,12,16,18,24,40): add('space up to c',m,slip([X['c'][0],594],(0,-m)),.1)
for m in (30,60): add('z left to shift',m,slip([X['z'][0],560],(-m,0)),.1)
for m in (6,14,16.5,18): add('after a pause of 0.3 s, g to h',m,[[*p,0],[*p,.3],[p[0]+m,p[1],.36]],.4)
for m in (10,16,18): add('very fast, 20 ms',m,slip(p,(m,0),.02),.02)
r=2**-.5
for n,(ux,uy) in (('45 degrees',(r,r)),('30 degrees down',(.866,.5)),('60 degrees down',(.5,.866))):
    for m in (18,19,20,21,22,23,24,25,26,28,30): add('from g '+n,m,slip([B-4,g[1]+10],(m*ux,m*uy)),.1)
for m in (18,20,22,24,26,28): add('45 degrees up from g',m,slip([B-4,g[1]-10],(m*r,-m*r)),.1)
# Once it has changed: back over the border by less than the distance.
q=[B-2,g[1]]
for back in (17,19,21,24,28): add('20 into h, then back by',back,[[*q,0],[*q,.02],[q[0]+20,q[1],.08],[q[0]+20-back,q[1],.14]],.16)
for m in (18,24,30): add('c down to space, from above',m,slip([X['c'][0],575],(0,m)),.1)
for m in (18,24,30): add('s up to w',m,slip([X['w'][0]+10,486],(0,-m)),.1)
for m in (18,24,30,40): add('space right to return',m,slip([388-6,616],(m,0)),.1)
for m in (18,24,30): add('a left of the screen',m,slip([32,504],(-m,0)),.1)
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make': json.dump([dict(w=466,h=678,touches=[t]) for *_,t in C],open(O+name+'-touches.json','w')); print(len(C))
    else:
        s=[p['begin'] for p in json.load(open(O+name+'-played.json'))]+[1e18]; log=[json.loads(l) for l in open(O+name+'.log')]; R={}
        for (n,l,_),t,u in zip(C,s,s[1:]):
            got=''.join('<' if e['kind']=='delete' else e['text'].lower() for e in log if t<=e['t']<u and e['kind'] in('insert','delete')); R.setdefault(n,[]).append(f"{l}:{got or '-'}")
        for n,r in R.items(): print(n.ljust(32),' '.join(r))
