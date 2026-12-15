"""Writes the gestures of PARITY.md as a script for KeyBench.testScript. Outer screen held upright; the same points serve both keyboards."""
import json
X={}
for row,y,x0 in (('qwertyuiop',448,26.7),('asdfghjkl',504,49.5),('zxcvbnm',560,95.3)):
    for i,c in enumerate(row): X[c]=[x0+45.93*i,y]
N=dict(X)
for row,y in (('1234567890',448),('-/:;()$&@"',504)):
    for i,c in enumerate(row): N[c]=[26.7+45.93*i,y]
for i,c in enumerate(".,?!'"): N[c]=[104+64.3*i,560]
S={}
for row,y in (('[]{}#%^*+=',448),('_\\|~<>€£¥•',504)):
    for i,c in enumerate(row): S[c]=[26.7+45.93*i,y]
SHIFT,DEL,NUM,SPACE,RET=[33,560],[432,560],[27,616],[245,616],[428,616]
for d in (X,N,S): d[' ']=SPACE
def taps(s,d=X,**k): return dict(taps=[d[c] for c in s],label=k.pop('label',s),**k)
def at(*p,**k): return dict(taps=list(p),**k)
def hold(p,sec,shots=(),label='hold'): return dict(path=[[*p,0]],up=sec,shot=list(shots),label=label)
def slide(a,b,label,before=0.1,dur=0.15,rest=0.1,shots=()):
    n=6; return dict(path=[[*a,0],[*a,before]]+[[a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n,before+dur*i/n] for i in range(1,n+1)],up=before+dur+rest,shot=list(shots),label=label)
def word(w,label,per=0.12):
    pts=[X[c] for c in w]; path=[[*pts[0],0]]; t=0.05
    for a,b in zip(pts,pts[1:]):
        for i in range(1,6): t+=per/5; path.append([a[0]+(b[0]-a[0])*i/5,a[1]+(b[1]-a[1])*i/5,t])
    return dict(path=path,up=t+.1,label=label)
C=[]
def case(name,*steps,keys=False,**env): C.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=keys))
# Long presses: every key, one picture each while held.
case('accents-letters',*[hold(X[c],1.1,[0.95],c) for c in 'qwertyuiopasdfghjklzxcvbnm'])
case('accents-numbers',at(NUM,label='123'),*[hold(N[c],1.1,[0.95],'n%d'%i) for i,c in enumerate('1234567890-/:;()$&@".,?!\'')])
case('accent-choice',dict(path=[[*X['e'],0],[*X['e'],.8],[X['e'][0]+46,X['e'][1]-50,1.0],[X['e'][0]+92,X['e'][1]-50,1.2]],up=1.4,shot=[1.3],label='slide to an accent'))
case('popup',hold(X['g'],.4,[.12,.3],'g'),hold(X['q'],.4,[.3],'q'),hold(X['p'],.4,[.3],'p'),hold(SPACE,.3,[.25],'space'),hold(DEL,.3,[.25],'delete'),hold(RET,.3,[.25],'return'),hold(SHIFT,.3,[.25],'shift'),at(NUM,label='123'),hold(N['5'],.4,[.3],'5'))
case('slide-keys',slide(X['f'],X['h'],'f slid to h'),slide(X['g'],[X['g'][0],380],'g slid off the top'),slide(X['g'],SPACE,'g slid to space'))
case('shift-slide',slide(SHIFT,X['a'],'shift slid to a'),taps('b'))
case('shift-double',at(SHIFT,SHIFT,held=.06,label='shift twice'),taps('abc'),at(SHIFT,label='shift'),taps('d'))
case('shift-single',at(SHIFT,label='shift'),taps('ab'),at(SHIFT,label='shift again'),at(SHIFT,label='and once more'),taps('c'))
case('number-slide',slide(NUM,N['5'],'123 slid to 5'),taps('t',label='then the t key'))
case('number-space',at(NUM,label='123'),at(N['5'],label='5'),at(SPACE,label='space'),taps('t',label='then the t key'))
case('number-apostrophe',at(NUM,label='123'),at(N["'"],label='apostrophe'),taps('t',label='then the t key'))
for n,c in (('comma',','),('period','.'),('question','?'),('quote','"'),('slash','/'),('at','@')):
    case('number-'+n,at(NUM,label='123'),at(N[c],label=n),taps('t',label='then the t key'))
