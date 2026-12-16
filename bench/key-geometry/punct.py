"""punct.py make|show <name>  What the system keyboard makes of quotes, dashes and dots, after what, and in which fields."""
import json,sys
from cases import X,N,at,DEL,NUM,SPACE,RET
O='build/out/'; C=[]
def typed(s,**k):
    """Taps that type this, changing pages as the system keyboard does."""
    p=[]; numbers=False
    for c in s:
        if c=='<': p.append(DEL); continue
        if c=='\n': p.append(RET); continue
        wanted=c not in X and c!=' '
        if c!=' ' and wanted!=numbers: p.append(NUM); numbers=wanted
        p.append(SPACE if c==' ' else (N if wanted else X)[c])
        if c in " '": numbers=False
    return at(*p,label=s,**k)
def case(name,*steps,**env): C.append({'name':name,'env':{'BENCH_'+k:str(v) for k,v in dict(SMART=1,**env).items()},'steps':list(steps)})
BEFORE=['','a','a ','5','(','[','{','<','-','a -','a—','–','/','a,','a.','a!','“','“a','‘','a\n','我','，','👍','=','*','_','@','#','"',"'",'a "',"$",'&','…','a”']
for b in BEFORE:
    for q in '"\'': case(f'{b!r} then {q}',typed(q),TEXT=b)
for s in ('"a" ',"'a' ","a'a ",'("a")','"\'a\'"','"a," a',"'90","a 'a","5'5\"",'""',"''",'a-"a"','"\n"'): case('type '+repr(s),typed(s))
for b in BEFORE[:9]+['a-','a–','a —','5-','我']: case(f'{b!r} then --',typed('--'),TEXT=b)
for s in ('--a','--','---','----','-----','a--a','5--6','a -- a','a - a ','...','a...','....','a... a','(c)','--<','---<','a"<','a--<-','"<"','...<'): case('type '+repr(s),typed(s))
case('slow --',typed('-'),dict(wait=1.5,label='wait'),typed('-'))
for t in (1,2,3,7,8,9,10): case(f'field type {t}',typed('"a" \'a\' a--a...'),TYPE=t)
case('secure',typed('"a--'),SECURE=1)
C.append({'name':'smart off','env':{},'steps':[typed('"a" a\'a--a...')]})
C.append({'name':'plain','env':{'BENCH_PLAIN':'1'},'steps':[typed('"a" a\'a--a...')]})
E=len(C)
for b,s in (('5-','-'),('5','---'),('5','----'),('a-','-'),('a–','-'),('a—','-'),('..','.'),('5','...'),('.','..'),('a…','.'),('5 ','--'),('٥','--'),('a5','--'),('五','--'),('a ','...')): case(f'{b!r} then {s}',typed(s),TEXT=b)
case('-, a wait, -',typed('-'),dict(wait=2,label='wait'),at(N['-'],label='-'))
case('type 10',typed('"a" a--a...'),TYPE=10); case('capital after …',typed('... a'),CAPITALS=2); case('capital after .”',typed('"a." a'),CAPITALS=2); case('capital after “',typed('"a'),CAPITALS=2)
for a in ('a“','(‘'): case(f'{a!r} then "\'',typed('"\''),TEXT=a)
F=len(C)
for n,e in (('quotes only',dict(QUOTES=2,DASHES=1)),('dashes only',dict(QUOTES=1,DASHES=2)),('asked for in a web address',dict(QUOTES=2,DASHES=2,TYPE=3)),('asked for in email',dict(QUOTES=2,DASHES=2,TYPE=7))): case(n,typed('"a\'a--a...'),**e)
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make': D=C[F:] if 'asked' in name else C[E:F] if 'more' in name else C; json.dump(D,open(O+name+'.json','w')); print(len(D))
    else:
        for c in json.load(open(O+name+'-results.json')): print(c['name'].ljust(24),repr(c['steps'][-1]['text']))
