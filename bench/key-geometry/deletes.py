"""deletes.py make|show <name>  What holding delete takes, and when: a long hold, and words among punctuation, line breaks and Chinese."""
import json,sys
from cases import hold,DEL
O='build/out/'
END=' one two three four five six'   # what is taken letter by letter first
TEXTS={'spaces':'alpha  beta   gamma \n delta, epsilon.  Zeta (eta) theta '+'one two three four fiv','long':'lorem ipsum dolor sit amet '*40,'marks':"Say hello, world! It's 4:30 - okay? (maybe) well-known e.g. a_b x@y.com \"so\" it..."+END,
       'lines':'first line\nsecond line\n\nfourth  line   wide'+END,'chinese':'我今天有一个会议，要看一下这个功能。好的 mixed 中文 words'+END,'emoji':'good 👍🏽 morning 👨‍👩‍👧 all'+END,
       'numbers':'costs 3.5 or 1,000 at 10:30 for word,word and/or A+B = $20 #tag'+END,'more':'“quoted” don’t wow!!! 👍👍👍 yes😀no hi :-) (see [1]) end --'+END,
       'mixed':'他说：“可以！”然后一个meeting要review一下feature。。今天的天气怎么样？我们明天再讨论'+END}
if __name__=='__main__':
    cmd,name=sys.argv[1:3]
    if cmd=='plain': json.dump([{'name':n,'env':{'BENCH_TEXT':t,'BENCH_PLAIN':'1'},'steps':[hold(DEL,7.5,label='hold')]} for n,t in TEXTS.items() if n in ('marks','lines','more','spaces')],open(O+name+'.json','w'))
    elif cmd=='make': json.dump([{'name':n,'env':{'BENCH_TEXT':t},'steps':[hold(DEL,9 if n=='long' else 7.5,label='hold')]} for n,t in TEXTS.items()],open(O+name+'.json','w'))
    else:
        R=json.load(open(O+name+'-results.json')); L=[json.loads(l) for l in open(O+name+'.log')]
        for c in R:
            s=next(s for s in c['steps'] if s['step']=='hold'); now=TEXTS[c['name']]; first=None; out=[]
            for e in L:
                if s['begin']<=e['t']<=s['end'] and e['kind']=='text':
                    first=first or e['t']; out.append((e['t']-first,now[len(e['text']):] if now.startswith(e['text']) else '?'+e['text'][-12:])); now=e['text']
            ones=[t for t,d in out if len(d)==1]
            print(c['name'],'| singles:',len(ones),'| repeats from %.2f'%out[1][0],'|',' '.join(f'{t:.2f}:{d!r}' for t,d in out if t>2.2 or len(d)>1)[:1500])