case('number-return',at(NUM,label='123'),at(RET,label='return'),taps('t',label='then the t key'))
case('double-space',taps('hi  ',held=.08,label='hi and two fast spaces'),taps('a'))
case('double-space-slow',taps('hi '),dict(wait=.6,label='wait'),taps(' '))
case('capitals-sentence',taps('hi',label='hi'),at(NUM,label='123'),at(N['.'],SPACE,label='. and space'),taps('a'),at(RET,label='return'),taps('b'),CAPITALS=2)
case('capitals-words',taps('ab c'),CAPITALS=1)
case('capitals-all',taps('ab c'),CAPITALS=3)
case('smart-quotes',at(NUM,label='123'),at(N['"'],label='quote'),taps('a',label='a or its number'),at(NUM,label='123 again'),at(N['"'],label='quote 2'),at(N['-'],N['-'],label='two dashes'),PLAIN=1)
case('autocorrect',taps('teh ',held=.12),at(DEL,label='delete after the correction',shot=[.5]),taps('helo wrld '),PLAIN=1)
case('contraction',taps('dont im ',held=.12),PLAIN=1)
case('prediction-bar',taps('i wan',held=.12,shot=[1.4]),PLAIN=1,CAPITALS=2)
case('replacement',taps('omw ',held=.12),PLAIN=1)
case('swipe',word('hello','swipe hello'),word('world','swipe world'),at(DEL,label='delete once'),PLAIN=1)
case('swipe-unassisted',word('hello','swipe hello'))
case('trackpad',dict(path=[[*SPACE,0],[*SPACE,.8]]+[[245-12*i,616,.8+.05*i] for i in range(1,9)],up=1.5,shot=[.7,1.3],label='hold space and move left'),taps('x'),TEXT='one two three four')
case('delete-hold-1',hold(DEL,1.0,label='held 1 s'),TEXT=('lorem ipsum dolor sit amet ')*12)
case('delete-hold-4',hold(DEL,5.0,label='held 5 s'),TEXT=('lorem ipsum dolor sit amet ')*12)
case('delete-slide',slide(DEL,[200,560],'delete slid left'),TEXT='one two three four')
case('shift-delete',at(SHIFT,label='shift'),at(DEL,label='delete'),TEXT='one two')
for n in (0,1,2,3,4,5,6,7,8,9,10,11): case(f'type-{n}',dict(wait=.2,label='look',shot=[.1]),keys=True,TYPE=n)
for n in range(0,12): case(f'return-{n}',dict(wait=.2,label='look',shot=[.1]),RETURN=n)
case('return-auto',dict(wait=.2,label='look',shot=[.1]),taps('a',shot=[.6]),AUTO_RETURN=1,RETURN=7)
case('secure',dict(wait=.2,label='look',shot=[.1]),taps('ab'),SECURE=1,keys=True)
case('dark',hold(X['g'],.4,[.3],'g'),hold(SPACE,.3,[.25],'space'),LOOK=1)
# Looked at on the system keyboard only.
case('extra-globe',hold([73,616],1.2,[1.0],'hold the globe'))
case('extra-return',hold(RET,1.2,[1.0],'hold return'),hold([371,616],.3,[.2],'dictation key'))
case('extra-url',hold([345,616],1.2,[1.0],'hold .com'),hold([174,616],1.2,[1.0],'hold full stop'),TYPE=3)
case('extra-email',hold([360,616],1.2,[1.0],'hold full stop'),TYPE=7)
case('extra-capital-accent',at(SHIFT,label='shift'),hold(X['e'],1.1,[.95],'hold E'))
case('extra-caps-look',at(SHIFT,SHIFT,held=.06,label='shift twice',shot=[1.0]))
case('extra-emoji',at([119,616],label='emoji key',shot=[1.5]))
case('extra-tap-prediction',taps('i wan',held=.12),at([233,399],label='tap the middle prediction'),PLAIN=1,CAPITALS=2)
case('extra-popup-timing',hold(X['e'],.9,[.2,.3,.4,.5,.6,.7],'hold e'))
case('extra-undo-correction',taps('teh ',held=.12),at(DEL,label='delete'),dict(wait=.3,label='w',shot=[.2]),at([40,76],label='tap the bubble'),PLAIN=1)
# A finger that slips while typing: down on one key, up a little way into the next. Which end counts?
def slip(a,b,past,label,dur=.06):
    m=(X[a][0]+X[b][0])/2; e=m+(past if X[b][0]>X[a][0] else -past)
    return slide(X[a],[e,X[a][1]],label,before=.02,dur=dur,rest=.02)
case('again-capital-accent',at(SHIFT,label='shift'),hold(X['e'],2,[.8,1.3,1.8],'hold E'),hold(X['a'],2,[1.5],'hold a'))
case('slip',*[slip('f','g',p,f'f slipping {p} pt into g') for p in (4,8,12,18)],*[slip('f','g',p,f'f slipping slowly {p} pt into g',dur=.4) for p in (8,18)],slide([X['f'][0],X['f'][1]+10],[X['f'][0],X['f'][1]+40],'f slipping down to c or v',before=.02,dur=.06,rest=.02))
case('rollover',taps('the quick brown fox',held=.05))
import sys
if __name__=='__main__':
    pick=sys.argv[2:]; json.dump([c for c in C if not pick or any(c['name'].startswith(p) for p in pick)],open(sys.argv[1],'w'))
