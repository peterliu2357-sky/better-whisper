"""holds.py make|show <name>  Holding keys on the system keyboard: the menus of capitals and of the #+= page, and the space bar as a trackpad."""
import json,sys
from cases import X,N,S,at,hold,taps,SHIFT,NUM,DEL,SPACE
O='build/out/'; SYM=[33,560]
T=at(X['x'],label='x')
C=[]
def case(name,*steps,keys=False,**env): C.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=keys))
case('capitals',*[s for c in 'wertyuioasdghklzcn' for s in (at(SHIFT,label='shift'),hold(X[c],1.1,[.95],c.upper()))])
case('caps-lock',at(SHIFT,SHIFT,held=.06,label='shift twice'),hold(X['e'],1.1,[.95],'E locked'),taps('a'))
case('signs',at(NUM,label='123'),at(SYM,label='#+='),*[hold(S[c],1.1,[.95],'s%d'%i) for i,c in enumerate("[]{}#%^*+=_\\|~<>€£¥•.,?!'")])
def choose(p,moves,label,sec=.8,TEXT=None):
    path=[[*p,0],[*p,sec]]; t=sec
    for q in moves:
        t+=.2; path.append([*q,t])
    return dict(path=path,up=t+.3,shot=[sec-.05,t+.2],label=label)
e=X['e']
case('menu-key',choose(e,[[e[0]+20,e[1]]],'20 right on the key'),choose(e,[[e[0]+60,e[1]]],'60 right along the row'),choose(e,[[e[0]+60,e[1]+60]],'below'),choose(e,[[e[0]+200,e[1]-60]],'four to the right'),choose(e,[[e[0]+60,e[1]-150]],'far above'))
case('menu-123',at(NUM,label='123'),hold(N['$'],.9,[.8],'dollar'),taps('t',label='t'))
case('menu-quote',at(NUM,label='123'),hold(N["'"],.9,[.8],'apostrophe'),taps('t',label='t'))
A='one two three four five'
def pad(label,moves,sec=.8,shot=()): 
    path=[[*SPACE,0],[*SPACE,sec]]; t=sec
    for dx,dy,d in moves:
        a=path[-1]
        for i in range(1,9): path.append([a[0]+dx*i/8,a[1]+dy*i/8,t+d*i/8])
        t+=d
    return dict(path=path,up=t+.2,shot=list(shot),label=label)
for dx in (-8,-16,-30,-60,-100,-160): case(f'pad {dx}',pad('slide',[(dx,0,.5)]),T,TEXT=A)
case('pad -100 slow',pad('slide',[(-100,0,2.0)]),T,TEXT=A)
case('pad -100 fast',pad('slide',[(-100,0,.12)]),T,TEXT=A)
case('pad back',pad('slide',[(-100,0,.5),(100,0,.5)]),T,TEXT=A)
for dy in (-10,-20,-40,-80): case(f'pad up {-dy}',pad('slide',[(0,dy,.5)]),T,TEXT='aaaa bbbb\ncccc dddd\neeee ffff\ngggg hhhh')
case('pad timing',pad('hold',[(-1,0,.1)],sec=1.0,shot=[.2,.3,.4,.5,.6,.7]),T,TEXT=A)
case('pad early',pad('slide at once',[(-100,0,.5)],sec=.1),T,TEXT=A)
case('pad still',pad('held still',[(0,0,.1)]),T,TEXT=A)
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make': json.dump(C,open(O+name+'.json','w')); print(len(C))
    else:
        for c in json.load(open(O+name+'-results.json')): print(c['name'].ljust(16),' | '.join(f"{s['step']}: {s['text']!r}" for s in c['steps']))
