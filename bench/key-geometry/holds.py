"""holds.py make|make-late|make-why|make-rest|show <name>  Holding keys on the system keyboard: the menus of capitals and of the #+= page, and the space bar as a trackpad."""
import json,sys
from cases import X,N,S,at,hold,taps,SHIFT,NUM,DEL,SPACE,RET
O='build/out/'; SYM=[33,560]
T=at(X['x'],label='x')
C=[]
def case(name,*steps,keys=False,**env): C.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=keys))
case('capitals',*[s for c in 'wertyuioasdghklzcn' for s in (at(SHIFT,label='shift'),hold(X[c],1.1,[.95],c.upper()))])
case('caps-lock',at(SHIFT,SHIFT,held=.06,label='shift twice'),hold(X['e'],1.1,[.95],'E locked'),taps('a'))
case('signs',at(NUM,label='123'),at(SYM,label='#+='),*[hold(S.get(c) or N[c],1.1,[.95],'s%d'%i) for i,c in enumerate("[]{}#%^*+=_\\|~<>€£¥•.,?!'")])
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
# The menus of capitals come later than those of small letters, except with caps lock.
D=[]
def late(name,*steps,**env): D.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=False))
late('capital-menus',*[s for c in 'wertyuioasdghklzcn' for s in (at(SHIFT,label='shift'),hold(X[c],2.1,[1.95],c.upper()))])
late('when-shift',*[s for t in (1.4,1.5,1.6,1.7) for s in (at(SHIFT,label='shift'),hold(X['e'],t+.15,[t],f'E {t}'))])
late('when-auto',*[s for t in (.45,.55,.65,.95,1.4,1.6) for s in (hold(X['e'],t+.15,[t],f'auto {t}'),at(DEL,label='delete'))],CAPITALS=2)
late('when-lock',at(SHIFT,SHIFT,held=.06,label='shift twice'),*[hold(X['e'],t+.15,[t],f'lock {t}') for t in (.45,.55,.65)])
late('when-small',*[hold(X['e'],t+.15,[t],f'small {t}') for t in (.45,.55,.65)])
late('when-lock-all',at(SHIFT,SHIFT,held=.06,label='shift twice'),*[hold(X[c],1.1,[.95],'lock '+c) for c in 'wertyuioasdghklzcn'])
# What makes the menu come late: what was touched before, and how long before.
W=[]
def why(name,*steps,**env): W.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=False))
E=lambda t,label='E': hold(X['e'],t+.2,[t],f'{label} {t}')
why('small-after-delete',taps('aa'),at(DEL,label='delete'),E(.7))
why('small-after-delete-2',taps('aaa'),at(DEL,DEL,label='delete twice'),E(.7))
why('auto-first',E(.7),CAPITALS=2)
why('auto-after-stop',taps('aa'),at(NUM,label='123'),at(N['.'],label='.'),at(SPACE,label='space'),E(.7),CAPITALS=2)
why('auto-after-delete',taps('a'),at(DEL,label='delete'),E(.7),CAPITALS=2)
why('shift-off',at(SHIFT,label='shift'),at(SHIFT,label='shift again, later'),E(.7))
why('auto-shift-off',at(SHIFT,label='shift'),E(.7),CAPITALS=2)
why('shift-typed',at(SHIFT,label='shift'),taps('a'),E(.7))
why('all-capitals',E(.7),CAPITALS=3)
why('small-times',*[E(t) for t in (.25,.3,.35,.4,.45)])
# How long shift and delete make it late.
P=[]
def rest(name,*steps,**env): P.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=False))
for sec in (1,2,4,8): rest(f'shift-{sec}',at(SHIFT,label='shift'),dict(wait=sec,label='wait'),E(.7)); rest(f'delete-{sec}',taps('aa'),at(DEL,label='delete'),dict(wait=sec,label='wait'),E(.7))
rest('lock-slow',at(SHIFT,SHIFT,held=.06,label='shift twice'),dict(wait=2,label='wait'),E(.7))
rest('lock-delete',at(SHIFT,SHIFT,held=.06,label='shift twice'),taps('aa'),at(DEL,label='delete'),E(.7))
rest('signs-after-delete',at(NUM,label='123'),taps('11',d=N),at(DEL,label='delete'),hold(N['$'],.9,[.7],'E 0.7'))
rest('space',taps('a'),at(SPACE,label='space'),E(.7))
rest('return',taps('a'),at(RET,label='return'),E(.7))
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd in ('make','make-late','make-why','make-rest'): json.dump({'make':C,'make-late':D,'make-why':W,'make-rest':P}[cmd],open(O+name+'.json','w')); print(name)
    else:
        for c in json.load(open(O+name+'-results.json')): print(c['name'].ljust(16),' | '.join(f"{s['step']}: {s['text']!r}" for s in c['steps']))
