"""Writes docs/evidence/key-geometry/frames.md: every key, every layer, four ways of holding the iPhone Duo."""
import os
from compare import compare
from drawn import faces
O='build/out/'; NAMES=(('op','Outer screen, upright (466 x 678 pt)'),('ol','Outer screen, sideways (678 x 466 pt)'),('ip','Inner screen, upright (669 x 951 pt)'),('il','Inner screen, sideways (951 x 669 pt)'))
out=['# Every key, as drawn','','Points from the top left corner of the screen: x, y, width, height. Read from screenshots, so each value is good to about 0.3 pt on the outer screen and 0.4 pt on the inner one.','Made by `bench/key-geometry/report.py`. "Difference" is ours minus the system\'s. The shifted letters sit exactly where the small ones do on both keyboards.','']
worst={}
for c,title in NAMES:
    out+=[f'## {title}','']
    for layer,lname in (('letters','Letters'),('numbers','123'),('symbols','#+=')):
        a,b,S,U,_=compare(c,layer)
        s=faces(f'{O}{c}-sys-{layer}.png',S,a['screen']); u=faces(f'{O}{c}-our-{layer}.png',U,a['screen'])
        out+=[f'### {lname}','','| Key | System | Ours | Difference |','|---|---|---|---|']
        for n in S:
            if n not in s: continue
            f=lambda v:' '.join(f'{q:.1f}' for q in v); key={'layer-x':'123 / ABC','shift':'shift / #+= / 123','|':'\\|','emoji':'globe','emoji keyboard':'emoji'}.get(n,n)
            if n in u:
                d=[u[n][i]-s[n][i] for i in range(4)]; out.append(f'| `{key}` | {f(s[n])} | {f(u[n])} | '+' '.join(f'{q:+.1f}' for q in d)+' |')
                g='letter' if len(n)==1 and n not in ".,?!'" else ('punctuation' if n in ".,?!'" else n)
                cx=(u[n][0]+u[n][2]/2)-(s[n][0]+s[n][2]/2); cy=(u[n][1]+u[n][3]/2)-(s[n][1]+s[n][3]/2)
                w=worst.setdefault((c,layer,g),[0,0,0,0]); 
                for i,q in enumerate((cx,cy,d[2],d[3])): w[i]=q if abs(q)>abs(w[i]) else w[i]
            else: out.append(f'| `{key}` | {f(s[n])} | not there | |')
        out.append('')
D='../../docs/evidence/key-geometry/'; os.makedirs(D,exist_ok=True); open(D+'frames.md','w').write('\n'.join(out))
for k,v in worst.items(): print(*k,' '.join(f'{q:+.1f}' for q in v))
