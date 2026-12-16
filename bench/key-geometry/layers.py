"""layers.py make|show <name>  After which keys of the 123 and #+= pages the letters come back, and what becomes of quotes and dashes."""
import json,sys
from cases import X,N,S,at,hold,SHIFT,DEL,NUM,SPACE,RET
O='build/out/'; SYM=[33,560]   # #+= on the 123 page, 123 on the #+= page
C=[]
def case(name,*steps,**env): C.append({'name':name,'env':{'BENCH_'+k:str(v) for k,v in env.items()},'steps':list(steps)})
T=at(X['t'],label='t')
for kind in (0,1,2,3,7,9,10):   # default, ascii, numbers and punctuation, url, email, twitter, web search
    case(f'apostrophe-{kind}',at(NUM,label='123'),at(N["'"],label="'"),T,TYPE=kind)
for c in N:
    if c==' ' or c in X: continue
    case('123 '+c,at(NUM,label='123'),at(N[c],label=c),T)
for c in S:
    if c==' ' or c in X: continue
    case('#+= '+c,at(NUM,label='123'),at(SYM,label='#+='),at(S[c],label=c),T)
case('123 space',at(NUM,label='123'),at(SPACE,label='space'),T)
case('123 5 space',at(NUM,label='123'),at(N['5'],label='5'),at(SPACE,label='space'),T)
case('123 two spaces',at(NUM,label='123'),at(N['5'],SPACE,SPACE,label='5 and two spaces'),T)
case('123 return',at(NUM,label='123'),at(RET,label='return'),T)
case('123 delete',at(NUM,label='123'),at(DEL,label='delete'),T,TEXT='abc')
case('123 delete, space',at(NUM,label='123'),at(DEL,label='delete'),at(SPACE,label='space'),T,TEXT='abc')
case('#+= space',at(NUM,label='123'),at(SYM,label='#+='),at(SPACE,label='space'),T)
case('#+= return',at(NUM,label='123'),at(SYM,label='#+='),at(RET,label='return'),T)
case('#+= apostrophe',at(NUM,label='123'),at(SYM,label='#+='),at(N["'"],label="'"),T)
case('word apostrophe',at(NUM,label='123'),at(N["'"],label="'"),T,TEXT='don')
case('digit apostrophe',at(NUM,label='123'),at(N['5'],label='5'),at(N["'"],label="'"),T)
case('apostrophe, capital',at(NUM,label='123'),at(N["'"],label="'"),T,CAPITALS=2)
case('held apostrophe',at(NUM,label='123'),hold(N["'"],1.0,label="' held"),T)
# When exactly space brings the letters back.
E=len(C); K={'123':NUM,'#+=':SYM,'ret':RET,'del':DEL,'sp':SPACE,'abc':NUM}
def keys(s,**env): case(s+(' (numbers field)' if env.get('TYPE')==2 else ''),*[at(K.get(k) or N.get(k) or S[k],label=f'{i} {k}') for i,k in enumerate(s.split())],T,**env)
for s in ('123 sp sp','123 sp 5 sp','123 ret sp','123 5 ret sp','123 5 #+= sp','123 5 abc 123 sp','123 #+= % 123 sp','123 #+= 123 sp','123 sp ret','123 5 ret','123 del ret sp'): keys(s)
for s in ("'",'sp','5 sp','ret',"5 ret"): keys(s,TYPE=2)
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make': D=C[E:] if 'space' in name else C; json.dump(D,open(O+name+'.json','w')); print(len(D))
    else:
        for c in json.load(open(O+name+'-results.json')):
            last=c['steps'][-1]['text'].lower(); print(c['name'].ljust(22),repr(c['steps'][-1]['text'][-8:]).ljust(14),'letters' if last.endswith('t') else 'stays')
