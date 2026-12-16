"""fields.py make|show <name>  The extra keys in fields for web addresses, email, posts and web search: where they are, what they type and what holding them offers."""
import json,sys
from cases import X,N,at,hold,SHIFT,NUM,DEL
O='build/out/'; SYM=[33,560]
DOT,SLASH,COM=[184,616],[268,616],[352,616]       # web address
MAIL_AT,MAIL_DOT=[326,616],[372,616]              # email
POST_AT,POST_HASH=[349,616],[395,616]             # posts
SEARCH_DOT=[326,616]                              # web search
T=at(X['t'],label='t')
C=[]
def case(name,*steps,keys=False,**env): C.append(dict(name=name,env={'BENCH_'+k:str(v) for k,v in env.items()},steps=list(steps),keys=keys))
def choose(p,q,label,sec=.8):
    return dict(path=[[*p,0],[*p,sec],[(p[0]+q[0])/2,(p[1]+q[1])/2,sec+.15],[*q,sec+.3]],up=sec+.6,shot=[sec-.05,sec+.5],label=label)
for n in (3,7,9,10):
    case(f'page-{n}-123',at(NUM,label='123'),keys=True,TYPE=n)
    case(f'page-{n}-signs',at(NUM,label='123'),at(SYM,label='#+='),keys=True,TYPE=n)
case('url-taps',at(DOT,label='dot'),at(SLASH,label='slash'),at(COM,label='com'),T,TYPE=3)
case('url-shift',at(SHIFT,label='shift'),at(COM,label='com'),T,TYPE=3)
case('url-caps',at(SHIFT,SHIFT,held=.06,label='shift twice'),at(COM,label='com'),T,TYPE=3)
case('url-123',at(NUM,label='123'),at(DOT,label='dot'),T,at(COM,label='com'),T,TYPE=3)
case('url-123-slash',at(NUM,label='123'),at(N['5'],label='5'),at(SLASH,label='slash'),T,TYPE=3)
case('url-press',hold(DOT,.3,[.1,.25],'dot'),hold(SLASH,.3,[.25],'slash'),hold(COM,.3,[.25],'com'),TYPE=3)
case('url-com-timing',hold(COM,.9,[.3,.4,.5,.6,.7,.8],'com'),TYPE=3)
case('url-com-lift',hold(COM,1,[.9],'com held and lifted'),T,TYPE=3)
case('url-com-org',choose(COM,[262,560],'com slid to org'),T,TYPE=3)
case('url-com-up',choose(COM,[262,500],'com slid to the upper row'),T,TYPE=3)
case('url-com-away',choose(COM,[262,450],'com slid above the menu'),T,TYPE=3)
case('url-com-below',choose(COM,[268,616],'com slid along the row'),T,TYPE=3)
case('url-dot-lift',hold(DOT,1,[.9],'dot held and lifted'),T,TYPE=3)
case('url-dot-dots',choose(DOT,[266,560],'dot slid to dots'),T,TYPE=3)
case('url-slash',hold(SLASH,1,[.9],'slash held'),T,TYPE=3)
case('mail-taps',at(MAIL_AT,label='at'),at(MAIL_DOT,label='dot'),T,TYPE=7)
case('mail-dot-lift',hold(MAIL_DOT,1,[.9],'dot held and lifted'),T,TYPE=7)
case('mail-dot-net',choose(MAIL_DOT,[425,560],'dot slid to net'),T,TYPE=7)
case('mail-at',hold(MAIL_AT,1,[.9],'at held'),T,TYPE=7)
case('mail-press',hold(MAIL_AT,.3,[.25],'at'),hold(MAIL_DOT,.3,[.25],'dot'),TYPE=7)
case('mail-123',at(NUM,label='123'),at(MAIL_AT,label='at'),T,at(MAIL_DOT,label='dot'),T,TYPE=7)
case('post-taps',at(POST_AT,label='at'),at(POST_HASH,label='hash'),T,TYPE=9)
case('post-hold',hold(POST_HASH,1,[.9],'hash held'),hold(POST_AT,1,[.9],'at held'),TYPE=9)
case('search-dot',at(SEARCH_DOT,label='dot'),T,TYPE=10)
case('search-hold',hold(SEARCH_DOT,1,[.9],'dot held'),T,TYPE=10)
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='make': json.dump(C,open(O+name+'.json','w')); print(len(C))
    else:
        for c in json.load(open(O+name+'-results.json')): print(c['name'].ljust(18),' | '.join(f"{s['step']}: {s['text']!r}" for s in c['steps']))
