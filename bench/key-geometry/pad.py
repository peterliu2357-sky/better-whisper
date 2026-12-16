"""pad.py make|show <name>  The space bar as a trackpad: how far the cursor goes for how far and how fast the finger goes.
`show` gives, for each slide, where the finger and the caret were at the same times."""
import json,sys
from cases import SPACE,NUM,N,X,at
from holds import pad
O='build/out/'
LINE='the quick brown fox jumps over it'
PAGE='The quick brown fox jumps over the lazy dog and then goes on to look for another one, because it was not tired at all.\nA short line.\nThen a longer one again, which goes on until it has to be broken in two.'
C=[]
def case(name,step,**env): C.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in {'FONT':17,**env}.items()},steps=[dict(wait=.3,label='wait'),step,dict(wait=.6,label='wait')],keys=False))
for sec in (.2,.5,1.5,4): case(f'left 160 in {sec}',pad('slide',[(-160,0,sec)]),TEXT=LINE)
case('left 40 in 1',pad('slide',[(-40,0,1)]),TEXT=LINE)
case('beyond and back',pad('slide',[(-230,0,.8),(60,0,.8)]),TEXT=LINE)
case('left, rest, left',pad('slide',[(-60,0,.4),(0,0,.5),(-60,0,.4)]),TEXT=LINE)
case('large letters',pad('slide',[(-160,0,1.5)]),TEXT='the quick brown fox',FONT=30)
for dy in (-20,-40,-80,-150): case(f'up {-dy}',pad('slide',[(0,dy,.8)]),TEXT=PAGE,HEIGHT=260)
case('up and down',pad('slide',[(0,-80,.8),(0,80,.8)]),TEXT=PAGE,HEIGHT=260)
case('emoji',pad('slide',[(-120,0,1.5)]),TEXT='one \U0001F600 two \U0001F468\u200d\U0001F469\u200d\U0001F467 three')
case('look light',pad('slide',[(-30,0,.4)],sec=1.0,shot=(.45,.5,.55,.6,.65,.7,.9,1.3)),TEXT=LINE)
case('look dark',pad('slide',[(-30,0,.4)],sec=1.0,shot=(.45,.9,1.3)),TEXT=LINE,LOOK=1)
for sec in (.4,.45,.5,.55): case(f'still for {sec}',dict(path=[[*SPACE,0]],up=sec,label='slide'),TEXT=LINE)
# A finger that moves a little before the time is up.
for dx in (4,8,12,20): case(f'early {dx}',dict(path=[[*SPACE,0],[*SPACE,.1],[SPACE[0]-dx,SPACE[1],.2],[SPACE[0]-dx,SPACE[1],.9],[SPACE[0]-dx-80,SPACE[1],1.4]],up=1.6,shot=[.85],label='slide'),TEXT=LINE)
C.append(dict(name='on 123',env={'BENCH_TEXT':LINE,'BENCH_FONT':'17'},steps=[at(NUM,N['5'],label='123 and 5'),pad('slide',[(-40,0,.4)]),at(X['t'],label='the t key')],keys=False))
D=[]
def more(name,*a,**k): case(name,*a,**k); D.append(C.pop())
for sec in (.15,.2,.25,.3,.35): more(f'still for {sec}',dict(path=[[*SPACE,0]],up=sec,label='slide'),TEXT=LINE)
for sec in (.25,.3,.35,.4,.5): more(f'slide after {sec}',pad('slide',[(-60,0,.6)],sec=sec),TEXT=LINE)
more('beyond the start of a line',pad('slide',[(-250,0,1.2),(60,0,.8)]),TEXT=PAGE,HEIGHT=260)
more('up, then beyond the end',pad('slide',[(0,-40,.8),(150,0,1),(-60,0,.8)]),TEXT=PAGE,HEIGHT=260)
more('up, then beyond the end of a full line',pad('slide',[(0,-80,.8),(200,0,1),(-60,0,.8)]),TEXT=PAGE,HEIGHT=260)
more('beyond the top',pad('slide',[(0,-170,1.6),(0,40,.6)]),TEXT=PAGE,HEIGHT=260)
for dy in (14,18): more(f'early {dy} up',dict(path=[[*SPACE,0],[*SPACE,.1],[SPACE[0],SPACE[1]-dy,.2],[SPACE[0],SPACE[1]-dy,.9],[SPACE[0]-80,SPACE[1]-dy,1.4]],up=1.6,label='slide'),TEXT=LINE)
more('early 16',dict(path=[[*SPACE,0],[*SPACE,.1],[SPACE[0]-16,SPACE[1],.2],[SPACE[0]-16,SPACE[1],.9],[SPACE[0]-96,SPACE[1],1.4]],up=1.6,label='slide'),TEXT=LINE)
LONG='the quick brown fox jumps over it and on to it'
F=[]
def fast(dx,sec): more(f'{dx} in {sec}',pad('slide',[(-dx,0,sec)],sec=.8) ,TEXT=LONG); F.append(D.pop())
for dx,sec in ((20,.05),(20,.1),(40,.1),(40,.2),(80,.1),(80,.2),(80,.3),(80,.4),(100,.125),(110,.4),(160,.3),(160,.5),(160,.8)): fast(dx,sec)
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if name.endswith('more'): C=D
    if name.endswith('fast'): C=F
    if cmd=='make': json.dump(C,open(O+name+'.json','w')); print(len(C))
    else:
        log=[json.loads(l) for l in open(O+name+'.log')]
        for c,one in zip(C,json.load(open(O+name+'-results.json'))):
            s=next(s for s in one['steps'] if s['step']=='slide'); path=c['steps'][1]['path']; print('##',c['name'],'->',repr(s['text'])[:60])
            def finger(t):
                for a,b in zip(path,path[1:]):
                    if a[2]<=t<=b[2]: k=(t-a[2])/((b[2]-a[2]) or 1); return (a[0]+(b[0]-a[0])*k-SPACE[0],a[1]+(b[1]-a[1])*k-SPACE[1])
                return (path[-1][0]-SPACE[0],path[-1][1]-SPACE[1])
            print('  '.join('%.2f: %.0f,%.0f > %s'%(e['t']-s['begin'],*finger(e['t']-s['begin']),e['text'].replace('+0 at ','@')) for e in log if e['kind']=='cursor' and s['begin']<=e['t']<=s['end']))
